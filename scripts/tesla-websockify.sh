#!/bin/sh
# Proxies Screen Sharing to a loopback websocket for the car browser page.
# Usage: scripts/tesla-websockify.sh HOST [PORT]
# HOST must be a DNS name or other non-private address. Do not pass a LAN address.
set -eu
if [ $# -lt 1 ]; then
  echo "Usage: scripts/tesla-websockify.sh HOST [PORT]" >&2
  exit 2
fi
HOST=$1
PORT=${2:-5900}
case "$HOST" in
  *[!A-Za-z0-9.-]*|*/*|http:*|https:*)
    echo "Refusing '$HOST'. Pass a host name, not a URL." >&2
    exit 2
    ;;
  10.*|192.168.*|127.*|localhost|169.254.*|0.0.0.0)
    echo "Refusing '$HOST'. Private and loopback addresses are what car browsers usually block." >&2
    exit 2
    ;;
  172.1[6-9].*|172.2[0-9].*|172.3[0-1].*)
    echo "Refusing '$HOST'. Private addresses are what car browsers usually block." >&2
    exit 2
    ;;
  100.6[4-9].*|100.[7-9][0-9].*|100.1[0-1][0-9].*|100.12[0-7].*)
    echo "Warning: '$HOST' is in the carrier-grade range. A car browser may still block a numeric address. Prefer a DNS name." >&2
    ;;
esac
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
if ! command -v websockify >/dev/null 2>&1; then
  echo "websockify is not on PATH. Install it with: python3 -m pip install websockify" >&2
  exit 1
fi
echo "Listening on 127.0.0.1:6080 and proxying to ${HOST}:${PORT}."
echo "Publish that port over a tailnet HTTPS name. Do not give the car a private LAN URL."
exec websockify --web "$ROOT/tesla/web" 127.0.0.1:6080 "${HOST}:${PORT}"
