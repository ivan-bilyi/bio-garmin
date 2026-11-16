# Program: bonoos — a stock Instinct 3 face with our alert in the round window

- **Created:** 2026-11-16 · **Status:** open (prototype on the faces panel, no code yet)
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
- [ ] **B4** Big digits: the picture has 0, 3, 8 and 9 only. On the panel the others are built from
      our hour font in the same 24×52 cell, with the threshold that best matches the picture's "8",
      and marked as such (`tools/panel/assets.py`). A face needs real ones.
- [ ] **B5** Decide whether it becomes a real Connect IQ face (a second app, or a layout of Tactical HR).

## Decisions

| ID | Decision | Status |
|---|---|---|
| D1 | The source picture and the recovered bitmap stay out of git (third-party image) | decided |
| D2 | Missing big digits on the panel: built from our hour font, marked as approximate | decided |
| D3 | Real face: separate app or a layout of Tactical HR | open |

## Log

- 2026-11-16 — the first panel version assumed a 1:1 pitch and was 8 % too small. Fitting the pitch
  from edge positions gave 0.916, which matches the face's 161 source rows = 176 screen rows. The
  hatch then refilled as checker and dots took the RMS error from 24.6 to 14.3. Method in the
  `lcd-photo-trace` skill, §5.
