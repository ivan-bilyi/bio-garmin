#!/usr/bin/env bash
# sim.sh — run the current build in the Connect IQ simulator.
#   tools/sim.sh                 start the simulator if needed and load bin/TacticalHR.prg,
#                                with the Instinct 2X Solar Tactical skin (tools/skin.sh)
#   tools/sim.sh --shot out.png  also save a screen capture (176x176) and a 4x copy (out.png.4x.png)
#   tools/sim.sh --capture out.png   capture what is running now, without reloading the app
#   tools/sim.sh --bg-event      fire a temporal background event (runs the alert service)
#   tools/sim.sh --low-power     switch the simulated display to low power ("Always-Active")
#   tools/sim.sh --high-power    back to high power
# Captures and display-mode switches drive the simulator's menus through System Events,
# so the terminal needs the macOS Accessibility permission.
set -euo pipefail
. "$(dirname "$0")/env.sh"

menu() { # menu "<AppleScript menu path>"
  osascript >/dev/null <<A
tell application "System Events"
  set frontmost of process "simulator" to true
  delay 0.4
  tell process "simulator" to click $1
end tell
A
}

case "${1:-}" in
  --low-power)  menu 'menu item "Always-Active" of menu 1 of menu item "Display Mode" of menu 1 of menu bar item "Settings" of menu bar 1'; exit 0 ;;
  --high-power) menu 'menu item "High Power" of menu 1 of menu item "Display Mode" of menu 1 of menu bar item "Settings" of menu bar 1'; exit 0 ;;
esac

if [ "${1:-}" = "--bg-event" ]; then
  osascript >/dev/null <<A
tell application "System Events"
  set frontmost of process "simulator" to true
  delay 0.4
  tell process "simulator"
    click menu item "Background Events" of menu 1 of menu bar item "Simulation" of menu bar 1
    delay 1
    click button "OK" of window "Background Events"
  end tell
end tell
A
  exit 0
fi

LOG="${TMPDIR:-/tmp}/bio-garmin-sim.log"
if [ "${1:-}" != "--capture" ]; then
  [ -f "$PRG" ] || { echo "no build: run tools/build.sh" >&2; exit 1; }
  # The Tactical skin (tools/skin.sh). A running simulator may keep the skin it started with.
  if [ -n "$("$ROOT/tools/skin.sh")" ] && pgrep -f "ConnectIQ.app" >/dev/null; then
    echo "skin changed: restarting the simulator"
    pkill -f "ConnectIQ.app/Contents/MacOS/simulator" || true; sleep 2
  fi
  pgrep -f "ConnectIQ.app" >/dev/null || { open "$CIQ_SDK/bin/ConnectIQ.app"; sleep 6; }
  pkill -f MonkeyDoDeux 2>/dev/null || true
  pkill -f "$CIQ_SDK/bin/shell" 2>/dev/null || true   # a stale helper keeps the old app running
  sleep 1
  ( "$CIQ_SDK/bin/monkeydo" "$PRG" "$CIQ_DEVICE" > "$LOG" 2>&1 & )
  sleep 8
  if grep -q "Exception\|app crash" "$LOG"; then echo "SIMULATOR ERROR:"; cat "$LOG"; exit 1; fi
  echo "running in simulator (log: $LOG)"
fi

if [ "${1:-}" = "--shot" ] || [ "${1:-}" = "--capture" ]; then
  out="${2:?usage: sim.sh --shot|--capture out.png}"
  name="bio_garmin_shot_$$"
  # The save panel always opens in ~/Documents; save there and move.
  osascript >/dev/null <<A
tell application "System Events"
  set frontmost of process "simulator" to true
  delay 0.4
  tell process "simulator"
    click menu item "Save Screen Capture" of menu 1 of menu bar item "File" of menu bar 1
    delay 1.5
    set value of text field "Save As:" of splitter group 1 of window "Save" to "$name"
    delay 0.4
    click button "Save" of splitter group 1 of window "Save"
    delay 1.2
  end tell
end tell
A
  mv "$HOME/Documents/$name.png" "$out"
  python3 - "$out" <<'PY'
import sys
from PIL import Image
im = Image.open(sys.argv[1])
im.resize((im.width * 4, im.height * 4), Image.NEAREST).save(sys.argv[1] + ".4x.png")
PY
  echo "capture: $out (+ .4x.png)"
fi
