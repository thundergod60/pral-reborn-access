#!/usr/bin/env bash
# PRAL report helper — copies the diagnostic logs into one folder to share with a bug report.
#
#   ./report.sh <game folder>      (or set PRAL_GAME)
#
# Reads only the files PRAL and PokeAccess write under accessibility/data/; changes nothing in the game.
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
GAME="${1:-${PRAL_GAME:-}}"

if [ -z "$GAME" ]; then
  printf 'usage: %s <game folder>\n' "$0" >&2
  exit 1
fi

DATA="$GAME/accessibility/data"
if [ ! -d "$DATA" ]; then
  printf 'error: no accessibility/data in %s\n' "$GAME" >&2
  exit 1
fi

OUT="$HERE/pral-report-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$OUT"
n=0
for f in pral_check.txt hook_loaded.txt loader_error.txt speech_log.txt \
         launch_history.txt boot_timing.txt pral_timing.txt settings.ini; do
  if [ -f "$DATA/$f" ]; then
    cp "$DATA/$f" "$OUT/$f"
    n=$((n + 1))
  fi
done

if [ "$n" -eq 0 ]; then
  rmdir "$OUT"
  printf 'error: no PRAL log files found in %s\n' "$DATA" >&2
  exit 1
fi

printf 'wrote %d files to %s\n' "$n" "$OUT"
printf 'check the files for personal text before you share the folder.\n'
