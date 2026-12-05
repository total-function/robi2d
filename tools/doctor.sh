#!/bin/bash
# Report the tools this repository needs. It does not install or download.
set -u

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
platform="$(uname -s)"
msys=false
case "$platform" in
  MINGW* | MSYS* | CYGWIN*) msys=true ;;
esac
status=0
optional_missing=0
assets_missing=0
ffmpeg_missing=0
encoder_missing=0
font_missing=0
shots_missing=0

have() {
  command -v "$1" >/dev/null 2>&1
}

line() {
  printf '  %-11s %-8s %s\n' "$1" "$2" "$3"
}

version_of() {
  case "$1" in
    ffmpeg) "$1" -version 2>/dev/null | head -n1 ;;
    unzip) "$1" -v 2>/dev/null | head -n1 ;;
    *) "$1" --version 2>/dev/null | head -n1 ;;
  esac
}

check_required() {
  name="$1"
  command_name="$2"
  hint="$3"
  if have "$command_name"; then
    line "$name" "ok" "$(version_of "$command_name")"
  else
    line "$name" "missing" "$hint"
    status=1
  fi
}

check_optional() {
  name="$1"
  command_name="$2"
  hint="$3"
  if have "$command_name"; then
    line "$name" "ok" "$(version_of "$command_name")"
  else
    line "$name" "optional" "$hint"
    optional_missing=1
  fi
}

check_asset() {
  name="$1"
  command_name="$2"
  hint="$3"
  if have "$command_name"; then
    line "$name" "ok" "$(version_of "$command_name")"
  else
    line "$name" "optional" "$hint"
    assets_missing=1
  fi
}

echo "robi2d doctor"
echo
echo "Core"
for tool in make bash git curl tar unzip; do
  check_required "$tool" "$tool" "install $tool"
done

echo
echo "Platform"
if [ "$msys" = true ]; then
  line msys2 ok "$platform"
  check_required pacman pacman "install the MSYS2 pacman package"
  if have gcc; then
    gcc_path="$(command -v gcc)"
    case "$gcc_path" in
      */ucrt64/*) line gcc ok "$gcc_path" ;;
      *) line gcc "warn" "run this from the MSYS2 UCRT64 shell; found $gcc_path" ;;
    esac
  else
    line gcc missing "install mingw-w64-ucrt-x86_64-gcc"
    status=1
  fi
  line backends ok "d3d11 render, waveout audio"
else
  line platform ok "$platform"
fi

echo
echo "Build"
if [ "$msys" = true ]; then
  check_required ar ar "install mingw-w64-ucrt-x86_64-binutils"
else
  check_required cc cc "install a C compiler"
  check_required ar ar "install binutils"
fi
odin="${ODIN:-}"
if [ -z "$odin" ]; then
  if have odin; then
    odin="$(command -v odin)"
  else
    for candidate in "$root/.tools/odin/odin" "$root/.tools/odin/odin.exe"; do
      if [ -x "$candidate" ]; then
        odin="$candidate"
        break
      fi
    done
    odin="${odin:-$root/.tools/odin/odin}"
  fi
fi
if [ -x "$odin" ]; then
  line odin ok "$("$odin" version 2>/dev/null || echo local)"
else
  line odin missing "run make odin"
  status=1
fi
odinfmt="${ODINFMT:-}"
if [ -z "$odinfmt" ]; then
  if have odinfmt; then
    odinfmt="$(command -v odinfmt)"
  else
    for candidate in "$root/.tools/ols/odinfmt" "$root/.tools/ols/odinfmt.exe"; do
      if [ -x "$candidate" ]; then
        odinfmt="$candidate"
        break
      fi
    done
    odinfmt="${odinfmt:-$root/.tools/ols/odinfmt}"
  fi
fi
if [ -x "$odinfmt" ]; then
  line odinfmt ok "$odinfmt"
else
  line odinfmt missing "run make ols"
  status=1
fi
if [ "$platform" = "Linux" ]; then
  if pkg-config --exists alsa 2>/dev/null; then
    line alsa ok "pkg-config alsa"
  else
    line alsa missing "install ALSA headers (alsa-lib-devel or libasound2-dev)"
    status=1
  fi
fi

echo
echo "Assets"
check_required ffmpeg ffmpeg "install ffmpeg with libvorbis (macOS: brew install ffmpeg-full)"
if ! have ffmpeg; then
  ffmpeg_missing=1
  encoder_missing=1
  status=1
else
  if ffmpeg -hide_banner -encoders 2>/dev/null | grep -q 'libvorbis'; then
    line vorbis ok "libvorbis encoder"
  else
    line vorbis "warn" "install ffmpeg-full on macOS, or an ffmpeg with libvorbis"
    encoder_missing=1
    status=1
  fi
fi
soundfont="${SOUNDFONT:-${ROBI2D_SOUNDFONT:-}}"
if [ -z "$soundfont" ] || [ ! -f "$soundfont" ]; then
  soundfont=""
  for candidate in \
    "/usr/share/soundfonts/FluidR3_GM.sf2" \
    "/usr/share/sounds/sf2/FluidR3_GM.sf2" \
    "${HOME:-/nonexistent}/.local/share/soundfonts/FluidR3_GM.sf2"; do
    if [ -f "$candidate" ]; then
      soundfont="$candidate"
      break
    fi
  done
fi
soundfont_hint="install a SoundFont or set SOUNDFONT to its path"
if [ -f "$soundfont" ]; then
  line soundfont ok "$(basename "$soundfont")"
else
  line soundfont missing "$soundfont_hint"
  assets_missing=1
  font_missing=1
fi

echo
echo "Vendor"
check_optional patch patch "install patch for tools/sync_vendor.sh"

echo
echo "Review"
if [ "$platform" = "Linux" ]; then
  if [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; then
    line display ok "${WAYLAND_DISPLAY:-$DISPLAY}"
  else
    line display optional "no DISPLAY or WAYLAND_DISPLAY; screenshots need one"
    shots_missing=1
  fi
elif [ "$platform" = "Darwin" ]; then
  line display ok "macOS window server"
else
  line display ok "native Windows window"
fi
if have wasm-ld; then
  line wasm-ld ok "$(command -v wasm-ld)"
elif [ -x "$root/.tools/odin/bin/wasm-ld.exe" ] || [ -x "$root/.tools/odin/bin/wasm-ld" ]; then
  line wasm-ld ok "bundled with Odin"
else
  line wasm-ld optional "install LLVM lld for the web build"
fi
if have pkg-config && pkg-config --exists sdl3 2>/dev/null; then
  line sdl3 ok "pkg-config sdl3"
else
  line sdl3 optional "install SDL3 for the desktop wrapper"
fi

echo
if [ "$status" -eq 0 ]; then
  echo "Result: gate ready."
else
  echo "Result: gate missing a required tool."
fi
if [ "$ffmpeg_missing" -eq 1 ] && [ "$font_missing" -eq 1 ]; then
  echo "Assets not ready: install ffmpeg for make assets, and install a SoundFont or set SOUNDFONT."
elif [ "$ffmpeg_missing" -eq 1 ]; then
  echo "Assets not ready: install ffmpeg for make assets."
elif [ "$encoder_missing" -eq 1 ] && [ "$font_missing" -eq 1 ]; then
  echo "Assets not ready: install ffmpeg with libvorbis (macOS: brew install ffmpeg-full), and install a SoundFont or set SOUNDFONT."
elif [ "$encoder_missing" -eq 1 ]; then
  echo "Assets not ready: install ffmpeg with libvorbis (macOS: brew install ffmpeg-full)."
elif [ "$font_missing" -eq 1 ]; then
  echo "Assets not ready: install a SoundFont or set SOUNDFONT."
else
  echo "Assets ready."
fi
if [ "$shots_missing" -eq 0 ]; then
  echo "Screenshots ready."
else
  echo "Screenshots need a display."
fi
exit "$status"
