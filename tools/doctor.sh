#!/bin/bash
# Report the tools this repository needs. It does not install or download.
set -u

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
status=0
optional_missing=0
assets_missing=0
ffmpeg_missing=0
font_missing=0
hash_tool_missing=0
hash_failed=0
shots_missing=0

have() {
  command -v "$1" >/dev/null 2>&1
}

# sha256_of prints the SHA-256 of one file. It returns 1 when no hash tool is
# installed and 2 when the installed tool fails.
sha256_of() {
  sha_file="$1"
  sha_output=""
  if have sha256sum; then
    sha_output="$(sha256sum "$sha_file" 2>/dev/null)" || return 2
  elif have shasum; then
    sha_output="$(shasum -a 256 "$sha_file" 2>/dev/null)" || return 2
  elif have openssl; then
    sha_output="$(openssl dgst -sha256 -r "$sha_file" 2>/dev/null)" || return 2
  else
    return 1
  fi
  if [ -z "$sha_output" ]; then
    return 2
  fi
  # Every tool prints "<hex> <separator><file>"; keep the first field.
  printf '%s\n' "${sha_output%% *}"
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
echo "Build"
check_required cc cc "install a C compiler"
check_required ar ar "install binutils"
odin="${ODIN:-}"
if [ -z "$odin" ]; then
  if have odin; then
    odin="$(command -v odin)"
  else
    odin="$root/.tools/odin/odin"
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
    odinfmt="$root/.tools/ols/odinfmt"
  fi
fi
if [ -x "$odinfmt" ]; then
  line odinfmt ok "$odinfmt"
else
  line odinfmt missing "run make ols"
  status=1
fi
if [ "$(uname -s)" = "Linux" ]; then
  if pkg-config --exists alsa 2>/dev/null; then
    line alsa ok "pkg-config alsa"
  else
    line alsa missing "install ALSA headers (alsa-lib-devel or libasound2-dev)"
    status=1
  fi
fi

echo
echo "Assets"
check_asset ffmpeg ffmpeg "install ffmpeg; optional for the gate, required for make assets and make preview"
if ! have ffmpeg; then
  ffmpeg_missing=1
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
soundfont_hint="install soundfont-fluid (Arch) or fluid-soundfont-gm (Debian), or set SOUNDFONT"
soundfont_sha256="74594e8f4250680adf590507a306655a299935343583256f3b722c48a1bc1cb0"
if ! have sha256sum && ! have shasum && ! have openssl; then
  line hash missing "install sha256sum (coreutils), shasum (perl), or openssl"
  hash_tool_missing=1
fi
if [ -f "$soundfont" ]; then
  if [ "$hash_tool_missing" -eq 0 ]; then
    if soundfont_actual="$(sha256_of "$soundfont")"; then
      if [ "$soundfont_actual" = "$soundfont_sha256" ]; then
        line soundfont ok "FluidR3_GM.sf2"
      else
        line soundfont missing "$soundfont_hint"
        assets_missing=1
        font_missing=1
      fi
    else
      line soundfont failed "hash tool failed to read FluidR3_GM.sf2"
      assets_missing=1
      hash_failed=1
    fi
  fi
else
  line soundfont missing "$soundfont_hint"
  assets_missing=1
  if [ "$hash_tool_missing" -eq 0 ]; then
    font_missing=1
  fi
fi

echo
echo "Vendor"
check_optional patch patch "install patch for tools/sync_vendor.sh"

echo
echo "Review"
if [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; then
  line display ok "${WAYLAND_DISPLAY:-$DISPLAY}"
else
  line display optional "no DISPLAY or WAYLAND_DISPLAY; screenshots need one"
  shots_missing=1
fi
check_optional wasm-ld wasm-ld "install LLVM lld for the web build"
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
if [ "$hash_tool_missing" -eq 1 ]; then
  if [ "$ffmpeg_missing" -eq 1 ]; then
    echo "Assets not ready: install ffmpeg for make assets, and install a hash tool (sha256sum, shasum, or openssl) to check the font."
  else
    echo "Assets not ready: install a hash tool (sha256sum, shasum, or openssl) to check the font."
  fi
elif [ "$hash_failed" -eq 1 ]; then
  echo "Assets not ready: the hash tool failed to read the font."
elif [ "$ffmpeg_missing" -eq 1 ] && [ "$font_missing" -eq 1 ]; then
  echo "Assets not ready: install ffmpeg for make assets, and install soundfont-fluid (Arch) or fluid-soundfont-gm (Debian) for the font."
elif [ "$ffmpeg_missing" -eq 1 ]; then
  echo "Assets not ready: install ffmpeg for make assets."
elif [ "$font_missing" -eq 1 ]; then
  echo "Assets not ready: install soundfont-fluid (Arch) or fluid-soundfont-gm (Debian) for the font."
else
  echo "Assets ready."
fi
if [ "$shots_missing" -eq 0 ]; then
  echo "Screenshots ready."
else
  echo "Screenshots need a display."
fi
exit "$status"
