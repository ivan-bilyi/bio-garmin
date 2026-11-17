#!/usr/bin/env bash
# test.sh — compile the unit tests ((:test) code under source/tests/) and run them in the simulator.
#   tools/test.sh            all tests
#   tools/test.sh <name>     one test function
# Uses the generated sources of the last tools/build.sh. Leaves the simulator running the test
# build: run tools/sim.sh afterwards to look at the face again.
set -euo pipefail
. "$(dirname "$0")/env.sh"
cd "$ROOT"
[ -f source/local/Config.mc ] || { echo "no generated sources: run tools/build.sh first" >&2; exit 1; }
out=bin/TacticalHR-test.prg
rm -f "$out"
"$CIQ_SDK/bin/monkeyc" -f monkey.jungle -o "$out" -y "$CIQ_KEY" -d "$CIQ_DEVICE" -w -t 2>&1 \
  | grep -v "launcher icon" || true
[ -f "$out" ] || { echo "test build failed" >&2; exit 1; }
pgrep -x simulator >/dev/null || { open "$CIQ_SDK/bin/ConnectIQ.app"; sleep 6; }
pkill -f MonkeyDoDeux 2>/dev/null || true
pkill -f "$CIQ_SDK/bin/shell" 2>/dev/null || true
sleep 1
log="${TMPDIR:-/tmp}/bio-garmin-test.log"
# monkeydo exits 1 even when every test passes: the log's summary line decides
"$CIQ_SDK/bin/monkeydo" "$out" "$CIQ_DEVICE" -t ${1:+"$1"} 2>&1 | tee "$log" || true
grep -q "^PASSED" "$log"
