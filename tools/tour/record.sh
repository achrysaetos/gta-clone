#!/bin/sh
# Records the demo reel with Movie Maker against the live model server.
#   tools/tour/record.sh OUT_DIR [--only NAME,...]
# Writes OUT_DIR/raw.avi, OUT_DIR/shots/*.png and OUT_DIR/shots/demo.json.
# Then: python3 tools/tour/edit.py OUT_DIR
cd "$(dirname "$0")/../.." || exit 1
OUT=${1:?usage: record.sh OUT_DIR [--only NAME,...]}
shift
mkdir -p "$OUT/shots"
[ -d .godot/imported ] || godot --headless --path . --import > /dev/null 2>&1
exec perl -e 'alarm shift; exec @ARGV' "${LIMIT:-1800}" godot --path . --write-movie "$OUT/raw.avi" --fixed-fps 30 \
	-s tools/tour/demo_main.gd -- --shots "$OUT/shots" "$@"
