#!/bin/sh
# Runs gameplay tests headless with a watchdog.
#   tools/test.sh [filter] [--shots DIR]   (set WINDOWED=1 to render, required for --shots)
cd "$(dirname "$0")/.." || exit 1
LIMIT=${LIMIT:-600}
if [ -n "$WINDOWED" ]; then MODE=""; else MODE="--headless"; fi
exec perl -e 'alarm shift; exec @ARGV' "$LIMIT" godot $MODE --path . --fixed-fps 60 -s tests/run.gd -- "$@"
