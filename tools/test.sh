#!/bin/sh
# Runs gameplay tests headless with a watchdog.
#   tools/test.sh [filter] [--shots DIR]   (set WINDOWED=1 to render, required for --shots)
cd "$(dirname "$0")/.." || exit 1
LIMIT=${LIMIT:-600}
if [ -n "$WINDOWED" ]; then MODE=""; else MODE="--headless"; fi
# A fresh checkout or worktree has no import cache yet.
[ -d .godot/imported ] || godot --headless --path . --import > /dev/null 2>&1
# A script that does not parse makes every test fail for the wrong reason.
tools/check.sh > /dev/null || { tools/check.sh; echo "test.sh: fix script errors first"; exit 1; }
# The suite runs on scripted model backends, never a live server.
export FAULTLINE_LLM_URL=off
exec perl -e 'alarm shift; exec @ARGV' "$LIMIT" godot $MODE --path . --fixed-fps 60 -s tests/run.gd -- "$@"
