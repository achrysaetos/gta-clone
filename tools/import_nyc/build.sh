#!/bin/sh
# Rebuilds assets/nyc/<area>.json from NYC open data (see SOURCES.md):
# flatiron (the prototype box) and madison_square (the full default area).
#   tools/import_nyc/build.sh
# Raw downloads are cached in $NYC_CACHE (default $TMPDIR/faultline-nyc) and
# fetched only when missing; delete the cache to refetch. With a warm cache
# the output is byte-identical between runs.
cd "$(dirname "$0")/../.." || exit 1
CACHE="${NYC_CACHE:-${TMPDIR:-/tmp}/faultline-nyc}"
python3 -I tools/import_nyc/import_nyc.py "$CACHE" assets/nyc/flatiron.json flatiron || exit 1
python3 -I tools/import_nyc/import_nyc.py "$CACHE" assets/nyc/madison_square.json madison_square
