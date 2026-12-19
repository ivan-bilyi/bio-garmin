#!/usr/bin/env bash
# run.sh — run one command against a Garmin watch that connects by MTP (the Instinct E), with the
# watch free for it. macOS's ptpcamerad (Image Capture) claims the watch and comes back, so it is
# stopped just before; another app holding the watch (Commander One, the Garmin Express service) is
# named and the run refused. Gives up after 120 s.
#   tools/mtp/run.sh mtp-filetree
#   tools/mtp/run.sh mtp-getfile <object id> <local file>
#   tools/mtp/run.sh python3 -I tools/mtp/ptp.py list
#   tools/mtp/run.sh python3 -I tools/mtp/send.py <local file> <folder object id> <name>
set -u
[ $# -gt 0 ] || { sed -n '2,9p' "$0"; exit 2; }
usb="$(ioreg -r -c IOUSBHostDevice -l -w0 2>/dev/null)"
grep -q '"idVendor" = 2334' <<<"$usb" || { echo "no Garmin watch on USB" >&2; exit 1; }
holder="$(awk '/"idVendor" = /{f=($0 ~ /= 2334$/)} f && /UsbExclusiveOwner/ {sub(/.*= "pid [0-9]+, /, ""); sub(/"$/, ""); print; exit}' <<<"$usb")"
case "$holder" in
  ""|ptpcamerad*) ;;
  *) echo "the watch is held by \"$holder\": quit it first" >&2; exit 1 ;;
esac
killall -9 ptpcamerad 2>/dev/null; perl -e 'select(undef,undef,undef,0.7)'
"$@" & p=$!
for _ in $(seq 1 120); do kill -0 $p 2>/dev/null || break; perl -e 'select(undef,undef,undef,1)'; done
kill $p 2>/dev/null; wait $p
