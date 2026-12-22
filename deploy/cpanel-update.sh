#!/usr/bin/env bash
set -euo pipefail
repo="$HOME/bingo-repo"
git -C "$repo" pull --ff-only origin main
head="$(git -C "$repo" rev-parse HEAD)"
if [[ -f "$HOME/.bingo-deployed" ]] && [[ "$(cat "$HOME/.bingo-deployed")" == "$head" ]]; then
  exit 0
fi
exec /bin/bash "$repo/deploy/cpanel-release.sh"
