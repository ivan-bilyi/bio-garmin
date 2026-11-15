#!/usr/bin/env bash
# status.sh — deterministic snapshot of this project. Read-only, no network.
#   toolchain, build freshness, what is on the watch (last deploy record), repo state.
set -u
. "$(dirname "$0")/env.sh"
ok() { [ "$1" = 1 ] && echo ok || echo MISSING; }
sdk=0; [ -x "$CIQ_SDK/bin/monkeyc" ] && sdk=1
key=0; [ -f "$CIQ_KEY" ] && key=1
devf=0; [ -d "$CIQ_DEVICES_DIR/$CIQ_DEVICE" ] && devf=1
java=0; command -v java >/dev/null 2>&1 && java -version >/dev/null 2>&1 && java=1
skin="$(LC_ALL=C grep -q "bio-garmin tools/make_skin.py" "$CIQ_DEVICES_DIR/$CIQ_DEVICE/$CIQ_DEVICE.png" 2>/dev/null && echo tactical || echo stock)"
echo "toolchain: sdk $(ok $sdk) ($(basename "${CIQ_SDK:-none}")) · java $(ok $java) · key $(ok $key) · device files $CIQ_DEVICE $(ok $devf) · sim skin $skin"
if [ -f "$PRG" ]; then
  newer="$(find "$ROOT/source" "$ROOT/resources" "$ROOT/tools" "$ROOT/manifest.xml" -newer "$PRG" -type f 2>/dev/null | grep -v '/resources/fonts/\|/resources/drawables/.*png\|/tools/.*skin' | wc -l | tr -d ' ')"
  echo "build: $(stat -f '%Sm' -t '%F %R' "$PRG"), sha $(shasum -a 256 "$PRG" | cut -c1-12)$([ "$newer" != 0 ] && echo " — STALE: $newer source file(s) newer")"
else
  echo "build: none (tools/build.sh)"
fi
if [ -f "$ROOT/bin/LAST_DEPLOY" ]; then
  echo "on watch (last deploy): $(tr '\n' ' ' < "$ROOT/bin/LAST_DEPLOY")"
else
  echo "on watch: no deploy record"
fi
if diskutil list external physical 2>/dev/null | grep -qi garmin; then echo "watch: connected over USB"; else echo "watch: not connected"; fi
if [ -d "$ROOT/.git" ]; then
  echo "repo: $(git -C "$ROOT" rev-parse --abbrev-ref HEAD) · dirty $(git -C "$ROOT" status --porcelain | wc -l | tr -d ' ') · last $(git -C "$ROOT" log -1 --format='%cs %s' 2>/dev/null)"
fi
