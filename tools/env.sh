#!/usr/bin/env bash
# env.sh — shared paths for the tools. Source it; it only sets variables.
#   CIQ_HOME       where the Connect IQ SDK, SDK Manager and the developer key live (default ~/connectiq)
#   CIQ_SDK        the SDK directory (newest under $CIQ_HOME/sdk)
#   CIQ_KEY        developer key (never in git)
#   CIQ_DEVICE     build target
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CIQ_HOME="${CIQ_HOME:-$HOME/connectiq}"
CIQ_SDK="${CIQ_SDK:-$(ls -d "$CIQ_HOME"/sdk/connectiq-sdk-mac-* 2>/dev/null | sort | tail -1)}"
CIQ_KEY="${CIQ_KEY:-$CIQ_HOME/developer_key.der}"
CIQ_DEVICE="${CIQ_DEVICE:-instinct2x}"
CIQ_DEVICES_DIR="$HOME/Library/Application Support/Garmin/ConnectIQ/Devices"
PRG="$ROOT/bin/TacticalHR.prg"
WATCH_PRG_NAME="TACTHR.PRG"
JAVA_BIN="${JAVA_BIN:-/opt/homebrew/opt/openjdk@21/bin}"
[ -d "$JAVA_BIN" ] && PATH="$JAVA_BIN:$PATH"
export PATH
