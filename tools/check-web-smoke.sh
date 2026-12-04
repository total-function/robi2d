#!/bin/bash
# Render the examples launcher in a headless browser and check the game started.
#
# The web build must already be in bin/web. The script serves it on localhost,
# loads it in headless Chromium, and looks for the canvas and the launcher's
# startup log. It needs python3 and a Chromium or Chrome binary.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
web_dir="$root/bin/web"
port="${ROBI2D_WEB_PORT:-8731}"

find_chrome() {
  if [ -n "${CHROME_BIN:-}" ]; then
    printf '%s\n' "$CHROME_BIN"
    return 0
  fi
  for candidate in google-chrome google-chrome-stable chromium chromium-browser; do
    if command -v "$candidate" >/dev/null 2>&1; then
      command -v "$candidate"
      return 0
    fi
  done
  for candidate in \
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
    "/Applications/Chromium.app/Contents/MacOS/Chromium"; do
    if [ -x "$candidate" ]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

if [ ! -f "$web_dir/index.html" ]; then
  echo "check-web: $web_dir/index.html is missing; run make build TARGET=web" >&2
  exit 1
fi

if ! chrome="$(find_chrome)"; then
  echo "check-web: no Chromium or Chrome found; set CHROME_BIN" >&2
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "check-web: python3 is required to serve the build" >&2
  exit 1
fi

tmp="$(mktemp -d)"
server_pid=""
cleanup() {
  if [ -n "$server_pid" ]; then
    kill "$server_pid" 2>/dev/null || true
    wait "$server_pid" 2>/dev/null || true
  fi
  rm -rf "$tmp"
}
trap cleanup EXIT

python3 -m http.server "$port" --bind 127.0.0.1 --directory "$web_dir" \
  >"$tmp/server.log" 2>&1 &
server_pid=$!

ready=false
for _ in $(seq 1 50); do
  if curl -fsS "http://127.0.0.1:$port/" >/dev/null 2>&1; then
    ready=true
    break
  fi
  sleep 0.1
done
if [ "$ready" != true ]; then
  cat "$tmp/server.log" >&2
  echo "check-web: the local server did not start" >&2
  exit 1
fi

# The runner has no GPU, so WebGL falls back to SwiftShader. --no-sandbox is
# acceptable here: the page is our own build and the runner holds no secrets.
if ! "$chrome" \
  --headless=new \
  --no-sandbox \
  --disable-gpu \
  --disable-dev-shm-usage \
  --enable-unsafe-swiftshader \
  --enable-logging=stderr \
  --v=1 \
  --user-data-dir="$tmp/profile" \
  --virtual-time-budget=8000 \
  --dump-dom \
  "http://127.0.0.1:$port/" >"$tmp/dom.html" 2>"$tmp/chrome.log"; then
  cat "$tmp/chrome.log" >&2
  echo "check-web: the browser failed" >&2
  exit 1
fi

if ! grep -q 'webgl-canvas' "$tmp/dom.html"; then
  echo "check-web: the page has no WebGL canvas" >&2
  exit 1
fi

if ! grep -q 'Info: music:' "$tmp/chrome.log"; then
  grep -i 'error\|fatal' "$tmp/chrome.log" >&2 || true
  echo "check-web: the game did not reach the launcher" >&2
  exit 1
fi

echo "check-web: headless browser rendered the launcher"
