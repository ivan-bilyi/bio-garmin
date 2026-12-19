#!/usr/bin/env bash
# gift.sh — build bonoos for someone else's watch and pack it for its owner, who installs it from a Mac.
#   LABEL=bonoos CIQ_DEVICE=instincte45mm tools/gift.sh
# LABEL names the watch's token file, local/alert.<label>.conf (from the alert service). Writes
# local/<label>-gift/ (git-ignored):
#   bonoos-<device>/BONOOS.PRG           a release build: a debug build carries this Mac's paths
#   bonoos-<device>/встановити.command   the installer, tools/gift/install.command filled in
#   bonoos-<device>/ІНСТРУКЦІЯ.txt       the owner's instructions, tools/gift/instructions-uk.txt filled in
#   bonoos-<device>.zip                  the folder, ready to send
#   GIFT                                 what went in: date, device, sha, git state
set -euo pipefail
label="${LABEL:?LABEL=<owner>, as in local/alert.<owner>.conf}"
case "$label" in *[!a-z0-9_-]*) echo "LABEL: lower-case letters, digits, '-' and '_' only" >&2; exit 1 ;; esac
export APP=bonoos
. "$(dirname "$0")/env.sh"
cd "$ROOT"
conf="local/alert.$label.conf"
[ -f "$conf" ] || { echo "no $conf: the watch's token comes from the alert service" >&2; exit 1; }
spec="$CIQ_DEVICES_DIR/$CIQ_DEVICE/compiler.json"
[ -f "$spec" ] || { echo "device files for $CIQ_DEVICE missing: download them in the SDK Manager" >&2; exit 1; }
# The model as the owner reads it ("Instinct E 45 мм"), and the part numbers the installer checks.
model="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["displayName"])' "$spec" \
  | sed -e 's/®//g' -e 's/\([0-9]\)mm/\1 мм/')"
parts="$(python3 -c 'import json,sys; print(" ".join(p["number"] for p in json.load(open(sys.argv[1]))["partNumbers"]))' "$spec")"

name="bonoos-$CIQ_DEVICE"
out="local/$label-gift"
pkg="$out/$name"
rm -rf "$pkg" "$out/$name.zip" "$out/GIFT"
mkdir -p "$pkg"
ALERT_CONF="$conf" PRG="$pkg/$WATCH_PRG_NAME" tools/build.sh --release

# The build must carry this watch's address and token (compared, never printed).
python3 - "$conf" source/local/Config.mc <<'PY'
import re, sys
conf = dict(l.split("=", 1) for l in open(sys.argv[1]).read().split() if "=" in l)
mc = open(sys.argv[2]).read()
got = {k: re.search(r'%s = "([^"]*)"' % k, mc).group(1) for k in ("ALERT_URL", "ALERT_TOKEN")}
ok = conf.get("URL") and conf.get("TOKEN") and got["ALERT_URL"] == conf["URL"] and got["ALERT_TOKEN"] == conf["TOKEN"]
for flag in ("DEMO_ALERTS", "DIAG", "DEMO_WEATHER"):
    ok = ok and re.search(r"%s = false;" % flag, mc)
sys.exit(0 if ok else "the build does not carry %s's address and token, or is a demo/diag build" % sys.argv[1])
PY

fill() {
  sed -e "s|@MODEL@|$model|g" -e "s|@PARTS@|$parts|g" -e "s|@PRG_NAME@|$WATCH_PRG_NAME|g" \
      -e "s|@FOLDER@|$name|g" "$1"
}
fill tools/gift/install.command > "$pkg/встановити.command"
chmod 755 "$pkg/встановити.command"
fill tools/gift/instructions-uk.txt > "$pkg/ІНСТРУКЦІЯ.txt"
xattr -cr "$pkg"
# The archive marks its names as UTF-8 (ditto does not, and unzippers other than the Mac's garble
# the Cyrillic names), keeps the installer's execute bit, and carries no extended attributes.
python3 - "$out" "$name" <<'PY'
import os, sys, zipfile
out, name = sys.argv[1:]
with zipfile.ZipFile(os.path.join(out, name + ".zip"), "w", zipfile.ZIP_DEFLATED) as z:
    z.write(os.path.join(out, name), name + "/")
    for f in sorted(os.listdir(os.path.join(out, name))):
        z.write(os.path.join(out, name, f), name + "/" + f)
PY

sha="$(shasum -a 256 "$pkg/$WATCH_PRG_NAME" | cut -c1-12)"
git_rev="$(git rev-parse --short HEAD 2>/dev/null || echo nogit)"
dirty="$(git status --porcelain 2>/dev/null | wc -l | tr -d ' ')"
printf 'built_at=%s\ndevice=%s\nmodel=%s\nprg_sha256=%s\ngit=%s\ndirty=%s\n' \
  "$(date '+%F %T')" "$CIQ_DEVICE" "$model" "$sha" "$git_rev" "$dirty" > "$out/GIFT"
echo "gift for $label ($model): $out/$name.zip, $WATCH_PRG_NAME $sha (git $git_rev, dirty $dirty)"
