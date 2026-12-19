# Program: bonoos — a stock Instinct 3 face with our alert in the round window

- **Created:** 2026-11-16 · **Status:** open (a separate app in `bonoos/`; on the friend's Instinct E 45 mm since 2026-12-19, not yet on Ivan's watch)
- **Outcome wanted:** a second face for Ivan's Instinct 2X, built on the dark stock Instinct 3 Solar face
  "weather and date top-left, battery in the ring, sunrise/sunset at the bottom". The round window
  shows our alert element, and the battery moves to the bottom in place of sunrise/sunset.

## Goal

"Take the top-right dark one and put our alert element in its ring; move the battery down in place of
sunrise and sunset." (2026-11-16, from a picture of every Instinct 3 Solar face.) Later: the alert
in the ring uses the round icon set (`tools/src/alert-round/`).

## Source and how the screen was recovered

- The source is a picture from the web: WebP 1200×675, made from a JPEG and shrunk. It is kept in
  `incoming/` (git-ignored, third-party image): `incoming/Every-Instinct-3-Solar-Face-scaled.jpg.webp`.
  The face is the dark tile at the top right.
- The face is at 0.916 source pixels per screen pixel. Its screen's top-left corner is at source (868.25, 0.82),
  and the visible tile spans source x 874.55..1029.0, y 0.84..162.02. Its 161 source rows are
  176 screen rows, and the left 7 screen columns are cropped off in the source. Both estimates of the
  pitch, edge-position coherence and the face's height, give 0.916–0.917.
- To regenerate: `tools/trace/rescaled_render.py render <src> incoming/bonoos --scale 0.916
  --origin 868.25,0.82 --tile 874.55,0.84,1029.0,162.02`. The result is `best.png` (176×176, 1 bit).
  The RMS error rendered back at the source scale is 14.3 against 24.6 for a plain threshold.
- Dither: the hatched "38" is a 1×1 checker, lit where (x + y) is odd, and its trace survives in the
  source's spectrum. The dotted bars are period 2 in both axes, which leaves a 25 % dot grid; the
  dot grid's phase is a guess.
- The white disc is centred on (144.4, 30.5), the same centre as the 2X round window, with radius
  38.4. The 2X window is radius 31, so the rest of the disc hides under the bezel there.
- The small battery element "▭15d" (53×15) comes from the dark tile at source (92..154, 240..266)
  ("8:38 / 51"), resampled at the same pitch with its phase fitted (x +0.60, y +0.00 screen px).

## Tasks

- [x] **B1** Recover the stock face from the picture (`tools/trace/rescaled_render.py`).
- [x] **B2** Prototype: our alert element in the ring, the battery at the bottom (faces panel).
- [x] **B3** The round alert icon in the ring (`tools/src/alert-round/`), on the faces panel.
- [x] **B4** Big digits: all ten from our hour font stretched to the 24×52 cell (`tools/make_fonts.py`).
      The picture's 0, 3 and 8 are that typeface: they match it to a pixel at the edges (D2).
- [x] **B5** A real Connect IQ face: a second app (D3, ADR-0003), `APP=bonoos tools/build.sh`.
- [ ] **B6** On the watch: deploy (`APP=bonoos tools/deploy.sh`), Ivan's look and photo.
- [ ] **B7** Weather icons at 13 rows: today our window icons area-averaged down (thunder is
      mushy). Hand-drawn ones replace `bonoos/resources/drawables/ws_*.png` through `tools/make_icons.py`.
- [x] **B8** A gift for the friend the face is named after (Ivan, 2026-11-19): his phone is not in
      Ivan's tailnet and his watch is remote. Needs the public endpoint and a device token from the
      service (air-alert P3.1, requested from the orchestrator 2026-11-19), a build with those
      (`local/alert.bonoos.conf`), and a sideload he does himself from a Mac over the cable. His watch
      is an **Instinct E 45 mm** (a screenshot of his Garmin Connect, 2026-12-08; first thought a 2X,
      then a 40 mm): the 2X's screen, so bonoos needs no change for it, only its own build (D5). The
      package is built: `tools/gift.sh`, installer and instructions for a Mac. On his watch and
      working since 2026-12-19 (log below). The
      watch may connect to a Mac by MTP rather than as a disk; the instructions cover that way too. The
      Connect IQ Store has no private channel (a beta is visible only to the developer's account). Ivan's watch
      cannot run an Instinct E file: the public path through a phone outside the tailnet is proven
      with the 2X build of the same configuration on his wrist, and the Instinct E file itself only in
      the simulator until the friend installs it.

## Decisions

| ID | Decision | Status |
|---|---|---|
| D1 | The source picture and the recovered bitmap stay out of git (third-party image) | decided |
| D2 | Big digits: all ten from our hour font, the same typeface (Ivan, 2026-11-19; replaces "only the missing ones, marked approximate") | decided |
| D3 | Real face: a separate app, sharing the face logic with Tactical HR (Ivan, 2026-11-19; ADR-0003) | decided |
| D4 | Content: weather (13 px icon + temperature without °) and date top-left, our round alert in the ring, heart rate on the right, battery icon and days at the bottom in place of sunrise/sunset | decided |
| D5 | The friend's Instinct E 45 mm: the 2X build of bonoos as it is, built for that device. The 40 mm version made first (the layout scaled to 166×166, 52×52 round icons redrawn by hand) was rolled back (Ivan, 2026-12-08) | decided |
| D6 | A watch whose bonoos schedule is stuck gets bonoos under a new app id: to the platform that is another app, with no stamped last run. The app id changed twice on 2026-12-19; the earlier ids are dead (Ivan's go to reinstall) | decided |

## Log

- 2026-11-16 — the first panel version assumed a 1:1 pitch and was 8 % too small. Fitting the pitch
  from edge positions gave 0.916, which matches the face's 161 source rows = 176 screen rows. The
  hatch then refilled as checker and dots took the RMS error from 24.6 to 14.3. Method in the
  `lcd-photo-trace` skill, §5.
- 2026-11-19 — a decor-only template for Ivan to redraw: `tools/trace/bonoos_decor.py` writes
  `incoming/bonoos/decor/` (its `README-uk.md` has every size). The minutes' last digit is cut along a
  line parallel to the right diagonal, 5.17 px left of it (a 4–5 px dark gap). This was found by
  comparing it with the hours' "8", the same glyph uncut, and the line explains 22 of the 23 cut
  rows. The dotted bands under the weather and on the right are two dotted rows each, like the
  date's: rows 25/27 and 141/143, where the source's ink is centred. The recovery had kept one row
  and a fragment of the other.
- 2026-11-19 — bonoos built as a separate app (`bonoos/`).
  - **Shared logic.** The face logic (alert state and schedule, weather, position, sun, heart rate)
    moved verbatim from `BioFaceView` into `source/shared/FaceBase.mc`, which both views extend.
    Tactical HR's unit tests pass, and its simulator capture is identical before and after outside
    the seconds.
  - **Decoration.** It is drawn from `bonoos/source/BonoosDecor.mc`: 190 runs that
    `tools/trace/bonoos_decor.py` writes from the approved `decor.png`.
  - **Simulator, measured against the picture.** The decoration matches `decor.png` to the pixel,
    and no digit pixel falls outside the digit window. The weather, date, heart and heart rate sit
    on the stock face's boxes (centres 63.5, 46.5, 149.5, 149.5). The battery group is centred on
    86.5, where the sunrise/sunset row was. Weather states, alert frames and low power were
    exercised. The faces panel's port draws it identically to a simulator capture.
- 2026-11-19 — B8, the friend's build. The orchestrator opened the public path (Funnel 443, the same
  host name as the tailnet address, without the port) and wrote the "bonoos" token into
  `local/alert.bonoos.conf`. Built `local/bonoos-gift/BONOOS.PRG` (sha256 `42e05eb81e43`, not a
  diagnostic build), with the install steps for a Mac beside it (`local/bonoos-gift/`, git-ignored).
  - **From this Mac, Tailscale down:** curl to that URL with the token gave 200 with a real state;
    without the token, 401.
  - **In the simulator:** a `--diag` build of the same configuration ran its background request:
    code 200, run count 1. The stored answer was "U", because the simulator's position is Garmin's
    head office in Kansas and the service answers "outside" there. The simulator was then quit, so
    that it would not keep polling with the friend's token.
  - **Not yet proven:** a phone outside the tailnet. Next, Ivan installs this exact file on his own
    watch by the instructions, with Tailscale off on his iPhone.
- 2026-12-01 — the friend's file was rebuilt after a change to the build paths (the compiler now
  works in `bin/other/`): sha256 `b9a40eac14fe`. It carries the same token and public URL as
  `42e05eb81e43` (checked in the binary) and differs only by the embedded path of a generated file.
- 2026-12-01..07 — **a version for an Instinct E 40 mm**, which the friend's watch was then thought
  to be (166×166, round window 52×52). It was rolled back on 2026-12-08, when the watch turned out to
  be a 45 mm (below). What it was:
  - one app with two products and a folder per screen;
  - the 176 layout scaled by 166/176, the white disc rebuilt around the smaller window;
  - the 52×52 round icons first reduced, then redrawn by hand at Ivan's request;
  - a panel card for it.
  What it taught, kept in the `watchface-dev` skill:
  - a second picture set under `resources/` replaces Tactical HR's;
  - models of one family can have different screens;
  - the system fonts are the device's own: the 40 mm's `FONT_SMALL` is smaller than the 2X's.
- 2026-12-07 — Ivan reviewed the Instinct E 40 mm card's states on the panel and approved them; the
  gift tooling was made then (`tools/gift.sh`, `tools/gift/`) and first built a 40 mm package.
  - **Release build.** A debug build carries this Mac's paths, a release build none. In the
    simulator the release build draws the same pixels as the debug one.
  - **The installer** (`встановити.command`, run as `bash <file>`). It was run against a FAT disk
    image standing in for the watch in six cases:
    - right model, mounted;
    - right model, unmounted, with and without a partition table;
    - another model's part number, declined;
    - no watch;
    - the script without the PRG beside it.
    Each did what it should. The branch for a watch that connects by MTP and not as a disk
    could not be exercised without a Garmin watch.
  - **The instructions** (`ІНСТРУКЦІЯ.txt`):
    - the script way;
    - the OpenMTP way, for a watch that is not a disk;
    - date and time first, then choosing the face;
    - what the face shows and what the round window's pictures mean;
    - that the watch sends its coordinates, rounded to about a kilometre, to Ivan's service.
  - **Nothing is on any watch yet.** Whether the Instinct E mounts as a disk on a Mac is still unknown.
- 2026-12-08 — **the friend's watch is an Instinct E 45 mm** (a screenshot of his Garmin Connect).
  Its device files (downloaded by Ivan) and the SDK's reference layouts say: 176×176, the same
  semi-octagon and 62×62 round window as the 2X, the same memory limits; Connect IQ 6.0.2.
  - **The 40 mm work was rolled back** (Ivan). The code was restored from the session's transcript
    to its state before that work. Checks:
    - for each restored file, replaying the 40 mm edits on it gives today's file, apart from the
      parts that were deleted;
    - the 2X fonts, pictures, round set and decoration regenerate byte for byte;
    - Tactical HR builds to `db28f0baaa91` again;
    - bonoos and Tactical HR captures match those before the rollback outside the minute digits;
    - the unit tests pass.
  - **bonoos on the 45 mm.** The manifest lists `instincte45mm`; nothing else changes. Its simulator
    draws the face pixel for pixel like the 2X's in the same minute, the date's system font included.
  - **The package** (`LABEL=bonoos CIQ_DEVICE=instincte45mm tools/gift.sh`): a release PRG, sha256
    `bcc2ba01aae2`, with the "bonoos" token. In the 45 mm simulator the file drew the 2X face. The
    one difference was the temperature: the simulator's weather changed between the two runs.
    The installer copied it to a disk image carrying the 45 mm's part number and verified the copy.
  - **Nothing is on any watch yet.**
- 2026-12-08..19 — **the friend's watch stopped asking, and the cause was its clock.**
  - **Service log** (orchestrator, read-only).
    - The 40 mm build asked every 5–15 minutes until 12:12:11 on 12-08.
    - The new build, sideloaded through OpenMTP, asked four times, from 12:25:06 to 12:40:07.
    - Then nothing for 11 days. The two requests at 15:22 on 12-08 were a check from this Mac.
  - **The watch on Ivan's Mac** (2026-12-19).
    - It connects by MTP, not as a disk.
    - Its storage showed the date right until it was unplugged.
    - Its own crash log has a firmware fault stamped 2028-03-09 23:15. On 12-08 the friend saw 23:09 on the watch at about 17:20.
    - A `--diag` build showed `0 0 -9999`: the last run lay at least a week in the future.
    - After an unplug the clock read 2028-03-10 about 04:05 UTC. Ivan's watch jumped to almost the same moment in November, and "sync with GPS" gave the same date. So in Auto time the watch takes a spoofed GPS time when it leaves USB mode.
  - **Removal.** The installed PRG is hidden on this firmware, so MTP could not delete it, and the friend's "clean" reinstall had been a plain update. A new app id gave a fresh schedule (D6).
    - That build was copied while the face was active. It ran at once with the 2028 clock, so it was stuck too.
    - Garmin Express then deleted bonoos with its data.
    - The clock was set right by a phone sync and the watch put in Manual time.
    - Then a release build under a third app id was installed: `4f2fed259fce`, with the "bonoos" token.
  - **Result.** It reached the service at 21:18:08 (200), 5 min 19 s after the install. Ivan saw it working on the watch.
  - **What did not work.**
    - Writing the PTP date property: the watch answers OK, but its clock does not move.
    - gphoto2: it does not recognise the watch.
  - **Fixed.** The instructions and the installer's last message: Manual time before connecting, another face before an update, the date checked before choosing bonoos, Garmin Express to remove it.

