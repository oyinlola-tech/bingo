#!/usr/bin/env bash
set -euo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$HOME/bingo-releases"
lock="$HOME/.bingo-deploy-lock"
mkdir "$lock" 2>/dev/null || { echo "Deployment already running"; exit 1; }
trap 'rmdir "$lock"' EXIT

node_bin=""
for candidate in "$(command -v node || true)" /opt/cpanel/ea-nodejs*/bin/node /opt/alt/alt-nodejs*/root/usr/bin/node; do
  if [[ -x "$candidate" ]] && "$candidate" -e 'process.exit(parseInt(process.versions.node) >= 22 ? 0 : 1)'; then
    node_bin="$candidate"
    break
  fi
done
[[ -n "$node_bin" ]] || { echo "Node 22 or newer is required"; exit 1; }
export PATH="$(dirname "$node_bin"):$PATH"
command -v npm >/dev/null
[[ -f "$HOME/.bingo.env" ]] || { echo "Private .bingo.env is required"; exit 1; }

sha="$(git -C "$repo" rev-parse --short HEAD)"
release="$(mktemp -d "$HOME/bingo-releases/${sha}-XXXXXX")"
cp -a "$repo/backend/." "$release/"
(cd "$release" && npm ci --omit=dev)
mkdir -p "$release/tmp"
touch "$release/tmp/restart.txt"
if [[ -e "$HOME/bingo-app" ]]; then
  mv "$HOME/bingo-app" "$HOME/bingo-releases/previous-$(date +%s)"
fi
mv "$release" "$HOME/bingo-app"
git -C "$repo" rev-parse HEAD > "$HOME/.bingo-deployed"
echo "Deployed $sha"
