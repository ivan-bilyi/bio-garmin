# Program: air-raid alert state on the watch face

- **Created:** 2026-11-14 · **Status:** active (face shows the state; service requested from the orchestrator; token pending)
- **Ask:** "an external service that takes the air-raid alert state for my last recorded GPS location
  and updates the state on the watch once a minute."
- **Units involved:** `bio-garmin` (watch side, this repo); a service on Rancho, planned and landed
  from the `chuck-norris` orchestrator (R3 there: public exposure and a token).

## 1. The one hard limit

A Connect IQ **watch face cannot use the network itself**. It gets data through a background service,
and the platform starts that service on a timer **at most once every 5 minutes** ("Temporal events
cannot be set to occur less than 5 minutes after the last temporal event occurred" — SDK 9.3 docs,
`Toybox.Background.registerForTemporalEvent`). The request travels watch → Bluetooth → Garmin Connect
on the phone → internet, so it also needs the phone nearby.

So "once a minute" is not available to a watch face by polling. What exists:

| Option | Latency on the face | Cost | Verdict |
|---|---|---|---|
| A. Background poll every 5 min | 0–5 min, plus the source's own delay | small: one tiny HTTPS request per 5 min | **baseline; recommended** |
| B. Push from a phone companion app (`registerForPhoneAppMessageEvent`, supported on the Instinct 2X) | seconds, when it works | a custom iPhone app on the Connect IQ Mobile SDK that must wake in the background on a push; iOS does not guarantee that | only if 5 min proves unacceptable; a project of its own |
| C. Keep the phone's alert app notifications | instant vibration on the wrist, as today | none | complements A: the notification is the alarm, the face is the standing state |
| D. Extra triggers (every 1000 steps, wake-up time) | adds polls while walking | none | cheap add-on to A |

A watch *app* or *widget* (not a face) can poll as often as it likes, but only while it is open.

### Can a phone notification be the trigger? (Ivan's question, 2026-11-14)

Partly. The watch mirrors iPhone notifications, but Connect IQ gives an app only
`DeviceSettings.notificationCount`, the number of active notifications: no sender, no text, no
event. So the face cannot react to *the alert app's* notification, only to "the count went up",
which it notices at its next redraw (within a minute while dozing, at once while awake). It can then
ask for an immediate background run with `registerForTemporalEvent(<now>)`.

That run is still under the same rule: not sooner than 5 minutes after the previous one. With a
steady 5-minute poll there is never spare budget, so the trigger adds nothing. It only pays off if
the steady poll is slower:

| Scheme | Typical delay after the alert app's push | Worst case with a push | Without any push |
|---|---|---|---|
| steady 5 min | 2.5 min average | 5 min | 5 min |
| steady 10 min + count trigger | under 1 min half the time, else up to 5 | 5 min | 10 min |
| steady 15 min + count trigger | under 1 min two times in three | 5 min | 15 min |

Any other notification (a messenger) spends the same budget, so a chat message a minute before an
alert puts that alert back on the 5-minute wait. P1.1 measures both schemes on the wrist.

## 2. Data sources (verified 2026-11-14 from provider docs; details and URLs in §8)

| | alerts.in.ua | ukrainealarm.com |
|---|---|---|
| Role | volunteer aggregator with a developer API | the origin system behind the official «Повітряна тривога» app |
| Access | request form, token by email, usually 24 h, up to 7 days; one-line purposes are refused | form plus acceptance of an offer contract; wait unknown |
| Limits | soft 8–10 requests/min per IP, hard 12; `If-Modified-Since` supported | not verified (a third party reports about 1/min) |
| Shape | one request returns the state of every region: `/v2/iot/active_air_raid_alerts.json` | per-region queries, a cheap change counter, **webhooks** |
| Granularity | oblast, raion, hromada, Kyiv city (1,622 region ids) | oblast, district, community |
| Lookup by coordinates | none | none |
| Terms | "public services must proxy through their own server; no token in client code"; not for critical infrastructure | contract text could not be read |
| Note | | operator interface breached about 2026-11-01, fake alerts sent through app and API; recovery announced 2026-11-13 |

Neither source accepts coordinates, so the mapping GPS → region is ours: point-in-polygon against
administrative boundaries. A ready 99 KB set of oblast polygons keyed to alerts.in.ua ids exists
(`voiceapiai/ralertsinua`, OSM-derived); hromada-level polygons are available from OCHA COD-AB
(84 MB, must be simplified) and join to the ids only by name.

**Recommendation:** alerts.in.ua as the only source at first. A proxy of our own is exactly what its
terms ask for. ukrainealarm.com is a later fallback, for its webhooks.

## 3. Proposed shape

```
alerts.in.ua ──(every 20–30 s, one request, If-Modified-Since)──► alert service on Rancho
                                                                   · state of all regions in memory
                                                                   · GET /alarm?lat=..&lon=..&k=<key>
                                                                   · point-in-polygon → region ids
                                                                   · answers {"s":"A|P|N","t":<epoch>}
watch face background service ──(every 5 min, via the phone)──────►  (Tailscale Funnel, HTTPS :443)
        │ last known position (already kept by the face)
        ▼
face: alert mark + how old the answer is; dashes when stale
```

- **Location** is the watch's own last known position, which the face already stores for sun times.
  It is sent rounded (about 1 km) and the service does not log it.
- **The answer is a few bytes**: the background service has 32 KB of memory and passes at most
  255 bytes to the face.
- **Staleness is shown, never hidden**: no answer for more than two polls (phone away, service down)
  turns the mark into dashes. A silent "no alert" would be worse than no feature.
- **Exposure:** the phone is not on the tailnet as far as this repo knows, so the endpoint must be
  public HTTPS. On Rancho that is one more path on the existing Funnel host (`SERVE_MOUNTS` in
  `chuck-norris-rancho/infra/tailscaled/cutover.sh`, e.g. `443 /alarm … funnel`); the health check's
  "Funnel ports are exactly {443}" still holds. The endpoint requires a shared key and rate-limits.
- **The service polls upstream whether or not the watch asks**, so its state is also there for
  other consumers (Chuck, the home panel) if Ivan wants that later.

## 4. What Ivan has to do himself

- Apply for the alerts.in.ua token (form on devs.alerts.in.ua). Draft purpose text is in §7.
- Say go for the public path on Rancho when it comes to that (R3 in `chuck-norris`).

## 5. Decisions

| ID | Decision | Default if Ivan says "дефолти" | Status |
|---|---|---|---|
| D1 | Cadence: steady 5 min, or a slower steady poll plus the notification-count trigger | decide after P1.1 measures both; Ivan accepts plain 5 min if the trigger does not work | open |
| D2 | Where the alert shows on the face and how | top-left corner, radar + symbol (Ivan's set, `tools/src/alert/README-uk.md`): the radar sector and a lit badge carry the level, the symbol says what it is; without a threat type from the service the symbol is cross / tick / "!"; no alert duration on the face; steps moved to the bottom row in place of the graph (Ivan, 2026-11-14, revised 2026-11-15) | decided |
| D3 | Which unit owns the service | `chuck-norris-homelab`, `scripts/air_alert.py`, LaunchAgent `com.homelab.air-alert` (orchestrator, 2026-11-14) | decided |
| D4 | Granularity | oblast plus Kyiv city first; hromada later if false alarms from the oblast level annoy | open |
| D5 | Second source | ukrainealarm.com as a fallback: it answers only while alerts.in.ua's state is more than 3 min old; same contract, N/Y/R from its own levels, no `k` (the face shows "!"), U for units it does not cover (orchestrator, live 2026-11-16) | decided |
| D6 | Exposure | step 1 tailnet-only HTTPS (the iPhone is in the tailnet); step 2 public with per-device tokens for friends' watches, on Ivan's separate go (Ivan, 2026-11-14) | decided |
| D7 | Also show artillery / other threat types, or air raid only | all types the service names: shelling, street fights, chemical and nuclear always come at red level (Ivan, 2026-11-15) | decided |

## 6. Tasks

- [ ] **P0.1** Ivan: request the alerts.in.ua token. The form (https://tally.so/r/nGYpkO) asks applicants to write in their own words, not LLM-generated text, and to accept the terms personally, so the assistant did not submit it.
- [x] **P0.2** Relay the service request to the `chuck-norris` orchestrator (`SERVICE-REQUEST.md`, sent to its live session 2026-11-14).
- [x] **P1.1** Watch spike: on the real watch a background run reaches the service through Garmin Connect on the iPhone, over the tailnet, on port 8447 (2026-11-15: code 200 in the diagnostic build, then the real answer on the face). The first wrist build never started a run: the scheduler re-registered a moment every minute; one repeating registration fixed it. Measured the same day from the service's access log: during an alert the watch asked exactly every 5 minutes for 90 minutes, without a miss. Not measured yet: the 15-minute calm period, the notification trigger, and behaviour with the phone away.
- [x] **P1.2** Face: reads the last answer from storage, staleness rule, the four state icons, steps moved to the bottom row.
- [x] **P1.4** Threat type: the service answer carries an optional `"k"` (agreed with the orchestrator 2026-11-15), the face maps it to Ivan's silhouettes. Pixel-checked in the simulator for nine answers. On the wrist (2026-11-15) the orchestrator forced the test token through 15 states, every silhouette at least once; each state reached a watch poll, and Ivan, looking at different moments, saw the states change on schedule. The watch then went back to the device-token build and shows the real state; remarks on single silhouettes will come from daily wear. Not yet seen during a real alert.
- [x] **P1.3** Background service on the watch (`source/AlertService.mc`): every 5 min asks the service with the stored position and a bearer token, hands the answer to the face. Proven in the simulator against a local mock for all four states. Address and token are build-time values from `local/alert.conf` (ignored by git).
- [x] **P1.5** The early window after a notification ends only on an answer whose `t` is not older than the moment the face noticed the notification; a failed run or an older answer keeps the 5-minute period, 10 minutes at most (Ivan's go, 2026-11-15; the service side is the orchestrator's). Simulator: unit test `source/tests/AlertWindowTest.mc` passes and fails against the old rule and against a 30 s slack. On the wrist (service log, 2026-11-16, see §9): ordinary notifications gave one early run each and then calm polling; two alert starts reached the face 15–18 s after the source's own timestamp. One alert start reached it only after 6 minutes; the cause is not known, and Ivan cannot say what the watch was doing then.
- [ ] **P1.6** At night the period does not follow the state: from 22:32 to 05:02 on 2026-11-15/16 the watch asked every 15 minutes through seven alert starts with Y/R answers. The face changes the period only when it redraws, on a minute change, and at night it is not drawn: the watch is in sleep mode with the system's simple face (Ivan's setting, and it stays), while the background runs go on. The night state also turned "unknown" for 3 minutes in every 15, because a Y/R answer is trusted for 12 minutes. Fix (Ivan's go, 2026-11-16): the background run itself shortens the period on any answer but N (`AlertPoll.afterAnswer`), the face sets the period after every answer it receives as well as on a minute change, and both compare with the period actually registered (`AlertPoll.ensure`), so the same period is never registered twice in a row. Only the face lengthens it again, so after an alert ends at night the watch may keep asking every 5 minutes until the face runs again. Simulator: unit test `alertNight` passes, and fails without the run's shortening, without the face's update after an answer, or without the same-period guard. Against a local mock, an instrumented copy whose face registers nothing after an answer went from 900 to 300 on an R answer: the background process may register the event itself. On the watch since 2026-11-16 with the face-slots builds (6a1af2b915d3, then 5fd14b174531, device token). Still to see on the wrist: the next night with alerts asks every 5 minutes during Y/R (service log).
- [ ] **P2.1** Service (in the unit from D3, dispatched from `chuck-norris`): upstream poller, region state, point-in-polygon, `/alarm`, shared key, rate limit, tests with recorded upstream answers.
- [ ] **P2.2** Deploy on Rancho as a launchd job; health check entry; no coordinates in logs.
- [ ] **P3.1** Funnel path mount through `cutover.sh` (R3, Ivan's go), verified by `rancho-inspector`.
- [ ] **P4.1** End to end on the wrist: a real alert start and end, timed against the phone notification.
- [ ] **P4.2** Add-on triggers (steps, wake) if the measured latency calls for it.
- [ ] **P5.1** Register this repo as a unit in `chuck-norris/projects/` and add it to `tools/status.sh` there.

## 7. Draft purpose text for the token form (Ukrainian, edit freely)

> (Факти для заявки — форма просить писати своїми словами, не згенерований текст.) Особистий некомерційний проєкт: циферблат для мого годинника Garmin, який показує, чи є зараз
> повітряна тривога в моєму регіоні. Запити до API робить лише мій домашній сервер (один IP):
> один запит раз на 20–30 секунд до `/v2/iot/active_air_raid_alerts.json` із `If-Modified-Since`.
> Годинник звертається тільки до мого сервера, токен у клієнтський код не потрапляє. Дані не
> публікуються і не передаються третім особам. Користувач один — я.

## 8. Evidence

- Connect IQ limits: SDK 9.3 docs shipped with the SDK (`Toybox/Background.html`,
  `Toybox/Communications.html`); device memory limits from the `instinct2x` device files.
- Sources: https://devs.alerts.in.ua/ · UID list
  https://docs.google.com/spreadsheets/d/1XnTOzcPHd1LZUrarR1Fk43FUyl8Ae6a6M7pcwDRjNdA ·
  https://github.com/UkraineAlarm/UkraineAlarm-python (ukrainealarm endpoints; its own docs were
  behind a bot challenge) · https://ajax.systems/ua/blog/air-alert-3-0/ ·
  https://www.home-assistant.io/integrations/ukraine_alarm/
- Boundaries: https://github.com/voiceapiai/ralertsinua · https://data.humdata.org/dataset/cod-ab-ukr
- Rancho exposure: `chuck-norris-rancho/docs/ARTIFACTS.md` §2, `infra/tailscaled/cutover.sh`
  (`SERVE_MOUNTS`), `chuck-norris/projects/chuck-norris-homelab.md` (Funnel port check).
- Not verified: ukrainealarm.com contract and rate limits; whether an alerts.in.ua request is
  approved for a personal project; background web requests on this exact watch (P1.1 proves it).

## 9. Log

- 2026-11-14 — research only. No code, no host change, no account or token requested.
- 2026-11-14 — the orchestrator accepted the request and confirmed the contract as asked. Planned step-1 address: a tailnet-only mount on port 8447 of the Rancho ts.net name, path `/v1/alert`; not live until Ivan gives his go there and places the alerts.in.ua token on Rancho. Device tokens are issued by Ivan on Rancho (`air_alert.py token add <label>`); a `--test` token answers a chosen state. Open check for P1.1: whether Garmin Connect on iOS accepts an HTTPS port other than 443.
- 2026-11-14 — Ivan: an early notice of an alert *starting* matters more than the all-clear, and alerts almost never start within 5 minutes of the previous one. Implemented accordingly: while the state is "no alert" the watch polls every 15 min and a rise in the phone's notification count asks for a run at the earliest allowed moment; during an alert or while unknown it polls every 5 min. A "no alert" answer is trusted for up to 22 min, an alert answer for 12. **Not yet verified:** the simulator test of the self-scheduling ran on a stale build and proves nothing; it has to be repeated, and the notification trigger can only be proven on the wrist.
- 2026-11-14 — the orchestrator reports the service live inside the tailnet at port 8447 of the Rancho ts.net name, path `/v1/alert`, smoke-tested from a tailnet Mac (states, 401, 429 at about 1 request per 20 s). Real tokens answer `U` until the alerts.in.ua token is on Rancho. No device token exists yet; Ivan issues one on Rancho with a command that writes it straight into `local/alert.conf`. The Y/R mapping is being settled between Ivan and the orchestrator on the service side. Still to do here: build with that file, deploy, and check on the wrist that the request passes through Garmin Connect on port 8447.
- 2026-11-14 — Ivan decided D2 and D6. Face rebuilt with the alert corner (state "unknown" until something writes it); built and checked in the simulator, not deployed (watch not connected). Service request relayed to the orchestrator. Token form left for Ivan (see P0.1).
- 2026-11-15 — P1.5. Until now any background run ended the early window: an early run that reached the service before its next upstream check got the old "no alert", and the watch went back to 15-minute polling with the alert already announced on the phone; a failed early run did the same. Now the window ends only on a 200 answer with `t >= mUrgentAt` (`t` is the service's last upstream check), with no slack: a watch clock ahead of the service costs one extra poll, a slack would accept exactly the stale answer. `URGENT_HOLD` still ends it after 10 minutes. With the service as it is today (upstream every 20 s, so `t` is up to 20 s before the request), an ordinary notification usually costs two early runs instead of one; with the orchestrator's change (upstream asked at the moment of the request) it should cost one. A unit test framework came with it (`tools/test.sh`). Checked in the simulator; on the watch since 20:51 (build `f25f67b107b9`, device token). The wrist checks of P1.5 are still open.
- 2026-11-16 — field evidence from the service's log (arrival times of the watch's requests; answers rebuilt from the upstream log by the orchestrator). **How the platform times runs** (open in P1.1 until now): after the period changes, the next run comes one new period after the last run, or at once if that moment has passed. 11:25:39 N → 11:40:39 (+900, not counted from the registration at the next minute tick). Notifications noticed more than 5 minutes after the last run gave immediate runs: 10:36:26, 14:30:10, 14:37:36. **The early window on the wrist** (P1.5): those notification runs got a fresh "no alert" and the watch went back to calm at once (no run 5 minutes later). Alert starts at 10:45:22 and 14:43:34 (the source's own times) reached the face at 10:45:40 and 14:43:49 through an early run; the following runs came every 5 minutes. The start at 11:47:28 reached it only at 11:53:16: the early run came 6 minutes late, apparently because the face noticed a notification only then; not explained. **Phone away, probably:** after 14:53:49 three runs on the 5-minute schedule never reached the service; the next arrived at 15:13:48, still on the same 5-minute schedule. **Night** (22:32–05:02): every 15 minutes in spite of Y/R answers, and no early runs, see P1.6. The alerts.in.ua token is live since 15:14 on 2026-11-16: outside the city the service now answers real states instead of U, and inside it `t` is the older of the two sources' checks.
- 2026-11-16 — the P1.6 fix went to the watch inside the face-slots builds (`programs/2026-11-face-slots`):
  6a1af2b915d3 at 22:58, 5fd14b174531 at 23:10. Proposed but not chosen by Ivan: a poll when the face
  is shown again after a long gap (the morning after a night in sleep mode); it stays an idea.
- 2026-11-17 — field evidence from the orchestrator (service side). No watch request reached the service from 09:14:47 to 10:49:46, during an alert that lasted 08:33–10:31; by the face's own rule its last answer aged into "unknown" 12 minutes (an alert answer) or 22 minutes ("no alert") after the last request. The service was up throughout (upstream polls without errors, health check green every 5 minutes); Rancho had rebooted at 08:17, but requests came at 08:29–09:14 after that. The first request after the gap came on the same 5-minute phase, so the watch kept its schedule and the requests were lost on the way (Bluetooth → Garmin Connect → the phone's Tailscale → Rancho). Rancho's tailnet view had both of Ivan's devices (phone and Mac) last seen around 09:10–09:20; the Mac's own power log shows it asleep 09:14:50–09:28:47, so its entry says little, and the phone is the one that matters. Second gap of this kind after 2026-11-16 14:53–15:13. **Cause: the phone's mobile data** (found by the orchestrator, checked here in this Mac's unified log, subsystem `io.tailscale.ipn.macsys`). From 09:29:33 the Mac sat on the iPhone's Personal Hotspot; its Tailscale logged "UDP is blocked" from 09:29:36 to 10:36:27 and bootstrapDNS errors from 09:29:50 to 10:36:42, so the phone had almost no way out, and the watch's requests, which leave through the phone, had none either. The home LAN, the WAN and Rancho's tailscaled were stable through the window. Not explained: 09:14–09:29, before the Mac woke (only weak evidence: Rancho last saw the phone online at 09:20, so the 09:19:46 run probably failed the same way), and the runs at 10:39:46 and 10:44:46, which never reached Rancho although the Mac had the hotspot uplink back at 10:37:15 and a direct path to Rancho at 10:37:25; a slow reconnect of the phone's own Tailscale, or Garmin Connect/Bluetooth, are both possible (the service side cannot tell which). The watch could not have told this itself: the deployed face keeps a failed run's code only in memory (`noteRun`) and shows it only in the `--diag` build; nothing is stored or logged. Ivan's conclusion (2026-11-17, with the orchestrator): no systemic problem, only connection drops on different hops during the country-wide connectivity outages; keeping failed-run codes or showing "no connection" apart from "unknown" is not needed.
- 2026-11-17 — **the watch clock stalled the schedule** (service log from the orchestrator, files on the watch, a `--diag` build on the wrist). After the deploy at 12:20:46 the watch clock showed Fri 2028-03-10 about 06:07:45 (Ivan saw 06:35 at 12:49; the face's storage files on the watch were last written at 2028-03-10 06:37:46 and 07:19:50), and the run at 12:20:59 came at once. From then on every answer looked 479 days old: the face showed "unknown" and kept the 5-minute period (requests 12:20:59–12:51:00, all 200, all N). Ivan then set the clock right with a phone sync, so the last run, stamped 2028, lay in the future, and no run came from 12:51 to 16:29. The deploy at 15:54 set the clock to the same moment again. Runs resumed at 16:29:41, exactly when the watch clock passed the last run plus 5 minutes, and stopped after 17:04:41, at Ivan's next phone sync. On the wrist, the stuck state survived an app update and a switch of faces. A `Moment` registration threw `InvalidBackgroundTimeException` (`--diag` showed the attempt's outcome; the attempt was removed afterwards). Fix: the face and its data were deleted from the watch, the settings file was put back, and the build `bd2a073a998c` was installed with the clock right (17:41:43). Its first run reached the service at 17:41:55. The clock is now in Manual mode, which allows setting only the time; the date comes from a phone sync, and leaving USB mode no longer changed it. The jumps came after two of the three deploys of the day, always to the same moment, so the watch took a stored or spoofed GPS time when it left USB mode; which of the two is not known. The service log also held 5-minute requests 15:54:18–17:39:18 with the device token from the Mac's simulator, which was running a wrist build; they are not the watch's. Proposed, not decided: the face could show "the schedule is stuck" when its last run lies in the future, and judge an answer's age by a clock it cannot be fooled by.
- 2026-11-19 — Ivan asked for step 2 of D6: the bonoos face as a gift for a friend whose phone is not
  in the tailnet. Request relayed to the orchestrator (P3.1 public path, a device token labelled
  "bonoos" into `local/alert.bonoos.conf`, a check that answers hold anywhere in Ukraine). Ivan's go
  for each host action is confirmed there.
