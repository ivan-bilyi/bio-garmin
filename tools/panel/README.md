# Faces panel

An artifact page that shows every face of this repo live: each face drawn into a 176×176 canvas
from its own sprites by a JavaScript port of its drawing code (`page.html`), under the simulator
skin. Time, seconds and day/night are real (the viewer's clock, sun events from the snapshot).
Finished faces show the real alert and weather as of the last rebuild. Prototypes take a random
state every 4 s.

Rebuild:

1. `tools/panel/glyphs.sh` — once, or after a device-file update: captures the system fonts
   (`FONT_GLANCE_NUMBER`, `FONT_SMALL`) from the simulator. The Mac must be unlocked.
2. `python3 tools/trace/rescaled_render.py render ...` — only for the bonoos recovery steps shown on
   the page (`programs/2026-11-bonoos/BRIEF.md`); the face itself is drawn from `bonoos/`.
3. `python3 tools/panel/build.py` — sprites, a fresh snapshot (alert service with `local/alert.conf`,
   Open-Meteo and sun times for `local/panel.conf`), the page in `local/panel/index.html`.
4. Publish `local/panel/index.html` with `skin.png` and `screens/recon-*.png` to the panel's artifact.

Everything under `local/panel/` stays out of git: it carries Garmin's system font glyphs and the
recovered stock face. Only derived values (temperature, weather kind, sun times, the alert answer)
reach the page, never the place or the token.

Checking the port: `node local/panel/render.mjs <now|v2|v1|bonoos> <epoch> out.pgm ['{"hr":80}']`
draws one face headless. Compare it with a simulator capture taken at the same minute and with the
same snapshot. A difference outside the seconds and the live numbers is a porting error.

When a face's drawing code changes, change its port in `page.html` in the same piece of work.
