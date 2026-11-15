# Program: Tactical HR v1 — the stock face plus a heart rate number

- **Created:** 2026-11-14 · **Status:** closed 2026-11-14 (Ivan accepted the iteration)
- **Outcome:** a Connect IQ face on Ivan's Instinct 2X that matches the stock face and shows the
  current heart rate between the heart icon and the graph.

## Goal

"This is my favourite watch face; I want the heart rate value next to the graph at the bottom.
Make it and put it on my watch."

## Tasks

- [x] **P1.1** Toolchain on the Mac: Java, Connect IQ SDK, developer key, device files (Ivan's Garmin login).
- [x] **P1.2** First recreation from one photo; deployed.
- [x] **P1.3** Fidelity pass 1: seconds box, day/night bar, sun time, half-tone minutes, system fonts chosen by measurement.
- [x] **P1.4** Fidelity pass 2: screen traced from the photo; icons, frame, bar, date and fonts from traced pixels.
- [x] **P1.5** Performance: cached static layer, no logging, cheap first frame.
- [x] **P1.6** Device defects found by tracing our own build: clipped glyph column, bezel-hidden row and corner.
- [x] **P1.7** Ivan's adjustments: smaller heart rate digits, lighter half-tone, time column on one axis.
- [x] **P1.8** Project scaffolding: tools, canon, ADRs, skills, this record.

## Decisions

| ID | Decision | Status |
|---|---|---|
| D1 | Recreate the stock face in Connect IQ; it cannot be modified (ADR-0001) | decided |
| D2 | Cached static layer and generated assets (ADR-0002) | decided |
| D3 | Heart icon moved left and graph narrowed to fit the number | decided |
| D4 | Seconds linger 20 s after the watch dozes off | decided |
| D5 | Half-tone one pixel in three, lighter than stock | decided |

## Log

- 2026-11-14 — seven builds went to the watch in one session; the last one was accepted. What was
  learned is in `FINDINGS.md`, the `watchface-dev` and `lcd-photo-trace` skills, and `CLAUDE.md`.
