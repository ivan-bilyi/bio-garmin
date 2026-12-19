# ADR-0003 — bonoos is a second app; the faces share their logic through a base class

- **Date:** 2026-11-19
- **Status:** accepted

## Context

bonoos, the dark stock Instinct 3 Solar face with our alert in the round window
(`programs/2026-11-bonoos`), became a real face. It could be a layout of Tactical HR, chosen in
its menu, or a separate app in the watch's face list. Ivan chose a separate app (2026-11-19).

The two faces need the same behaviour apart from drawing:
- the alert answer, its age rule and the poll schedule, with the early window after a notification;
- the watch's position, stored for the background request;
- the weather, sunrise and sunset, and the heart rate.

That logic has been wrong in subtle ways before, and it has unit tests. Two copies of it would drift apart.

## Decision

1. bonoos is its own Connect IQ app in `bonoos/`: its own manifest and app id, view and resources.
   On the watch it is `GARMIN/Apps/BONOOS.PRG`.
2. **Shared code.** What the faces share lives in `source/shared/`:
   - `AlertService.mc`: the background run and `AlertPoll`;
   - `FaceApp.mc`: the app object's part that takes the background answer;
   - `FaceBase.mc`: a `WatchFace` subclass with the alert state, the schedule, the weather,
     position, sun and heart-rate logic.
   `BioFaceView` and `BonoosView` extend `FaceBase` and only draw.
3. **Shared resources and constants.** The round alert set moves to `resources/round/`. Both faces
   use it: Tactical HR through its resource folder, bonoos through its jungle (`../resources/round`).
   The generated build constants (`source/local/Config.mc`) are shared the same way.
4. **Tools.** The tools take `APP=bonoos` to build, run, deploy and report the second face;
   `tactical` is the default.

## Consequences

- **Moving the code.** It moved verbatim. The unit tests passed after the move, and a simulator
  capture of Tactical HR before and after was identical outside the seconds.
- **A change in `source/shared/` changes both faces.** Build both. The unit tests exercise it
  through Tactical HR.
- **Separate state on the watch.** Each face has its own storage and schedule:
  - after switching faces, the new one shows the alert as unknown until its first run;
  - its first request needs a position, which it stores at its first full minute;
  - it can stall on a wrong clock on its own (see the `watchface-dev` skill).
- **Only the active face polls.** Its background runs while it is the active face, so the two
  never poll at once.
