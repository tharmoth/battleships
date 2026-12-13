#!/usr/bin/env bash
# Runs the headless test suite. Usage: ./run_tests.sh [name-filter]
# Set GODOT to your Godot 4.7 binary if it is not on PATH as `godot`.
set -euo pipefail
GODOT="${GODOT:-godot}"
cd "$(dirname "$0")"
if [ ! -d .godot ]; then
	"$GODOT" --headless --import >/dev/null 2>&1 || true
fi
exec "$GODOT" --headless --script res://tests/run_tests.gd -- "$@"
