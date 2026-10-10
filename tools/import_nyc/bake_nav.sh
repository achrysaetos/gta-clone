#!/bin/sh
# Bakes the navmesh tiles of every NYC level into assets/nyc/<level>_nav.res.
#   tools/import_nyc/bake_nav.sh
# Run it after build.sh or after changing anything that collides in an NYC
# level; test_nyc_life fails while a saved bake no longer matches the level.
cd "$(dirname "$0")/../.." || exit 1
[ -d .godot/imported ] || godot --headless --path . --import > /dev/null 2>&1
godot --headless --path . -s tools/import_nyc/bake_nav.gd
