#!/usr/bin/env bash
# Parses every GDScript file and prints any errors. Usage: tools/check_scripts.sh
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
status=0
for f in $(find scripts tests tools -name '*.gd' | sort); do
	out=$("$GODOT" --headless --check-only --script "res://$f" 2>&1 | grep -E "SCRIPT ERROR|Parse Error|error" | grep -v "Failed to compile depended")
	if [ -n "$out" ]; then echo "== $f"; echo "$out"; status=1; fi
done
exit $status
