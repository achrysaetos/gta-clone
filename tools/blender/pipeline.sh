#!/bin/sh
# Full asset loop: generate -> validate -> Godot import -> contact sheets.
#   tools/blender/pipeline.sh            # everything
#   tools/blender/pipeline.sh car_sedan  # rebuild one asset, still validate + render all
set -e
cd "$(dirname "$0")/../.."
BLENDER=${BLENDER:-/opt/homebrew/bin/blender}
GODOT=${GODOT:-/opt/homebrew/bin/godot}
if [ $# -gt 0 ]; then
	"$BLENDER" -b --factory-startup --python-exit-code 1 -P tools/blender/build_all.py -- "$@"
else
	"$BLENDER" -b --factory-startup --python-exit-code 1 -P tools/blender/build_all.py
fi
status=0
log=$(mktemp)
"$BLENDER" -b --factory-startup --python-exit-code 1 -P tools/blender/validate.py >"$log" || status=$?
grep '^\[validate\]\|^  ' "$log"
"$GODOT" --headless --path . --import
# baked assets need the shared Palette material wired in via import settings, then a reimport
python3 tools/blender/godot_import.py
"$GODOT" --headless --path . -s tools/blender/palette_material.gd
"$GODOT" --headless --path . --import
"$GODOT" --path . tools/render_assets.tscn
exit $status
