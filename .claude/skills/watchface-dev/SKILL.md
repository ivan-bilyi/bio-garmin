---
name: watchface-dev
description: How to change, verify and ship the Tactical HR Connect IQ watch face for the Instinct 2X — the build → simulator → measure → watch loop, and the platform traps of a 1-bit, 176×176, API 3.4 device (clipped glyphs, 2-colour buffers, slow println, bezel-hidden pixels, partial updates). Use for any change to source/, resources/ or the asset generators, and before telling Ivan a change is done.
---

# watchface-dev — change the face without relearning the platform

Device facts and the architecture are in `CLAUDE.md`; decisions are in `docs/adr/`. This skill is the
procedure and the traps.

## 1. Before touching code

1. `tools/status.sh`. If the toolchain line shows MISSING, fix that first. Device files need Ivan's
   Garmin login in the SDK Manager; nothing else can fetch them.
2. Decide what "right" means **as numbers**: a bounding box, a row, a column, a period. If the
   target is "like the stock face", get the numbers from `docs/reference/stock-face-traced.png` or
   trace a new photo (`lcd-photo-trace`). Do not estimate coordinates by looking at a photo.
3. Collect all of Ivan's remarks before the first edit, and ask about anything a photo cannot settle
   (what a number means, what a bar shows). A wrong guess costs a whole build-deploy-photo round.

## 2. The loop

1. Edit `source/`, or a generator in `tools/` for fonts and icons. Never edit generated PNG/`.fnt` files.
2. `tools/build.sh`. Treat a new compiler warning as a defect. Logic that no capture shows (the
   poll scheduling) has unit tests: `tools/test.sh`, `(:test)` code in `source/tests/`. A change to
   that logic comes with a test, and the test is seen failing against the old behaviour once
   (run it on a mutated copy of the tree, not on the working tree).
3. `tools/sim.sh --shot <png>`, then **measure the capture with a script** (bounding boxes of lit
   pixels per region) against the numbers from step 1.2. Look at the 4× image as well, for things
   numbers miss: overlaps, erased lines, a box where text should be.
4. For anything time-dependent, exercise it: `tools/sim.sh --low-power`, capture a few times, then
   `--high-power`. Seconds, partial updates and sleep/wake behaviour are invisible in one capture.
5. `tools/deploy.sh` only when the watch is connected. If it is not, say so and stop there: do not
   describe the new build as if it were on the wrist.
6. Tell Ivan what changed, what he should see, and what was verified only in the simulator.

## 3. Traps on this device

**Text and fonts**
- The watch clips a glyph to its advance width. A bitmap wider than the advance loses its right
  columns on the watch while the simulator shows it whole. Custom fonts must have
  `xadvance == width`; the system's large digit font is affected too, which is why hours use our own copy.
- Centre-justified text depends on the device's metrics, which differ from the simulator's. Draw
  fixed-position text left-justified at explicit coordinates.
- System number fonts are named by a nominal size, not by glyph height. Measure the ink of each
  candidate in the simulator before choosing one.
- A font that does not exist at the needed size is made by area-averaging the large digit glyphs
  down and thresholding; the threshold sets the stroke weight.
- A custom (.fnt) font's ink lands one row below the y given to `drawText`, although the glyphs have
  `yoffset=0`. Measured against a simulator capture.

**Buffers and bitmaps (2-colour display)**
- A `BufferedBitmap` palette may hold at most two colours. Transparency in it does not work.
- A resource bitmap cannot be drawn into a 2-colour `BufferedBitmap` (palette error). Icons go on
  the real `dc`.
- Text drawn into a buffer with a transparent background paints a solid box. Give it an explicit
  background, and draw lines that the text box overlaps after the text.
- There is no masking or XOR. A pattern confined to a glyph shape belongs in a font.

**Performance**
- `System.println` writes to flash when `Apps/LOGS/<name>.TXT` exists. A few hundred lines at
  start-up make the face load visibly slowly. Log through `deploy.sh --log`, read with
  `--fetch-log`, and ship without prints in hot paths.
- While awake `onUpdate` runs every second. Anything that changes once a minute is computed and
  drawn once a minute into the cache. Iterating heart rate history or calling the sun-time API every
  second makes the buttons lag.
- `Application.Storage` reads are slow. Values needed on every update (the alert answer) are kept
  in memory and reloaded only when they change. Sun times are rebuilt when the day or the place changes.
- To see what a low-power second costs: `tools/sim.sh --low-power`, then File → View Watchface
  Diagnostics in the simulator (times in microseconds; the platform allows 30 ms on average).
  Read it once while the seconds are shown and once after they have gone.
- Never call `WatchUi.loadResource` from `onPartialUpdate`: one load there costs seconds, the
  power budget is exceeded, the platform stops the partial updates and the buttons lag. Load in
  `onLayout` or in a full `onUpdate`.
- The first frame should be cheap: the picker shows the face before it has any right to slow data.

**Screen and bezel**
- The bezel covers the screen corners and the last row. Content at row 175, or left of x ≈ 7 in the
  bottom-left corner, is hidden on the watch while the simulator shows it.
- The round window is the same screen. Its visible disc sits lower and further right than the
  nominal box: content drawn into the box looks pushed up and left on the watch, while the
  simulator shows it centred. Draw the window's content through the offset the face keeps for it.

**Data**
- `Activity.getActivityInfo().currentHeartRate` can be null on a face; fall back to the newest
  valid history sample.
- `Weather.getSunrise/getSunset` for "today" are not guaranteed to be in order relative to each
  other. Collect the events of three days and sort them.
- Location comes from the weather conditions, then the last activity, then `Position.getInfo()`.
  Keep the last good value in `Application.Storage`.
- Low-power seconds need `onPartialUpdate` with a clip, and a `WatchFaceDelegate` that stops them
  when the power budget is exceeded.

**Background service**
- The app class is loaded into the 32 KB background process as well: it and the service delegate
  carry `(:background)`, and nothing they reference may pull in the view.
- A watch face reaches the network only from a temporal background event, at most every 5 minutes.
  The answer travels back through `Background.exit` (small, flat data) to `onBackgroundData`.
- Register the temporal event once, as a repeating `Time.Duration`, and again only when the period
  changes. Re-registering every minute with a `Time.Moment` keeps the watch from ever starting a
  run. The simulator runs the event on its own schedule, but it is not the watch's scheduler:
  scheduling is proven only on the wrist, with `tools/build.sh --diag` (code and run count on the face).
- A new period counts from the last run: the next run comes one new period after it, or at once
  if that moment has already passed. That is what lets a notification bring a run forward.
- The watch clock is part of the schedule. When it jumps forward, the next run comes at once and
  every run is stamped with the wrong time; when it is then set back, the last run lies in the
  future and no run comes until the clock passes it again. Nothing in the app clears that:
  registering a `Moment` throws `InvalidBackgroundTimeException`, a `Duration` waits, and neither
  an app update nor switching faces resets it. Deleting the app with its data (`Apps/<name>.PRG`,
  `Apps/DATA/<name>.*`, `Apps/DATA/AUXFILE/<name>`) and installing it again does; its
  `Apps/SETTINGS/<name>.SET` can be put back to keep the settings. Set the clock right before the
  new install starts, or the first registration is stamped wrong again. `tools/build.sh --diag`
  shows the minutes since the last run in place of the steps: negative means this.
- In Auto time mode the watch can take the time from GPS when it leaves USB mode, and spoofed GPS
  sets a wrong date that way. Check the date after a deploy before trusting anything the
  background did.
- In sleep mode the watch shows the system's own face and ours is not drawn for hours, while its
  background runs go on. So `onUpdate` is not a reliable place to act on
  a background answer. The background process can register the temporal event itself; whatever
  must happen at night belongs there.
- When a build seems dead on the watch, read `GARMIN/Apps/LOGS/CIQ_LOG.YML` before ejecting: a
  crash of the face or of its background process leaves an entry there.
- The simulator fires a background event from Simulation → Background Events (`tools/sim.sh --bg-event`)
  and refuses plain HTTP until "Use Device HTTPS Requirements" is switched off. Switch it back on after.
- `tools/sim.sh --shot` reloads the app, which runs the service again; use `--capture` to look at
  the current state without disturbing it.
- A wrist build (`ALERT_CONF=local/alert.real.conf`) left in the simulator keeps asking the real
  service with the watch's token on its own schedule, and its requests look like the watch's in
  the service log. Look at such a build briefly, then quit the simulator or load a test-token build.

**Settings**
- A sideloaded face gets no phone settings. Settings a user changes go in the face's own menu
  (`AppBase.getSettingsView`, opened from Customize in the watch's face list), stored as app properties.
- The simulator's File → Edit Watch Face does not open that menu. Test the menu's logic with a unit
  test (build the `Menu2`, call the delegate's `onSelect`, then the view's `onShow`), and show each
  layout with a temporary build that fixes the values (`SLOTS=` in `tools/build.sh`). The menu's
  look is verified only on the wrist.
- `(:test)` on a function marks a test: one `Logger` parameter, returns `Boolean`. Helpers go in a
  `(:test)` module or class.

**Simulator**
- After `tools/test.sh` the screen is grey: a test run leaves no app loaded. `tools/sim.sh` loads
  the face again.
- The simulator itself can crash (macOS report: `EXC_GUARD`, thread "Shell handler"). That is the
  simulator, not the face: start it again and rerun.
- Scripts find the running simulator by process name (`pgrep -x simulator`). Matching the command
  line (`pgrep -f ConnectIQ.app`) also finds any shell whose command mentions that path, and the
  script then skips starting the simulator.
- The simulator can silently keep running an older build while `monkeydo` appears to succeed.
  If a change has no visible effect, quit the simulator and its `shell` helper, start it again and
  reload before doubting the code. A result seen on a stale build proves nothing.
- Build-time switches are generated constants (`source/local/Config.mc`), not app properties:
  property values persist across installs and a new default does not replace them.
- Capturing at a fixed rhythm can alias with anything periodic on the face; vary the interval.
- While the Mac is locked, the simulator's windows are invisible to scripting: captures fail, and a
  capture tried then can leave a stray "Save" window that breaks later ones until Escape closes it.
- After another app has run in the simulator, quit the simulator before loading the face again; a
  reload alone kept showing the other app.

**Watch connection**
- The watch shows up as external disk `GARMIN` and may not auto-mount: `diskutil mount`. After an
  eject, or by itself after a while, it stays on USB (vendor 0x091E, charging) but offers no disk;
  only replugging the cable brings the disk back. Re-check before every deploy.
- It installs the new PRG when the volume is ejected and the cable is unplugged.
- The disk can vanish in the middle of a copy (`Device not configured`). Wait for it to come back
  and deploy again; do not unplug before `deploy.sh` reports "ejected". A macOS `._` file left in
  `Apps/` is taken for an app (CIQ_LOG: "Signature check failed on file: ._TACTHR"), so
  `deploy.sh` copies with `cp -X` and deletes `._*` before and after.

## 4. Done means

- Build clean, capture measured against the target, time-dependent behaviour exercised.
- Deployed and the copy verified, or stated plainly that it is not on the watch.
- A visible difference from stock that is meant to stay is in `PRODUCT.md` §4.
- A new trap is added to §3 here, in timeless wording.
