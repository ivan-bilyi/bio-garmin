#!/usr/bin/env bash
# session-start.sh — compact snapshot injected at SessionStart (hook in .claude/settings.json).
# Local-only and fast: no network. Never fails the session.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

echo "[bio-garmin] snapshot · $(date +%F)"
"$ROOT/tools/status.sh" 2>/dev/null | sed 's/^/  /'

# Active programs: count tasks per phase and open decisions from each BRIEF.md
for brief in "$ROOT"/programs/*/BRIEF.md; do
  [ -f "$brief" ] || continue
  prog="$(basename "$(dirname "$brief")")"
  grep -qi '^- \*\*Created:\*\*.*Status:\*\* closed' "$brief" && continue
  # task ids: P1.2 (phase P1) or a letter and a number, B3 / S4 (one group per letter)
  phases="$(awk '
    /^- \[[ x]\] \*\*([A-Z][0-9]+\.[0-9]+|[A-Z][0-9]+)\*\*/ {
      if (match($0, /\*\*P[0-9]+\./)) p = substr($0, RSTART + 2, RLENGTH - 3)
      else { match($0, /\*\*[A-Z]/); p = substr($0, RSTART + 2, 1) }
      total[p]++; if ($0 ~ /^- \[x\]/) done[p]++
      if (!(p in seen)) { seen[p] = 1; order[++n] = p }
    }
    END { for (i = 1; i <= n; i++) { p = order[i]; printf "%s%s %d/%d", (i > 1 ? " · " : ""), p, done[p] + 0, total[p] } }
  ' "$brief")"
  open_d="$(grep -cE '^\| D[0-9]+ \|.*\| open \|$' "$brief")"
  echo "  program $prog: ${phases:-no tasks} · decisions open: $open_d → programs/$prog/BRIEF.md"
done
exit 0
