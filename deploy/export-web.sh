#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
engine="${GODOT:-godot}"
mkdir -p backend/public
log="$(mktemp)"
trap 'rm "$log"' EXIT
"$engine" --headless --editor --path . --import --quit >"$log" 2>&1
"$engine" --headless --path . --export-release Web >"$log" 2>&1
if grep -q 'ERROR:' "$log"; then
  cat "$log" >&2
  exit 1
fi
for file in index.html index.js index.wasm index.pck; do
  test -s "backend/public/$file"
done
python3 deploy/export-manifest.py
echo 'Godot Web export is ready in backend/public'
