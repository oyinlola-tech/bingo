#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# cPanel may run deployment without the application's Node PATH.
for directory in /opt/cpanel/ea-nodejs22/bin /opt/alt/alt-nodejs22/root/usr/bin /opt/cpanel/ea-nodejs24/bin /opt/alt/alt-nodejs24/root/usr/bin; do
  if [ -x "$directory/node" ]; then export PATH="$directory:$PATH"; break; fi
done
node -e 'if (Number(process.versions.node.split(".")[0]) < 22) process.exit(1)'
command -v npm >/dev/null
app="$HOME/bingo-passenger"
test -f "$app/app.js"
test -f "$HOME/.bingo-passenger.env"
npm ci --prefix backend --no-audit --no-fund
node deploy/build-cpanel.mjs
release="$(git rev-parse HEAD)-git"
mkdir -p "$app/releases/$release" "$app/tmp"
cp -R deploy/.cpanel-build/. "$app/releases/$release/"
# Preserve the private entry's configuration and replace only the release path.
node deploy/cpanel-activate.cjs "$app" "$release"
echo "Bingo release activated: $release"
