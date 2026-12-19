#!/usr/bin/env bash
# deploy.sh — copy the current build onto the watch over USB, verify, eject.
#   tools/deploy.sh          deploy bin/TacticalHR.prg (APP=bonoos: bin/Bonoos.prg as BONOOS.PRG)
#   tools/deploy.sh --log    also create Apps/LOGS/<name>.TXT so System.println output is captured
#                            (logging to flash makes the face load slowly: remove it afterwards)
#   tools/deploy.sh --fetch-log   print the captured log and delete it from the watch
# The watch mounts as a FAT volume named GARMIN. It installs the app when it is ejected and unplugged.
set -euo pipefail
. "$(dirname "$0")/env.sh"
# The watch on this Mac is Ivan's Instinct 2X; a build for another model goes to its owner as a file.
[ "$CIQ_DEVICE" = instinct2x ] || { echo "deploy.sh puts builds on Ivan's Instinct 2X; CIQ_DEVICE=$CIQ_DEVICE is not that" >&2; exit 1; }

dev="$(diskutil list external physical 2>/dev/null | grep -B3 -i 'GARMIN' | grep -o '/dev/disk[0-9]*' | head -1 || true)"
[ -n "$dev" ] || { echo "watch not found over USB (plug it in; USB mode must be Garmin / mass storage)" >&2; exit 1; }
[ -d /Volumes/GARMIN/GARMIN ] || { diskutil mount "$dev" >/dev/null; sleep 2; }
apps=/Volumes/GARMIN/GARMIN/Apps
[ -d "$apps" ] || { echo "cannot read $apps" >&2; exit 1; }
log_name="${WATCH_PRG_NAME%.PRG}"
part="$(grep -o '<PartNumber>[^<]*' /Volumes/GARMIN/GARMIN/GarminDevice.xml | head -1 | sed 's/<PartNumber>//')"

if [ "${1:-}" = "--fetch-log" ]; then
  cat "$apps/LOGS/$log_name.TXT" 2>/dev/null || echo "(no log on the watch)"
  rm -f "$apps/LOGS/$log_name.TXT" "$apps/LOGS/$log_name.BAK"; sync
  diskutil eject "$dev" >/dev/null; echo "log removed, watch ejected"; exit 0
fi

[ -f "$PRG" ] || { echo "no build: run tools/build.sh" >&2; exit 1; }
# -X: no extended attributes, so macOS writes no "._" file next to the app. A "._" file left by a
# cut-off copy is taken for an app by the watch, which logs a signature failure for it.
find /Volumes/GARMIN -name '._*' -delete 2>/dev/null || true
cp -X "$PRG" "$apps/$WATCH_PRG_NAME"
if [ "${1:-}" = "--log" ]; then : > "$apps/LOGS/$log_name.TXT"; else rm -f "$apps/LOGS/$log_name.TXT" "$apps/LOGS/$log_name.BAK"; fi
sync
cmp "$PRG" "$apps/$WATCH_PRG_NAME" || { echo "VERIFY FAILED: copy differs" >&2; exit 1; }
find /Volumes/GARMIN -name '._*' -delete 2>/dev/null || true
sha="$(shasum -a 256 "$PRG" | cut -c1-12)"
git_rev="$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo nogit)"
dirty="$(git -C "$ROOT" status --porcelain 2>/dev/null | wc -l | tr -d ' ')"
printf 'deployed_at=%s\nprg_sha256=%s\ngit=%s\ndirty=%s\nwatch_part=%s\n' "$(date '+%F %T')" "$sha" "$git_rev" "$dirty" "$part" > "$DEPLOY_REC"
diskutil eject "$dev" >/dev/null
echo "deployed $APP $sha (git $git_rev, dirty $dirty) to watch $part; ejected — unplug the cable"
