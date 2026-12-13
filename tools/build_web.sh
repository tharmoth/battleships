#!/usr/bin/env bash
# Exports the web build to build/web/ and, with --serve, serves it on port 8060.
#   tools/build_web.sh [--debug] [--serve]
# Needs Godot 4.7 web export templates (the "nothreads" ones are enough).
set -euo pipefail
GODOT="${GODOT:-godot}"
cd "$(dirname "$0")/.."
mode="--export-release"
serve=0
for a in "$@"; do
	case "$a" in
		--debug) mode="--export-debug" ;;
		--serve) serve=1 ;;
	esac
done
mkdir -p build/web && touch build/.gdignore
"$GODOT" --headless --import >/dev/null 2>&1 || true
"$GODOT" --headless "$mode" "Web" build/web/index.html
ls -la build/web
if [ "$serve" = 1 ]; then
	echo "Serving on http://localhost:8060"
	cd build/web && python3 -m http.server 8060
fi
