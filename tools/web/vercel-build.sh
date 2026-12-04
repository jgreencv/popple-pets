#!/usr/bin/env bash
# Builds the Godot web export on Vercel's build machine.
# Every push to `test` becomes a preview; every push to `main` becomes production.
# Pure static output (build/web), so the same files can be hosted anywhere.
set -euo pipefail
GODOT_VERSION="${GODOT_VERSION:-4.7.2}"
CACHE="${VERCEL_CACHE_DIR:-$PWD/.cache}/godot-${GODOT_VERSION}"
TPL_DIR="$HOME/.local/share/godot/export_templates/${GODOT_VERSION}.stable"
BASE="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable"
mkdir -p "$CACHE" "$TPL_DIR"

unz() { python3 - "$@" <<'PY'
import sys, zipfile
z = zipfile.ZipFile(sys.argv[1]); out = sys.argv[2]; pats = sys.argv[3:]
for n in z.namelist():
    if not pats or any(n.startswith(p) for p in pats):
        z.extract(n, out)
PY
}

if [ ! -x "$CACHE/godot" ]; then
  echo "Downloading Godot ${GODOT_VERSION}"
  curl -fsSL -o /tmp/godot.zip "$BASE/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip"
  unz /tmp/godot.zip /tmp/godot
  mv "/tmp/godot/Godot_v${GODOT_VERSION}-stable_linux.x86_64" "$CACHE/godot"
  chmod +x "$CACHE/godot"; rm -rf /tmp/godot /tmp/godot.zip
fi
if [ ! -f "$CACHE/templates/web_nothreads_release.zip" ]; then
  echo "Downloading web export templates"
  curl -fsSL -o /tmp/tpl.tpz "$BASE/Godot_v${GODOT_VERSION}-stable_export_templates.tpz"
  unz /tmp/tpl.tpz "$CACHE" templates/web templates/version.txt
  rm -f /tmp/tpl.tpz
fi
cp "$CACHE"/templates/* "$TPL_DIR/"

G="$CACHE/godot"
"$G" --headless --path . --import || true
"$G" --headless --path . --script res://tests/core/test_core.gd
mkdir -p build/web && touch build/.gdignore
"$G" --headless --path . --export-release "Web" build/web/index.html
test -f build/web/index.wasm
echo "{\"commit\":\"${VERCEL_GIT_COMMIT_SHA:-local}\",\"branch\":\"${VERCEL_GIT_COMMIT_REF:-local}\",\"godot\":\"${GODOT_VERSION}\"}" > build/web/version.json
ls -la build/web
