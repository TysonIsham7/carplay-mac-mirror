#!/bin/sh
# Downloads noVNC 1.5.0 (MPL-2.0) into tesla/web/vendor. The vendor tree is gitignored.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
DEST="$ROOT/tesla/web/vendor/novnc"
VERSION=1.5.0
URL="https://github.com/novnc/noVNC/archive/refs/tags/v${VERSION}.tar.gz"
TMP=$(mktemp -d)
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT
curl -fsSL "$URL" -o "$TMP/novnc.tar.gz"
tar -xzf "$TMP/novnc.tar.gz" -C "$TMP"
rm -rf "$DEST"
mkdir -p "$ROOT/tesla/web/vendor"
mv "$TMP/noVNC-${VERSION}" "$DEST"
echo "Fetched noVNC ${VERSION} into tesla/web/vendor/novnc"
