# CLAUDE.md — bio-garmin (Garmin watch software)

Ivan's personal Connect IQ projects. Today two watch faces for his Instinct 2X Solar: **Tactical HR**
(the repo root) and **bonoos** (`bonoos/`, a second app). A session here changes a face, proves the change in the simulator, puts it on the watch when the
watch is plugged in, and records what was learned.

- Canon: [`PRODUCT.md`](PRODUCT.md). Reread it before a design decision; §4 lists every deliberate
  difference from the stock face.
- Programs: `programs/<name>/BRIEF.md`. The session-start snapshot lists the open ones.
- Procedures: the `watchface-dev` and `lcd-photo-trace` skills in `.claude/skills/`.

## Communication

- With Ivan: Ukrainian, plain language. Say which build is on the watch and what was only seen in the simulator.
- Repo artifacts (code, commits, docs): English.

## Toolchain

Everything outside the repo lives in `~/connectiq`: the SDK (`sdk/`), the SDK Manager (`apps/`) and
the developer key. `tools/status.sh` says what is missing.

- Java: Homebrew `openjdk@21` (`tools/env.sh` puts it on `PATH`).
- Device files for `instinct2x` come from the SDK Manager and need Ivan's Garmin login. Only he can do that step.
- The simulator skin is Ivan's model, the 2X Solar Tactical in Coyote Tan: `tools/skin.sh` (called by
  `tools/sim.sh`) puts `tools/make_skin.py`'s picture in place of the device file `instinct2x.png` and
  keeps Garmin's as `instinct2x.stock.png`; `--stock` puts it back. The screen window is Garmin's, unchanged.
- The developer key signs the build. A new key makes the watch treat the app as a different one. Never commit it.
- A watch that connects by MTP instead of as a disk (a friend's Instinct E) is reached with
  `tools/mtp/` (needs Homebrew `libmtp`; the procedure and its traps are in the `watchface-dev` skill).
- Everything the tools write stays inside the project. Builds, the compiler's work files and the
  simulator and test logs go to `bin/` (git-ignored). `tools/env.sh` finds the root from its own path,
  sourced from bash or zsh, and refuses a `PRG` outside the project. A `PRG` elsewhere in it
  (`local/<label>-gift/`) is compiled in `bin/other/` and copied there.

## The loop

Every tool works on Tactical HR by default; `APP=bonoos tools/<tool>.sh` works on bonoos.

1. `tools/build.sh`: regenerates fonts and icons, compiles. `tools/test.sh` runs the unit tests
   (`source/tests/`) in the simulator: logic no capture shows, such as the poll scheduling.
2. `tools/sim.sh --shot <png>`: runs it in the simulator and saves the 176×176 screen. Measure the
   capture with a script; compare numbers with the target, not impressions.
3. `tools/deploy.sh`: only when `tools/status.sh` says the watch is connected. It verifies the copy,
   records what was deployed and ejects the volume.
4. Ivan looks at the watch and sends a photo into `incoming/`. Trace it (`lcd-photo-trace`) when
   the question is "where exactly is this pixel".

## The watch (Instinct 2X Solar, `instinct2x`)

- 176×176, 1 bit per pixel. Connect IQ API 3.4. Watch face memory 64 KB, background 32 KB.
- The round window is part of the same screen: `WatchUi.getSubscreen()` returns its box (113, 0, 62×62).
  The face draws the window's content 1 px right and 1 px down from that box (`ROUND_DX`, `ROUND_DY`
  in `source/BioFaceView.mc`): there it fills the visible disc on the watch.
- The bezel hides the screen corners. Bottom row 175 and columns left of x = 7 near the bottom are not visible.
- Over USB it mounts as a FAT volume `GARMIN`; apps go to `GARMIN/Apps/*.PRG` and install when the volume is ejected.
- Its clock is in Manual time mode: in Auto it took the time from spoofed GPS when it left USB
  mode and jumped to a wrong date, which stalls the background schedule (`watchface-dev` skill).
  In Manual only the time can be set by hand; the date comes from a sync with the phone in Garmin Connect.
- `System.println` goes to `GARMIN/Apps/LOGS/<PRG name>.TXT`, but only if that file exists. Logging
  to flash is slow enough to make the face lag, so the file is removed after a diagnosis.

## How the face is built

- `source/BioFaceView.mc` draws everything. The static part (frame, time, bar, date, weather disc)
  is rendered once a minute into an off-screen 2-colour bitmap; every update blits it and adds the
  live layer: icons, alert state, heart rate, steps, seconds.
- The alert state is read from `Application.Storage` key `alert` (`{"s", "t"}`). It is written by
  the background service `source/AlertService.mc`, which the platform runs every 15 minutes while there is no alert and every 5
  minutes otherwise (a new phone notification shortens a calm period to 5 minutes until an answer
  the service took after the notification arrives, 10 minutes at most): one
  HTTPS request through the phone to the alert service. The face is not drawn at night, so the
  background run itself switches to 5 minutes on any answer but "no alert"; only the face switches
  back (`AlertPoll` in `source/AlertService.mc`). The service address and this watch's token
  are build-time constants: `tools/build.sh` reads `local/alert.conf` (`URL=`, `TOKEN=`), which is
  never committed, and generates `source/local/Config.mc`; without that file the face shows "unknown".
  Today `local/alert.conf` holds the test token and `local/alert.real.conf` the device token;
  `ALERT_CONF=local/alert.real.conf tools/build.sh` builds for the wrist.
  `tools/build.sh --diag` makes a temporary build that shows the result code of the last
  background run and the run count in place of the alert element, and the minutes since the last
  run by the watch clock in place of the steps: the way to see on the wrist whether runs start,
  what the request returns, and whether the schedule waits for a run stamped in the future.
  `tools/build.sh --demo` makes a temporary build that cycles every alert frame, 5 seconds each.
- Two slots, set in the face's own menu on the watch (`source/BioFaceSettings.mc`, app properties
  `RoundSlot` and `TopSlot` in `resources/settings/`), hold the weather or the alert: the round window
  (default weather) and the top block above the hours frame (default alert). A sideloaded face has
  no phone settings, so the menu is the way to set them. `SLOTS=alert,weather tools/build.sh` makes
  a temporary build with the slots fixed (round first): that is how the simulator shows a layout,
  since its File → Edit Watch Face does not open the menu. The menu's logic has a unit test.
- The alert in the round window is one 62×62 picture per symbol and level from Ivan's round set in
  `tools/src/alert-round/` (`inverse/`: black ink on the white disc; its `README-uk.txt`), made
  transparent outside the window's circle by `tools/make_icons.py`.
- The alert element (75×25) is a radar plus a symbol, both Ivan's artwork in `tools/src/alert/`
  (its `README-uk.md` is the visual grammar). The radar's sector carries the level: empty, hatched
  = yellow, solid = red; a red level also puts the symbol on a lit badge. The service answer
  is `{"s": level, "t": time, "k": symbol}`: `s` picks the radar and the badge, the optional `k`
  picks the silhouette (names in `BioFaceView.alertSymbol`). Without `k`, or with a name the face
  does not know, the symbol is "!"; no data is a cross, no alert is a tick. Which threat to name
  is decided by the service, not the face.
- To exercise the alert path in the simulator: a mock on `http://127.0.0.1`, "Use Device HTTPS
  Requirements" switched off in the simulator's Settings menu, `tools/sim.sh --bg-event`, then
  `tools/sim.sh --capture`.
- Hours, minutes and heart rate use custom fonts generated by `tools/make_fonts.py`
  from a simulator capture of the system digit face (`tools/src/thai_hot_digits.png`). The
  temperature, the seconds and the sun time use the system `FONT_GLANCE_NUMBER`.
- Icons are generated by `tools/make_icons.py`. Edit the generator, never the PNGs.
- Seconds are drawn while the watch is awake and for `SECONDS_LINGER` seconds after it dozes off,
  through `onPartialUpdate`.

### bonoos and the shared code

- **What it is.** bonoos is the dark stock Instinct 3 Solar face recovered from a picture
  (`programs/2026-11-bonoos`): our round alert in its ring, the battery at the bottom. It is a
  separate app (ADR-0003): `bonoos/manifest.xml`, `bonoos/monkey.jungle`, on the watch `BONOOS.PRG`.
- **What the faces share** (`source/shared/`):
  - `FaceBase` (a `WatchFace`): the alert answer, its age rule and the poll schedule, the weather,
    the stored position, sun events, heart rate;
  - `FaceApp`: the app object's handling of the background answer;
  - `AlertService`.
  `BioFaceView` and `BonoosView` extend `FaceBase` and only draw. bonoos's jungle also takes
  `../source/local` (the generated constants) and `../resources/round` (the round alert set).
- **Two watches, one screen.** bonoos builds for the Instinct 2X and for the Instinct E 45 mm (a
  friend's watch, `CIQ_DEVICE=instincte45mm APP=bonoos tools/<tool>.sh`, files named
  `bin/Bonoos-instincte45mm.prg`). Both have the same 176×176 screen and 62×62 round window, so the
  same layout, fonts and pictures serve both; only the build differs. In the simulator the E 45 mm
  draws bonoos pixel for pixel like the 2X. Tactical HR and `deploy.sh` are 2X only.
- **How bonoos draws.**
  - Once a minute into a 2-colour cache: temperature, date, battery, the four 24×52 digits, and the
    decoration last, over the text boxes.
  - The decoration is the run list `bonoos/source/BonoosDecor.mc`, generated by
    `tools/trace/bonoos_decor.py` from the approved template in `incoming/bonoos/decor/`.
  - The minutes' last digit uses a font cut along a line parallel to the right diagonal
    (`tools/make_fonts.py`).
  - Live layer: the weather icon, the heart, the round alert, the heart rate.
  - `--diag` puts the run code, the run count and the minutes since the last run in place of the date.
- **A build for someone else's watch.** Each watch gets its own token from the alert service, and the
  service also answers on a public path for phones outside the tailnet. The token goes in
  `local/alert.<label>.conf`. `LABEL=<label> CIQ_DEVICE=<their device> tools/gift.sh` makes the package
  in `local/<label>-gift/`:
  - a release build (a debug PRG carries this Mac's paths), checked to carry that token and no demo switch;
  - the installer `встановити.command` (`tools/gift/install.command`): it finds the watch's disk, checks
    the part number, copies without the `._` file, verifies and ejects;
  - the owner's instructions (`tools/gift/instructions-uk.txt`): Manual time before connecting, the
    MTP way through OpenMTP for a watch that does not mount as a disk (the Instinct E), the date
    checked before the face is chosen, and Garmin Express to remove it (MTP cannot);
  - a zip of all three, and `GIFT`, the record of what went in, which the snapshot shows.
  The owner installs it himself from a Mac (the Connect IQ Store has no private channel). The build
  must be for their exact device: current watches refuse a PRG built for another one.

The faces panel (an artifact page with every face drawn live) is built by `tools/panel/`; its
README says how. Its `page.html` holds a JavaScript port of the drawing code, so a change to how a
face draws goes into the port too.

Platform traps that cost time once are in the `watchface-dev` skill. Read it before changing drawing code.

## Risk classes

| Class | Examples | Rule |
|---|---|---|
| R0 | docs, programs, tools, reading the watch log | just do it |
| R1 | face code, fonts, icons; build and simulator runs | do it; verify in the simulator |
| R2 | deploying to the watch | do it when the watch is connected; say exactly what changed and what is unverified on the wrist |
| R3 | anything on Rancho or another host, public endpoints, tokens for external services | not from this repo: plan it here, land it through the `chuck-norris` orchestrator with Ivan's go |

## Where knowledge goes (one home per lesson)

- How to do a recurring procedure, and the traps on the way → a skill in `.claude/skills/`. Timeless wording: no dates or SHAs.
- How the face works, device facts → this file.
- A design decision → an ADR in `docs/adr/`, plus PRODUCT.md §4 if it is a visible difference from stock.
- What happened in one piece of work, and the reflection on it → `programs/<name>/` (BRIEF.md, FINDINGS.md).
- How Ivan wants the assistant to work → the assistant's memory, not the repo.
- **Never in the repo:** the developer key, tokens, Ivan's photos, his locations.
- **The repo is public** (`origin`, github.com/ivan-bilyi/bio-garmin). Besides the above, keep out of
  it: host names and addresses of Ivan's machines, real coordinates even as examples, Garmin's own
  files (product photos, device files, SDK parts). Commits use the GitHub no-reply address set in
  this clone's git config. The history before publication lives on the local branch
  `history-private` and the private remote `private`; never push that branch to `origin`.

## Rules

- **Only describe a mechanism together with its implementation.** Planned work is a program task, not a rule.
- **Determinism first.** If a script can answer (status, a pixel measurement, a diff), run the script.
- Report faithfully: "works in the simulator" and "works on the watch" are different statements.
- Commit when Ivan accepts an iteration, not after every experiment.
- The session-start snapshot comes from `tools/session-start.sh`. Keep the hook line in
  `.claude/settings.json` frozen and evolve the script.
