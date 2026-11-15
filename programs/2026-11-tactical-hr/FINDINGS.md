# Tactical HR v1 — meta-reflection (2026-11-14)

One session, seven deploys, accepted at the end. This is what the path looked like and what it says
about how to work here. Each lesson's permanent home is named; this file is the evidence.

## What happened

| Build | What changed | What Ivan found |
|---|---|---|
| 1 | first recreation from a single photo | steps icon wrong; the "14" was seconds, not battery; the bar was a day/night scale, not battery; no sun time; minute fill wrong |
| 2 | fixes for the above | never reached the watch (it was unplugged); Ivan photographed build 1 again |
| 3 | system fonts chosen by measurement, layout from photo estimates | fonts fine; seconds box, frame, lines, icons still off; **face very slow**; digits clipped on the right |
| 4 | screen traced from the photo, cached layer, custom fonts, traced icons | bottom-left bracket under the bezel, axis line missing, heart rate digits too big, half-tone too dense |
| 5 | those four | asked to centre the time column |
| 6 | centring | accepted |

## What went wrong, and why

1. **Two guesses about meaning cost a full round.** I read the framed number as battery days and the
   bar as battery charge. Both were visible only as shapes in a photo. I did ask, but in the same
   message that handed over a build made on the guess, so the answer arrived as a defect report.
   *Lesson:* a question about what an element means is asked before building on it.
   → `watchface-dev` §1.

2. **I reported a build as delivered when the watch was not connected.** Build 2 existed only on the
   Mac. My message said so, yet the next photo was of build 1 and the remarks ("seconds still
   static") were about code Ivan had never run. One round was spent on a misunderstanding.
   *Lesson:* the deploy is part of the change. If it cannot happen, that is the headline of the
   message, and the status tool records what is on the watch. → `tools/deploy.sh` (LAST_DEPLOY),
   `tools/status.sh`, `CLAUDE.md` rules.

3. **Estimating coordinates from a downscaled photo by eye took three rounds and never converged.**
   Each estimate was off by 1–6 px, and Ivan saw every one. Fitting the pixel grid to the full
   resolution file settled the geometry in one round and also produced the icons.
   *Lesson:* trace first. → `lcd-photo-trace`, `PRODUCT.md` principle 2.

4. **Performance was not considered until Ivan said the buttons took seconds.** The face redrew
   everything every second, iterated four hours of heart rate history once a minute, and printed
   about 240 diagnostic lines to flash at every start. The simulator showed none of it.
   *Lesson:* the cost model of the device is part of the design, and diagnostics that write to flash
   are removed in the same build that reads them. → ADR-0002, `watchface-dev` §3.

5. **The simulator hid three device behaviours:** the clipped last glyph column, the bezel covering
   row 175 and the bottom-left corner, and different text metrics for centred text. All three were
   found by photographing our own build and tracing it.
   *Lesson:* a photo of our build is a debugger. → `lcd-photo-trace` §5.

6. **Platform limits were found by crashing into them:** the 2-colour palette (three attempts at
   the half-tone minutes before making a font), resource bitmaps in a buffered bitmap, text
   background in a buffer. Each cost a build, none cost a deploy, because the simulator enforces them.
   *Lesson:* recorded as traps so they are paid for once. → `watchface-dev` §3.

7. **A first fit of the pixel grid was 1 % off in scale** and made 38-row digits look 39 rows tall,
   which nearly sent me building a taller font. Tracing our own build (known to be 38) exposed it.
   *Lesson:* calibrate the trace on a known size. → `lcd-photo-trace` §4.

## What worked

- Asking for the photo files instead of working from the chat images.
- Measuring simulator captures with a script after every build: no build went out with a position
  that differed from its target.
- Generating fonts and icons from scripts: each of Ivan's adjustments was a parameter change.
- Reading the watch's own log once to confirm that heart rate, location and sun events were real
  data, instead of arguing from the picture.
- Short status lines during long stretches of work.

## Open

- The half-tone is lighter than stock by request; the stock pattern measured as a checker (PRODUCT §4).
- Only one weather state of the stock face has ever been photographed. The other icons are ours.
- The trace origin is known to ±1 px. Nothing visible depends on it now, since Ivan accepted the layout.
