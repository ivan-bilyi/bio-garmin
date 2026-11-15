---
name: lcd-photo-trace
description: Recover the exact pixels of the watch screen from a phone photo — fit the LCD pixel grid, read coordinates, line weights, fonts and icons off it. Use when the task is "make it look exactly like this photo", when Ivan sends a comparison photo, or when the watch shows something the simulator does not (clipping, bezel cut-off, a missing line).
---

# lcd-photo-trace — measure the photo instead of judging it

A sharp photo has about 8 photo pixels per screen pixel. That is enough to recover the 176×176
bitmap, and then every question about position or shape has a numeric answer.

## 1. Get a usable photo

- Ask for the file, not a chat thumbnail: `incoming/` in the repo. Work on a copy outside the repo.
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

## 5. Use the comparison photo as a debugger

Tracing a photo of our own build shows what the watch really drew: a glyph missing its last column,
a line under the bezel, text shifted against the simulator. Those are device behaviours the
simulator will never show, and each one found this way belongs in the `watchface-dev` trap list.
