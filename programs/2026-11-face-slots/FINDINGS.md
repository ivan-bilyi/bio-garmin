# Findings: face slots, the round alert set, the faces panel (2026-11-16)

## What happened

In one evening: Tactical HR got its own settings menu (round window and top block: weather or
alert), Ivan's round alert set went in (v2, then v3 the same evening), the top temperature moved
to the seconds' font after Ivan saw the first build on the wrist, and the faces panel became a
live page that draws every face from its own sprites. Two builds reached the watch. bonoos, the
recovered stock Instinct 3 face, was saved as a program with its own tool.

## What worked

- **Checking the port against the simulator, by script.** The panel's JavaScript drawing code was
  rendered headless (`local/panel/render.mjs`) and compared with simulator captures pixel by pixel.
  That found a real device behaviour, our .fnt fonts land one row lower than the y given, and
  proved the port exact everywhere else. The leftover differences each had a named cause (the
  simulator's own place for the sun, another minute, another weather sample).
- **A build switch instead of clicking through a menu the simulator cannot open.** `SLOTS=` fixes
  the slots for a capture; the menu's logic has a unit test, seen failing on two mutations.
- **Asking before building only where the answer changes the work.** Three questions, each answered
  at once: live data on the panel (a snapshot), bonoos's missing digits (built from our font), and
  where the temperature font changes (top block only).
- **Measuring glyph metrics instead of trusting `getTextWidthInPixels` for centring.** The seconds'
  font has uneven blank columns ("1": 3, "4": none); centring by ink gives equal margins.

## What cost time

- **The Mac locked while Ivan was away.** The simulator cannot be scripted or captured then, and
  an attempt leaves a stray Save window that breaks later captures. Waiting in the background for
  the unlock (and for the watch disk later) worked; the trap is in the `watchface-dev` skill.
- **Reading a diff picture by eye.** Red and blue edges were read as a sideways shift; it was a
  vertical one. A cross-correlation over small offsets settled it at once. Measure first.
- **The first bonoos used an assumed 1:1 pitch.** It was 8 % too small until the pitch was fitted
  from edge positions. A rescaled source needs its scale measured (`lcd-photo-trace` §5).
- **A copy cut off by the watch dropping off USB.** It left a macOS `._` file the watch took for an
  app. `deploy.sh` now copies with `cp -X` and clears `._*` before and after.
- **The simulator kept showing another app** after the glyph app ran; only a restart fixed it.

## Open

- S7: Ivan to look at the top temperature in the seconds' font; a real alert in the round window.
- air-alert P1.6: the night fix is on the watch; the next night with alerts should show 5-minute
  polling in the service log.
- bonoos B4/B5: real big digits, and whether it becomes a face.
- The panel's real data is a snapshot: refresh with `python3 tools/panel/build.py` and republish.
