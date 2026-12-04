---
name: lcd-photo-trace
description: Recover the exact pixels of the watch screen from a phone photo — fit the LCD pixel grid, read coordinates, line weights, fonts and icons off it. Use when the task is "make it look exactly like this photo", when Ivan sends a comparison photo, or when the watch shows something the simulator does not (clipping, bezel cut-off, a missing line).
---

# lcd-photo-trace — measure the photo instead of judging it

A sharp photo has about 8 photo pixels per screen pixel. That is enough to recover the 176×176
bitmap, and then every question about position or shape has a numeric answer.

## 1. Get a usable photo

- Ask for the file, not a chat thumbnail: `incoming/` in the repo. Work on a copy outside the repo.
  This holds for screenshots and renders too. Count the grey levels first: a pixel-exact render of
  this screen has two, while a rescaled or compressed copy has hundreds (then see §5).
- Good: frontal, in focus, backlight off or even light, the whole screen in frame.
- A tilted photo still fits, but the bezel shifts against the screen (parallax): use it for shapes,
  not for "is this hidden by the bezel".

## 2. Fit

1. Apply the EXIF rotation, crop the screen with a small margin, save as PNG.
2. Estimate the scale: screen width in photo pixels ÷ 176.
3. `tools/trace/lcd_grid.py fit <crop.png> <prefix> <scale>`.
4. Open `<prefix>_x5.png`. Text must be crisp and thin lines unbroken. If it is mush, the scale
   guess was off by more than a few percent: measure again and refit.

## 3. Read

- `lcd_grid.py show <prefix> x0 y0 x1 y1` prints a region as ASCII with coordinates
  (`--invert` for dark-on-light areas such as the round window).
- `lcd_grid.py box <prefix> x0 y0 x1 y1` gives the bounding box of lit pixels.
- Icons and small shapes: transcribe the rows into the generator as spans, cleaning obvious noise
  with symmetry.

## 4. Know what the result can and cannot tell you

- **Origin:** the fit finds the grid, not which pixel is (0, 0). Fix it with content that must touch
  an edge, and expect ±1 px. Photographing the *current build*, whose coordinates are known, and
  tracing it the same way gives the offset and shows how much the fit drifts across the screen.
- **Scale drift:** a fit can settle on a scale that is 1 % off and report a 38-row glyph as 39.
  Check a size you know before trusting a size you do not.
- **Edges:** lens distortion makes the outer ~15 px less reliable than the centre.
- **Half-tones:** they come out solid after thresholding. Get the pattern's period from the photo by
  autocorrelation along a row and a column; a period of two screen pixels both ways is a checker.
  The photo cannot tell a checker from other period-2 patterns: when it matters, ask Ivan what he sees.
- **Fonts:** compare a traced glyph with candidate system fonts rendered in the simulator (same
  height, width and stroke) before deciding a custom font is needed.

## 5. A rescaled render instead of a photo

Pictures of stock faces from the web are renders shrunk to about one source pixel per screen pixel
and compressed. `lcd_grid.py` needs several photo pixels per screen pixel and does not apply; this does:

- **Scale:** clean black/white edges sit on screen pixel boundaries, so their sub-pixel positions
  repeat with the screen pitch. Scan the pitch for the strongest coherence of edge positions. The peak
  at exactly one source pixel is the source's own grid: ignore it. The face's height in the source
  ÷ 176 must agree, and a disc centred on the round window confirms the offset.
- **Resample:** average the source over each screen pixel's footprint, then threshold at half for
  text. A 1-px line blurs into a 2–3 px grey band: keep the brightness ridge.
- **Half-tones:** a dither smaller than the source pitch aliases into an even grey plateau, at least
  3 px thick. A checker still leaves a peak at the aliased frequency of (½, ½) screen cycles per pixel.
  Refill each plateau with the pattern its brightness and spectrum call for, using one phase for the
  whole screen, as a device draws it.
- **Check:** render the result back at the source scale and compare. The RMS error ranks
  alternatives better than looking at them does.

## 6. Use the comparison photo as a debugger

Tracing a photo of our own build shows what the watch really drew: a glyph missing its last column,
a line under the bezel, text shifted against the simulator. Those are device behaviours the
simulator will never show, and each one found this way belongs in the `watchface-dev` trap list.

## 7. Tooling traps

- Pillow and numpy are installed in the user site of the system `python3`; scipy and OpenCV are not.
  Run the trace scripts with plain `python3`: `python3 -I` ignores the user site and fails with
  `ModuleNotFoundError: No module named 'PIL'`. Do the maths with numpy (FFT, flood fill by hand).
