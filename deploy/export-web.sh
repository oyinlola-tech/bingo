#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
engine="${GODOT:-godot}"
mkdir -p backend/public
log="$(mktemp)"
trap 'rm "$log"' EXIT
"$engine" --headless --editor --path . --import --quit >"$log" 2>&1
if grep -q 'ERROR:' "$log"; then cat "$log" >&2; exit 1; fi
# Scene scripts may be skipped by the exporter. Load critical scenes explicitly.
for scene in cloud_hub title_screen game_screen; do
  "$engine" --headless --path . "res://scenes/${scene}.tscn" --quit-after 2 >"$log" 2>&1
  if grep 'ERROR:' "$log" | grep -v 'resources still in use at exit' | grep -q .; then
    cat "$log" >&2
    exit 1
  fi
done
"$engine" --headless --path . --export-release Web >"$log" 2>&1
if grep -q 'ERROR:' "$log"; then
  cat "$log" >&2
  exit 1
fi
for file in index.html index.js index.wasm index.pck; do
  test -s "backend/public/$file"
done
python3 deploy/prepare-web.py
python3 deploy/export-manifest.py
echo 'Godot Web export is ready in backend/public'
