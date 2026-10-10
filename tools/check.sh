#!/bin/sh
# Parse-checks every script: a headless import, then tools/parse_all.gd. Prints each script
# error with its location; exits nonzero if any were found.
cd "$(dirname "$0")/.." || exit 1
# Single writer: only Interp applies deltas to a Store or Overlay.
writers=$(grep -rniE --include='*.gd' '(store|overlay)[a-z0-9_.()]*\.apply\(' src tests | grep -v '^src/sim/world/interp.gd:')
if [ -n "$writers" ]; then
  printf '%s\n' "$writers"
  echo "check: Store.apply is called outside src/sim/world/interp.gd"
  exit 1
fi
out=$(godot --headless --path . --import 2>&1)
# The import parses only what it imports; this compiles tests/ and tools/ too.
out="$out
$(godot --headless --path . -s tools/parse_all.gd 2>&1)"
errs=$(printf '%s\n' "$out" | grep -A1 -E "SCRIPT ERROR|^ERROR" | grep -v "^--$")
if [ -n "$errs" ]; then
  printf '%s\n' "$errs"
  exit 1
fi
echo "check: no script errors"
