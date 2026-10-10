#!/bin/sh
# Plays the staged dialogue scenes (tests/dialogue_scenes.gd) against a running
# llama-server (or any OpenAI-compatible server) and records the turns.
#   tools/dialogue_smoke.sh [url] [--only a,b] [--out path]   (default http://127.0.0.1:8080)
#   tools/dialogue_smoke.sh --scripted                        offline baseline, no server
# Prints the machine load before and after, since latency depends on it.
# Not part of tools/test.sh: the suite never needs the server.
cd "$(dirname "$0")/.." || exit 1
[ -d .godot/imported ] || godot --headless --path . --import > /dev/null 2>&1
echo "load before: $(sysctl -n vm.loadavg)"
perl -e 'alarm shift; exec @ARGV' 1200 godot --headless --path . --fixed-fps 60 -s tools/dialogue_smoke.gd -- "$@"
status=$?
echo "load after: $(sysctl -n vm.loadavg)"
exit $status
