#!/bin/bash
# Download the Android SDK, NDK, and Java that karl2d's build_android needs.
#
# The downloader installs into vendor/karl2d/build_android/sdk and skips
# packages that are already there. It asks for Google's Android SDK license
# before it starts. Use --yes in CI.
#
# Usage:
#   tools/setup-android.sh          # Prompt for the license
#   tools/setup-android.sh --yes    # Accept the license and download
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

accept=false
for arg in "$@"; do
  case "$arg" in
    --yes)
      accept=true
      ;;
    -h | --help)
      sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "setup-android: unknown argument $arg" >&2
      exit 1
      ;;
  esac
done

odin="${ODIN:-}"
if [ -z "$odin" ]; then
  if command -v odin >/dev/null 2>&1; then
    odin="$(command -v odin)"
  elif [ -x "$root/.tools/odin/odin" ]; then
    odin="$root/.tools/odin/odin"
  elif [ -x "$root/.tools/odin/odin.exe" ]; then
    odin="$root/.tools/odin/odin.exe"
  fi
fi

if [ -z "$odin" ] || [ ! -x "$odin" ]; then
  echo "setup-android: no Odin compiler found; run make odin first" >&2
  exit 1
fi

if [ "$accept" = true ]; then
  printf 'y\n' | "$odin" run vendor/karl2d/build_android/setup
else
  "$odin" run vendor/karl2d/build_android/setup
fi

sdk="$root/vendor/karl2d/build_android/sdk"
echo
echo "Android SDK: $sdk"
echo "Build an APK with make android, or run make android-run on a connected device."
