#!/bin/sh
# Parse-checks every script by running a headless import. Prints each script
# error with its location; exits nonzero if any were found.
cd "$(dirname "$0")/.." || exit 1
out=$(godot --headless --path . --import 2>&1)
errs=$(printf '%s\n' "$out" | grep -A1 -E "SCRIPT ERROR|^ERROR" | grep -v "^--$")
if [ -n "$errs" ]; then
  printf '%s\n' "$errs"
  exit 1
fi
echo "check: no script errors"
