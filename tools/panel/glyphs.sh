#!/usr/bin/env bash
# glyphs.sh — capture the system fonts the face uses (FONT_GLANCE_NUMBER, FONT_SMALL) for the
# faces panel: a tiny app (tools/panel/glyphs) draws every glyph at a known origin and prints its
# advance; the simulator's capture and that log go to local/panel/sysglyphs.png and .log.
# The capture drives the simulator's menus: the Mac must be unlocked (Accessibility permission).
set -euo pipefail
. "$(dirname "$0")/../env.sh"
cd "$ROOT"
out=local/panel; mkdir -p "$out"
"$CIQ_SDK/bin/monkeyc" -f tools/panel/glyphs/monkey.jungle -o bin/glyphs.prg -y "$CIQ_KEY" -d "$CIQ_DEVICE" -w 2>&1 | grep -v "^BUILD" || true
pgrep -x simulator >/dev/null || { open "$CIQ_SDK/bin/ConnectIQ.app"; sleep 6; }
pkill -f MonkeyDoDeux 2>/dev/null || true
pkill -f "$CIQ_SDK/bin/shell" 2>/dev/null || true
sleep 1
"$CIQ_SDK/bin/monkeydo" bin/glyphs.prg "$CIQ_DEVICE" > "$out/sysglyphs.log" 2>&1 &
sleep 8
tools/sim.sh --capture "$out/sysglyphs.png" >/dev/null
grep -c " adv " "$out/sysglyphs.log" | xargs echo "glyphs logged:"
echo "now: python3 tools/panel/build.py; tools/sim.sh to load the face again"
