#!/usr/bin/env bash
# env.sh — shared paths for the tools. Source it; it only sets variables.
#   CIQ_HOME       where the Connect IQ SDK, SDK Manager and the developer key live (default ~/connectiq)
#   CIQ_SDK        the SDK directory (newest under $CIQ_HOME/sdk)
#   CIQ_KEY        developer key (never in git)
#   CIQ_DEVICE     build target: instinct2x (Ivan's watch, the default) or another watch bonoos lists
#   APP            which face: tactical (Tactical HR, the default) or bonoos; sets JUNGLE, PRG,
#                  WATCH_PRG_NAME (its file in GARMIN/Apps) and DEPLOY_REC (its last-deploy record)

# The project root, from this file's own path. Sourced from bash, BASH_SOURCE names the file; sourced
# from zsh (the shell of an agent session) it is empty, and with it the root came out as the parent
# of the current directory: a build once landed in ~/projects/bin. zsh names the file with %x.
if [ -n "${BASH_SOURCE[0]:-}" ]; then
  _env_sh="${BASH_SOURCE[0]}"
elif [ -n "${ZSH_VERSION:-}" ]; then
  eval '_env_sh="${(%):-%x}"'
else
  _env_sh=""
fi
ROOT="$(cd "$(dirname "${_env_sh:-/nonexistent}")/.." 2>/dev/null && pwd)"
unset _env_sh
if [ ! -f "$ROOT/tools/env.sh" ] || [ ! -f "$ROOT/monkey.jungle" ]; then
  echo "env.sh: cannot tell the project root (got '$ROOT'); run a tool script, e.g. tools/build.sh" >&2
  case $- in *i*) return 1 ;; *) exit 1 ;; esac
fi
CIQ_HOME="${CIQ_HOME:-$HOME/connectiq}"
CIQ_SDK="${CIQ_SDK:-$(ls -d "$CIQ_HOME"/sdk/connectiq-sdk-mac-* 2>/dev/null | sort | tail -1)}"
CIQ_KEY="${CIQ_KEY:-$CIQ_HOME/developer_key.der}"
CIQ_DEVICE="${CIQ_DEVICE:-instinct2x}"
CIQ_DEVICES_DIR="$HOME/Library/Application Support/Garmin/ConnectIQ/Devices"
APP="${APP:-tactical}"
# CIQ_DEVICE=instincte45mm (Instinct E 45 mm, a friend's watch) builds bonoos for that watch: its files are named
# after the device, so they never take the place of the 2X build. Tactical HR is 2X only.
dev_sfx=""; [ "$CIQ_DEVICE" = instinct2x ] || dev_sfx="-$CIQ_DEVICE"
case "$APP" in
  tactical) JUNGLE="$ROOT/monkey.jungle"; PRG_DEFAULT="$ROOT/bin/TacticalHR.prg"
            WATCH_PRG_NAME="TACTHR.PRG"; DEPLOY_REC="$ROOT/bin/LAST_DEPLOY" ;;
  bonoos)   JUNGLE="$ROOT/bonoos/monkey.jungle"; PRG_DEFAULT="$ROOT/bin/Bonoos$dev_sfx.prg"
            WATCH_PRG_NAME="BONOOS.PRG"; DEPLOY_REC="$ROOT/bin/LAST_DEPLOY.bonoos" ;;
  *) echo "APP: tactical or bonoos, not '$APP'" >&2; exit 1 ;;
esac
[ "$APP" = tactical ] && [ -n "$dev_sfx" ] && { echo "Tactical HR is built for instinct2x only, not $CIQ_DEVICE" >&2; exit 1; }
PRG="${PRG:-$PRG_DEFAULT}"      # PRG=... builds, runs or deploys another file (e.g. an older copy)
# Everything a tool writes stays inside the project: a relative PRG is taken from the project root,
# wherever the tool is run from, and a path outside the project is refused.
case "$PRG" in /*) ;; *) PRG="$ROOT/$PRG" ;; esac
case "$PRG" in
  *"/../"*|*/..) echo "PRG: no '..' in the path, got '$PRG'" >&2; exit 1 ;;
  "$ROOT"/*) ;;
  *) echo "PRG must be inside the project ($ROOT), not '$PRG'" >&2; exit 1 ;;
esac
JAVA_BIN="${JAVA_BIN:-/opt/homebrew/opt/openjdk@21/bin}"
[ -d "$JAVA_BIN" ] && PATH="$JAVA_BIN:$PATH"
export PATH
