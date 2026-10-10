#!/bin/sh
# Plays the staged dialogue scenes against a running llama-server (or any
# OpenAI-compatible server) and records tests/fixtures/dialogue_live.json.
#   tools/dialogue_smoke.sh [url]      (default http://127.0.0.1:8080)
# Not part of tools/test.sh: the suite never needs the server.
cd "$(dirname "$0")/.." || exit 1
[ -d .godot/imported ] || godot --headless --path . --import > /dev/null 2>&1
exec perl -e 'alarm shift; exec @ARGV' 600 godot --headless --path . --fixed-fps 60 -s tools/dialogue_smoke.gd -- "$@"
