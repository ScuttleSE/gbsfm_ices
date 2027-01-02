#!/bin/sh
# Build the Liquidsoap .deb (see Dockerfile here) and put it in ../dist/, together with
# extensions.json / extensions.txt (the playable file types, for the website).
#
# Usage: ./build.sh [liquidsoap-version]     e.g. ./build.sh 2.4.8
#
# ../dist/ is only replaced when the build and its smoke test succeed. The files it held
# before move to ../dist/previous/ (rollback: move them back, then docker compose up -d --build).
# Takes about 10 minutes on a cold cache. Runs at low priority.
set -eu
cd "$(dirname "$0")"
VERSION="${1:-2.4.7}"
NEW=../dist/.new
rm -rf "$NEW"
mkdir -p "$NEW"
START=$(date +%s)
docker build \
  --build-arg LIQUIDSOAP_VERSION="$VERSION" \
  --target out \
  --output type=local,dest="$NEW" \
  --progress plain \
  .
rm -f "$NEW/.tested"
ls "$NEW"/liquidsoap_*.deb >/dev/null

# Success: keep the current files as previous/, then move the new ones in.
if ls ../dist/liquidsoap_*.deb >/dev/null 2>&1; then
  rm -rf ../dist/previous
  mkdir ../dist/previous
  find ../dist -maxdepth 1 -type f -exec mv {} ../dist/previous/ \;
fi
mv "$NEW"/* ../dist/
rmdir "$NEW"

echo "Built in $(( ($(date +%s) - START) / 60 )) min $(( ($(date +%s) - START) % 60 )) s:"
ls -la ../dist/ ../dist/previous/ 2>/dev/null || true
