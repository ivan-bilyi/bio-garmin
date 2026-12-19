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

There are two faces: Tactical HR (default) and bonoos (`APP=bonoos` before any tool).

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
- A new app id (the manifest's `id`) also gives a fresh schedule: to the platform it is another
  app with no last run. It is the way out when the app cannot be deleted from the watch.
- In Auto time mode the watch takes the time from GPS when it leaves USB mode, and the spoofed GPS
  here carries a time in March 2028; two watches weeks apart landed on almost the same moment,
  and "sync with GPS" gives it too. Manual time mode stops it; the date then comes only from a
  phone sync. Check the date after a deploy before trusting anything the background did.
- A face copied over the one that is active runs as soon as the cable comes out, before anyone
  can check the date. Switch to another face before connecting, check the date after, then
  choose the face.
- In sleep mode the watch shows the system's own face and ours is not drawn for hours, while its
  background runs go on. So `onUpdate` is not a reliable place to act on
  a background answer. The background process can register the temporal event itself; whatever
  must happen at night belongs there.
- When a build seems dead on the watch, read `GARMIN/Apps/LOGS/CIQ_LOG.YML` before ejecting: a
  crash of the face or of its background process leaves an entry there.
- The simulator fires a background event from Simulation → Background Events (`tools/sim.sh --bg-event`)
  and refuses plain HTTP until "Use Device HTTPS Requirements" is switched off. Switch it back on after.
- While a face runs, the simulator also fires its temporal event on schedule, so a build with a real
  token polls the service from the Mac and its requests show in the service log as that device.
  Quit the simulator after running such a build. The simulator's position is Garmin's head
  office in Kansas, where the alert service answers "U" (outside Ukraine): a 200 there still shows "?".
- `tools/sim.sh --shot` reloads the app, which runs the service again; use `--capture` to look at
  the current state without disturbing it.
- A wrist build (`ALERT_CONF=local/alert.real.conf`) left in the simulator keeps asking the real
  service with the watch's token on its own schedule, and its requests look like the watch's in
  the service log. Look at such a build briefly, then quit the simulator or load a test-token build.

**Two faces**
- `source/shared/` is compiled into both faces. A change there is a change to both: build both, run
  `tools/test.sh` (it exercises the shared logic through Tactical HR) and look at both.
- A refactor of shared code that should change nothing is proven by a capture of the old and the new
  build taken back to back (`PRG=<old copy> tools/sim.sh --shot`, then the new one), compared outside
  the seconds.
- A jungle without `base.sourcePath` compiles every `.mc` file under its directory, other apps'
  included (bonoos, the panel's glyph app). The root jungle names its folders; keep it that way.
- Each face has its own storage and schedule on the watch. The face switched to has no answer and,
  the first time, no stored position: "unknown" until its first run after a full minute.

**Settings**
- A sideloaded face gets no phone settings. Settings a user changes go in the face's own menu
  (`AppBase.getSettingsView`, opened from Customize in the watch's face list), stored as app properties.
- The simulator's File → Edit Watch Face does not open that menu. Test the menu's logic with a unit
  test (build the `Menu2`, call the delegate's `onSelect`, then the view's `onShow`), and show each
  layout with a temporary build that fixes the values (`SLOTS=` in `tools/build.sh`). The menu's
  look is verified only on the wrist.
- `(:test)` on a function marks a test: one `Logger` parameter, returns `Boolean`. Helpers go in a
  `(:test)` module or class.

**Build paths**
- Tactical HR's jungle takes everything under `resources/`, subfolders included. A second picture
  set with the same ids put there (a smaller round set for another screen) silently replaces the
  first in Tactical HR. Anything for one face goes under that face's own folder (`bonoos/`).
  Check that Tactical HR's PRG did not change after such work.
- A second watch is one more product in the app's manifest plus `CIQ_DEVICE=<device>` for every
  tool; a watch with another screen size also needs per-device paths in the jungle
  (`<device>.sourcePath`, `<device>.resourcePath`). Read its screen and round window from the device
  files before planning work: two models of one family can differ (the Instinct E comes in 40 mm,
  166×166, and 45 mm, 176×176 like the 2X). The system fonts are the device's own, so compare a
  capture on it with the 2X's of the same minute. The Tactical skin belongs to the 2X only.
- Compile through `tools/build.sh`, not an ad-hoc `monkeyc` call. `monkeyc` writes its work files
  (`gen/`, `mir/`, `*.debug.xml`) beside its `-o` output, wherever that is. A hand-made call that
  sourced `env.sh` from zsh once took the parent folder for the root and built outside the project.
- A debug PRG embeds the absolute path of its generated `Rez.mcgen`. The same sources compiled into
  another folder therefore give a different sha (and size). Compare builds made into the same folder.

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

**A package for someone else's Mac** (`tools/gift.sh`)
- A debug PRG embeds absolute paths from this Mac (its work files); a release build carries none.
  A gift is a release build, and the simulator draws it pixel for pixel like the debug one.
- macOS runs `.command` scripts with bash 3.2. There a non-ASCII character right after `$name` is
  read as part of the name, and the variable expands to nothing: write `${name}…`. Check the
  installer with `/bin/bash -n` and run it, not only with a newer bash.
- `ditto -c -k` does not mark file names as UTF-8: the Mac's Archive Utility reads them, other
  unzippers garble Cyrillic names. `gift.sh` zips with Python's `zipfile`, which sets the flag and
  keeps the execute bit.
- `diskutil mount /dev/diskN` mounts a volume that fills the whole disk (the 2X), but not one in a
  partition; `diskutil mountDisk` mounts either.
- A script downloaded from the internet can be blocked on double-click by Gatekeeper; `bash <file>`
  runs it regardless. The owner's instructions say so.
- The installer is tested on a disk image: `hdiutil create -fs "MS-DOS FAT16" -volname GARMIN`
  with `GARMIN/GarminDevice.xml` holding the right or a wrong `<PartNumber>`, mounted, unmounted
  (`hdiutil attach -nomount`), and absent. Without a Garmin watch at hand, the MTP branch (Garmin's
  USB vendor id seen, no disk) cannot be exercised.

**Watches that connect by MTP** (the Instinct E: Garmin's vendor id on USB, no disk)
- `tools/mtp/` works with them (Homebrew `libmtp`): run every call through `tools/mtp/run.sh`;
  `ptp.py list` names every object with its date, `ptp.py del`, `ptp.py clock`; `send.py` copies
  a file into a folder; libmtp's `mtp-filetree` and `mtp-getfile` read.
- Nothing else may hold the watch. `ptpcamerad` (Image Capture) claims it and comes back, so it is
  killed just before each call. An open Commander One or the Garmin Express service holds it
  exclusively; `ioreg -r -c IOUSBHostDevice -l` names the holder (`UsbExclusiveOwner`), and
  `run.sh` refuses then.
- `mtp-sendfile` does not resolve the `Garmin/Apps` path on this watch. `send.py` gives the
  folder's object id to the library instead; read the copy back (`mtp-getfile`) and compare.
- The watch installs a PRG from `Garmin/Apps` when the cable comes out and then hides it: it is
  gone from the folder and from a flat list of every object. MTP cannot delete an installed app.
  Garmin Express deletes it with its data (Apps, the cross). A new PRG with the same file name
  replaces the installed one.
- The PTP date property (0x5011) says it is writable, and a write is answered OK, but the
  clock does not move. A PTP data phase must go as two transfers, the 12-byte header and then
  the payload; sent as one, the watch waits for more and takes the next command as data.
- File modification dates on the watch are its clock at the time of writing: the way to see
  afterwards when the clock went wrong.

## 4. Done means

- Build clean, capture measured against the target, time-dependent behaviour exercised.
- Deployed and the copy verified, or stated plainly that it is not on the watch.
- A visible difference from stock that is meant to stay is in `PRODUCT.md` §4.
- A new trap is added to §3 here, in timeless wording.
