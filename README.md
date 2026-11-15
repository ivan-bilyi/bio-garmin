# bio-garmin

Ivan's personal Garmin watch software. Today it holds one thing: **Tactical HR**, a Connect IQ watch
face for the Instinct 2X Solar that reproduces the stock face he likes, shows heart rate and steps
as numbers, and has a place for the air-raid alert state.

![Tactical HR in the simulator](docs/reference/tactical-hr-simulator.png)

| Start with | What |
|---|---|
| [`CLAUDE.md`](CLAUDE.md) | how work is done here: toolchain, the build → simulator → watch loop, device facts, where lessons go |
| [`PRODUCT.md`](PRODUCT.md) | the canon: what the face is for, principles, boundaries |
| [`programs/`](programs/) | one folder per piece of work: brief, decisions, findings |
| [`docs/adr/`](docs/adr/) | design decisions |
| [`docs/reference/`](docs/reference/) | the stock face traced pixel by pixel, and the current simulator render |

## Tools

- `tools/status.sh`: toolchain, build freshness, what was last put on the watch, repo state. Read-only.
- `tools/build.sh [--release]`: regenerate fonts and icons, compile `bin/TacticalHR.prg`.
- `tools/sim.sh [--shot out.png | --low-power | --high-power]`: run the build in the simulator, capture its screen.
- `tools/deploy.sh [--log | --fetch-log]`: copy the build to the watch over USB, verify, eject.
- `tools/trace/lcd_grid.py`: recover the watch screen pixel by pixel from a photo.
- `tools/make_fonts.py`, `tools/make_icons.py`: generators for `resources/fonts` and `resources/drawables`.
- `tools/session-start.sh`: the snapshot injected at session start (wired in `.claude/settings.json`).

The Connect IQ SDK, the SDK Manager and the developer key live outside the repo in `~/connectiq`.

## Relation to the Chuck ecosystem

This repo is a sibling of the `chuck-norris*` repos in `~/projects/`. Anything that has to run as a
service (for example a feed the watch polls) is hosted on Rancho and is planned and landed from the
`chuck-norris` orchestrator, not from here. This repo owns the watch side.
