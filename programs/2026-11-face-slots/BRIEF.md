# Program: face slots — weather or alert in the round window and the top block

- **Created:** 2026-11-16 · **Status:** open (in the simulator; not on the watch yet)
- **Outcome wanted:** Tactical HR gets settings. The round window (1) and the top block (2) each show
  the weather or the alert. The alert in the window uses Ivan's round icon set. The faces panel shows
  every face by name with its state of readiness, animated.

## Goal

Ivan, 2026-11-16: settings for the round window and the top block; in the window a choice of
weather or the alert indicator from the new round set (`incoming/tryvohy-icons-v2.zip`, now
`tools/src/alert-round/`); in the top block a choice of alert or weather from the existing assets.
"Variant 2" from the faces panel is the reference. On the panel: names and readiness, time running,
seconds ticking, real day and night, real weather and alert on finished faces, random states on
prototypes. Then the new alert element into bonoos (`programs/2026-11-bonoos`).

## Tasks

- [x] **S1** Settings: the face's own menu (`getSettingsView`, Menu2, one item per slot that switches
      between weather and alert), app properties, phone settings for a store install. Unit test
      `faceSettings`, seen failing on two mutations.
- [x] **S2** Round window alert: 32 pictures from `tools/src/alert-round/inverse`, transparent outside
      the circle, drawn at the subscreen box. The capture matches the source picture pixel for pixel.
- [x] **S3** Top block weather: the window's icon (lit set `wl_*`, cut to its ink) and the
      temperature in FONT_GLANCE_NUMBER, the seconds' font (Ivan, after seeing it on the wrist; the
      window keeps its 21 px digits). Centred by ink in columns 31..100 over rows 7..28, digits on
      the icon's bottom row (rows 11..28).
- [x] **S4** On the wrist: 6a1af2b915d3 (round set v3) on 2026-11-16; the menu under Customize
      switches the slots (Ivan: "працює!").
- [ ] **S7** The top temperature in the seconds' font (5fd14b174531, on the watch since 23:10): Ivan
      to look; a real alert in the window still to be seen.
- [x] **S5** Faces panel (`tools/panel/`): names, readiness, live clock, seconds and day/night;
      real alert and weather as a snapshot taken when the page is rebuilt (Ivan's choice);
      prototypes take a random state every 4 s. The JavaScript port of the drawing code matches a
      simulator capture pixel for pixel (Tactical HR with seconds and date; the sun time and the bar
      differ only because the simulator has its own place).
- [x] **S6** bonoos: the round alert picture in its ring, on the panel (bonoos B3).

## Decisions

| ID | Decision | Status |
|---|---|---|
| D1 | Round set in the inverse polarity (black on the white disc), like the weather disc | decided |
| D2 | The two slots are independent; all four combinations are allowed | decided |
| D3 | Menu labels in English, like the rest of the app (`eng` only) | decided |
| D4 | Panel's "real" weather and alert: a snapshot when the page is updated, not live | decided (Ivan) |

## Log

- 2026-11-16 — S1–S3 built and verified in the simulator: four layouts captured, demo cycle with the
  alert in both slots shows the same symbol and level in each, 3/3 unit tests pass. The simulator
  cannot open the settings menu itself (File → Edit Watch Face does nothing for it).
- 2026-11-16 — panel published (artifact v7). Porting found that the device draws our .fnt fonts one
  row below the y it is given. The system fonts had to be captured from the simulator, which needs
  the Mac unlocked.
- 2026-11-16 — round set v3 from Ivan (62 of 64 pictures redrawn, same names and sizes, all ink
  inside the window) in `tools/src/alert-round/`; device build 6a1af2b915d3 deployed. The unit test
  fails on purpose when the generated config fixes the slots (`SLOTS=`): build without it first.
- 2026-11-16 — on the wrist the settings work (Ivan: "працює!"). The top temperature moved to the
  seconds' font; its glyphs' blank columns were measured ("1" has 3 before the ink, "4" none, the
  rest one; "°" and "-" one after), so the block is centred by ink. Build 5fd14b174531.
