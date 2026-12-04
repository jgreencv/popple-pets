#!/usr/bin/env bash
# Rebuild generated content and export the Web build (no-threads) into build/web/.
# usage: tools/export_web.sh [godot-binary]
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${1:-${GODOT:-godot}}"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
mkdir -p build/web
touch build/.gdignore
"$GODOT" --headless --path . --export-release "Web" build/web/index.html
ls -la build/web
