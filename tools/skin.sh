#!/usr/bin/env bash
# skin.sh — the picture of the watch the simulator draws around the screen.
#   tools/skin.sh            install the Instinct 2X Solar Tactical (Coyote Tan) skin; prints
#                            "skin: installed" when it changed the file, nothing otherwise
#   tools/skin.sh --stock    put Garmin's stock skin back
#   tools/skin.sh --status   which one is installed
# The skin is a device file, $CIQ_DEVICES_DIR/$CIQ_DEVICE/$CIQ_DEVICE.png; the stock one is kept
# beside it as $CIQ_DEVICE.stock.png. Ours carries a PNG text tag, so a file without it is stock:
# that is how a new stock skin from an SDK Manager update is noticed and kept.
# A running simulator may keep the skin it started with; tools/sim.sh restarts it after a change.
set -euo pipefail
. "$(dirname "$0")/env.sh"
dev="$CIQ_DEVICES_DIR/$CIQ_DEVICE"
cur="$dev/$CIQ_DEVICE.png"
stock="$dev/$CIQ_DEVICE.stock.png"
built="$ROOT/bin/skin/$CIQ_DEVICE-tactical.png"
[ -f "$cur" ] || { echo "skin: no device files for $CIQ_DEVICE" >&2; exit 1; }
ours() { LC_ALL=C grep -q "bio-garmin tools/make_skin.py" "$1"; }

ours "$cur" || cmp -s "$cur" "$stock" 2>/dev/null || cp "$cur" "$stock"

case "${1:-}" in
  --status) if ours "$cur"; then echo "skin: tactical"; else echo "skin: stock"; fi; exit 0 ;;
  --stock)  cmp -s "$stock" "$cur" || { cp "$stock" "$cur"; echo "skin: stock restored"; }; exit 0 ;;
esac

if [ ! -f "$built" ] || [ -n "$(find "$ROOT/tools/make_skin.py" "$ROOT/tools/src/skin" "$stock" -newer "$built" 2>/dev/null)" ]; then
  mkdir -p "$(dirname "$built")"
  python3 "$ROOT/tools/make_skin.py" "$stock" "$built"
fi
cmp -s "$built" "$cur" || { cp "$built" "$cur"; echo "skin: installed"; }
