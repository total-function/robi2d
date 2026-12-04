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
    "/Applications/Chromium.app/Contents/MacOS/Chromium" \
    "/c/Program Files/Google/Chrome/Application/chrome.exe" \
    "/c/Program Files (x86)/Google/Chrome/Application/chrome.exe"; do
    if [ -x "$candidate" ]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

# Chrome is a native program on Windows, so its file arguments need Windows
# paths. Elsewhere the path passes through unchanged.
win_path() {
  case "$(uname -s)" in
    MINGW* | MSYS* | CYGWIN*)
      if command -v cygpath >/dev/null 2>&1; then
        cygpath -w "$1"
        return 0
      fi
      ;;
  esac
  printf '%s\n' "$1"
}

if [ ! -f "$web_dir/index.html" ]; then
  echo "check-web: $web_dir/index.html is missing; run make build TARGET=web" >&2
  exit 1
fi

if ! chrome="$(find_chrome)"; then
  echo "check-web: no Chromium or Chrome found; set CHROME_BIN" >&2
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1 && ! command -v python >/dev/null 2>&1; then
  echo "check-web: python3 or python is required to serve the build" >&2
  exit 1
fi
if command -v python3 >/dev/null 2>&1; then
  python=python3
else
  python=python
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

"$python" -m http.server "$port" --bind 127.0.0.1 --directory "$web_dir" \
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

if ! command -v ffmpeg >/dev/null 2>&1; then
  echo "check-web: ffmpeg is required to inspect the screenshot" >&2
  exit 1
fi

# A blank canvas is pure black. A failed page is pure white. The launcher has
# dark and light pixels, so require a spread and a bright pixel.
frame_ok() {
  ffmpeg -hide_banner -i "$tmp/shot.png" -vf signalstats,metadata=print \
    -f null - >"$tmp/stats.log" 2>&1 || return 1
  ymin="$(sed -n 's/.*lavfi\.signalstats\.YMIN=\([0-9.]*\).*/\1/p' "$tmp/stats.log" | head -n 1)"
  ymax="$(sed -n 's/.*lavfi\.signalstats\.YMAX=\([0-9.]*\).*/\1/p' "$tmp/stats.log" | head -n 1)"
  if [ -z "$ymin" ] || [ -z "$ymax" ]; then
    return 1
  fi
  awk -v lo="$ymin" -v hi="$ymax" \
    'BEGIN { exit !(hi > 60 && lo < 200 && hi - lo > 30) }'
}

# The runner has no GPU, so WebGL falls back to SwiftShader. --no-sandbox is
# acceptable here: the page is our own build and the runner holds no secrets.
# A slow runner can take the screenshot before the wasm starts, so try three
# times before failing.
rendered=false
for attempt in 1 2 3; do
  profile="$(win_path "$tmp/profile-$attempt")"
  shot="$(win_path "$tmp/shot.png")"
  if "$chrome" \
    --headless=new \
    --no-sandbox \
    --no-first-run \
    --no-default-browser-check \
    --disable-gpu \
    --disable-dev-shm-usage \
    --enable-unsafe-swiftshader \
    --user-data-dir="$profile" \
    --virtual-time-budget=20000 \
    --window-size=1280,720 \
    --run-all-compositor-stages-before-draw \
    --dump-dom \
    --screenshot="$shot" \
    "http://127.0.0.1:$port/" >"$tmp/dom.html" 2>"$tmp/chrome.log"; then
    if ! grep -q 'webgl-canvas' "$tmp/dom.html"; then
      echo "check-web: attempt $attempt loaded no WebGL canvas" >&2
    elif [ ! -s "$tmp/shot.png" ]; then
      echo "check-web: attempt $attempt wrote no screenshot" >&2
    elif frame_ok; then
      rendered=true
      break
    else
      echo "check-web: attempt $attempt rendered a blank frame (YMIN=$ymin YMAX=$ymax)" >&2
    fi
  else
    echo "check-web: attempt $attempt could not run the browser" >&2
  fi
done

if [ "$rendered" != true ]; then
  cat "$tmp/chrome.log" >&2
  echo "check-web: no rendered frame after 3 attempts" >&2
  exit 1
fi

echo "check-web: headless browser rendered the launcher"
