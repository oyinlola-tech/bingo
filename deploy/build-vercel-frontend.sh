#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
output="${1:?Pass an empty output directory}"
mkdir -p "$output"
if [[ -n "$(ls -A "$output")" ]]; then
  echo "Output directory must be empty" >&2
  exit 1
fi
engine="${GODOT:-godot}"
"$engine" --headless --path . --export-release Web "$output/index.html"
cp backend/public/challenge.js backend/public/mobile-input.js "$output/"
cp frontend/vercel.json "$output/vercel.json"
for file in index.html index.js index.wasm index.pck challenge.js mobile-input.js; do
  test -s "$output/$file"
done
