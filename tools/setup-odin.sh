#!/bin/bash
# setup-odin.sh - Provision a local Odin toolchain (and ols/odinfmt) for this repo
#
# Downloads the platform-specific Odin release archive from GitHub into
# .tools/odin, and ols (which ships odinfmt) into .tools/ols. Safe to run
# repeatedly: if a usable toolchain already exists (on PATH, or in .tools with
# a matching version marker) the download is skipped.
#
# Usage:
#   ./tools/setup-odin.sh                  # Install Odin + ols/odinfmt (if missing)
#   ./tools/setup-odin.sh --odin-only      # Skip ols/odinfmt
#   ./tools/setup-odin.sh --ols-only       # Skip Odin
#   ./tools/setup-odin.sh --force          # Re-download even if already present
#   ./tools/setup-odin.sh --version latest # Any Odin release tag, or "latest"
#   ./tools/setup-odin.sh --ols-version dev-2026-08
#   ./tools/setup-odin.sh --dir /tmp/tools # Install root (default: <repo>/.tools)
#
# Environment overrides:
#   ODIN_VERSION     Odin release tag or commit (default: the pin below)
#   ODIN_FROM_SOURCE auto|1|0. "auto" builds from source when upstream ships no
#                    release binary for this platform, or when the pin is a commit
#   OLS_VERSION      ols release tag (default: dev-2026-08)
#   TOOLS_DIR        Install root (default: <repo>/.tools)
#   CC               C compiler used to build Odin's bundled STB libraries on Linux
#   LLVM_CONFIG      llvm-config used by a source build (auto-detected)
#   ODIN_CXX         C++ compiler used by a source build (auto-detected)
#
# Requirements:
#   - curl, tar
#   - unzip (needed for ols/odinfmt and for the Windows Odin archive)
#   - Linux: a C compiler (cc) and ar, to build the bundled STB libraries
#   - macOS: Xcode command line tools (`xcode-select --install`) to link programs
#   - Windows: MSYS2 with curl and unzip. The Odin archive bundles lld-link.
#     Set LIB and INCLUDE from vcvars64.bat so the linker finds the SDK libs.
#   - Source build: LLVM 17 to 22 and a C++ compiler, because upstream ships no
#     macOS amd64 binary after dev-2026-09. With MacPorts:
#     port install llvm-22 clang-20
#
# Layout:
#   .tools/odin/odin        Odin compiler (core/vendor bundled)
#   .tools/odin/.version    Marker: "<tag> <os-arch>" of the installed Odin
#   .tools/ols/ols          Odin language server
#   .tools/ols/odinfmt      Odin formatter (used by `make fmt`)
#   .tools/ols/.version     Marker: "<tag> <target>" of the installed ols
#
# The Makefile calls this automatically via the `odin` and `ols` targets.
#
# Known issues / gotchas:
#   - Each git worktree has its own root, so .tools/ is downloaded per worktree
#   - Odin dev releases are monthly; bump ODIN_VERSION here
#   - On Apple Silicon under Rosetta the arm64 build is downloaded, not amd64
#   - karl2d beta-2026-12 needs Odin dev-2026-12 (the Image and JPEG code
#     needs the newer core library).

set -euo pipefail

DEFAULT_ODIN_VERSION="dev-2026-12"
DEFAULT_OLS_VERSION="dev-2026-08"
ODIN_REPO="odin-lang/Odin"
OLS_REPO="DanielGavin/ols"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

TOOLS_DIR="${TOOLS_DIR:-$PROJECT_DIR/.tools}"
ODIN_VERSION="${ODIN_VERSION:-$DEFAULT_ODIN_VERSION}"
ODIN_FROM_SOURCE="${ODIN_FROM_SOURCE:-auto}"
OLS_VERSION="${OLS_VERSION:-$DEFAULT_OLS_VERSION}"

DO_ODIN=true
DO_OLS=true
FORCE=false
TMP_DIR=""
OS_NAME=""
ARCH_NAME=""
OLS_TARGET=""

usage() {
  sed -n '2,/^set -euo pipefail$/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

cleanup() {
  if [ -n "$TMP_DIR" ] && [ -d "$TMP_DIR" ]; then
    rm -rf "$TMP_DIR"
  fi
}
trap cleanup EXIT

# --- Parse flags ---
while [ $# -gt 0 ]; do
  case "$1" in
  --version)
    [ $# -ge 2 ] || { echo "Error: --version needs a value." >&2; exit 1; }
    ODIN_VERSION="$2"
    shift 2
    ;;
  --ols-version)
    [ $# -ge 2 ] || { echo "Error: --ols-version needs a value." >&2; exit 1; }
    OLS_VERSION="$2"
    shift 2
    ;;
  --dir)
    [ $# -ge 2 ] || { echo "Error: --dir needs a value." >&2; exit 1; }
    TOOLS_DIR="$2"
    shift 2
    ;;
  --odin-only)
    DO_OLS=false
    shift
    ;;
  --ols-only)
    DO_ODIN=false
    shift
    ;;
  --force)
    FORCE=true
    shift
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  *)
    echo "Error: unknown option '$1'." >&2
    echo ""
    usage >&2
    exit 1
    ;;
  esac
done

if [ "$DO_ODIN" != true ] && [ "$DO_OLS" != true ]; then
  echo "Error: --odin-only and --ols-only cannot be combined." >&2
  exit 1
fi

ODIN_HOME="$TOOLS_DIR/odin"
OLS_HOME="$TOOLS_DIR/ols"

# --- Helpers ---
require_command() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "Error: '$1' is required but was not found on PATH." >&2
    if [ -n "${2:-}" ]; then
      echo "  $2" >&2
    fi
    exit 1
  fi
}

detect_platform() {
  local os arch
  os="$(uname -s)"
  arch="$(uname -m)"

  case "$os" in
  Linux) OS_NAME="linux" ;;
  Darwin) OS_NAME="macos" ;;
  MINGW* | MSYS* | CYGWIN*) OS_NAME="windows" ;;
  *)
    echo "Error: unsupported OS '$os'. This script supports Linux, macOS, and Windows." >&2
    exit 1
    ;;
  esac

  case "$arch" in
  x86_64 | amd64) ARCH_NAME="amd64" ;;
  arm64 | aarch64) ARCH_NAME="arm64" ;;
  *)
    echo "Error: unsupported architecture '$arch'." >&2
    exit 1
    ;;
  esac

  # On Apple Silicon under Rosetta, uname reports x86_64; prefer the native build.
  if [ "$OS_NAME" = "macos" ] && [ "$ARCH_NAME" = "amd64" ]; then
    if [ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" = "1" ]; then
      ARCH_NAME="arm64"
    fi
  fi

  local ols_arch ols_os
  case "$ARCH_NAME" in
  amd64) ols_arch="x86_64" ;;
  arm64) ols_arch="arm64" ;;
  esac
  case "$OS_NAME" in
  macos) ols_os="darwin" ;;
  linux) ols_os="unknown-linux-gnu" ;;
  windows) ols_os="pc-windows-msvc" ;;
  esac
  OLS_TARGET="$ols_arch-$ols_os"
}

resolve_latest_tag() { # <repo>
  local repo url
  repo="$1"
  url="$(curl -fsSL -o /dev/null -w '%{url_effective}' "https://github.com/$repo/releases/latest")" || {
    echo "Error: could not resolve the latest release for $repo." >&2
    exit 1
  }
  case "$url" in
  */releases/tag/*) printf '%s\n' "${url##*/releases/tag/}" ;;
  *)
    echo "Error: unexpected release URL '$url' for $repo." >&2
    exit 1
    ;;
  esac
}

build_stb() { # <odin-home>
  local home="$1"
  if [ -f "$home/vendor/stb/lib/stb_image.a" ]; then
    return 0
  fi
  echo "Building bundled STB libraries (requires a C compiler)..."
  (cd "$home/vendor/stb/src" && sh ./build_stb.sh)
}

odin_pin_is_commit() { # <tag>
  printf '%s\n' "$1" | grep -Eq '^[0-9a-f]{7,40}$'
}

find_llvm_config() {
  local candidate
  for candidate in llvm-config-mp-22 llvm-config-mp-21 llvm-config-mp-20 \
    llvm-config-mp-19 llvm-config-mp-18 llvm-config-mp-17 \
    /opt/local/libexec/llvm-22/bin/llvm-config \
    /opt/local/libexec/llvm-21/bin/llvm-config \
    /opt/local/libexec/llvm-20/bin/llvm-config \
    llvm-config-22 llvm-config-21 llvm-config-20 llvm-config-19 \
    llvm-config-18 llvm-config-17 llvm-config; do
    if command -v "$candidate" >/dev/null 2>&1; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 0
}

find_cxx() {
  local candidate
  for candidate in clang++-mp-22 clang++-mp-21 clang++-mp-20 clang++-mp-19 \
    clang++-mp-18 clang++-mp-17 clang++ g++; do
    if command -v "$candidate" >/dev/null 2>&1; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 0
}

odin_needs_source() { # <tag>
  local tag="$1"
  if [ "$OS_NAME" = "windows" ]; then
    return 1
  fi
  case "$ODIN_FROM_SOURCE" in
  1 | true | yes) return 0 ;;
  0 | false | no) return 1 ;;
  esac
  if odin_pin_is_commit "$tag"; then
    return 0
  fi
  # Upstream ships no macOS amd64 release binary after dev-2026-09.
  if [ "$OS_NAME" = "macos" ] && [ "$ARCH_NAME" = "amd64" ] &&
    [ "$tag" \> "dev-2026-09" ]; then
    return 0
  fi
  return 1
}

install_odin_prebuilt() { # <tag> <marker>
  local tag="$1" marker="$2" url archive extract
  if [ "$OS_NAME" = "windows" ]; then
    url="https://github.com/$ODIN_REPO/releases/download/$tag/odin-windows-$ARCH_NAME-$tag.zip"
    archive="$TMP_DIR/odin.zip"
  else
    url="https://github.com/$ODIN_REPO/releases/download/$tag/odin-$OS_NAME-$ARCH_NAME-$tag.tar.gz"
    archive="$TMP_DIR/odin.tar.gz"
  fi

  echo "Downloading Odin $tag ($OS_NAME-$ARCH_NAME)..."
  if ! curl -fL --retry 3 --retry-delay 2 -o "$archive" "$url"; then
    echo "Error: failed to download $url" >&2
    exit 1
  fi

  echo "Extracting to $ODIN_HOME"
  rm -rf "$ODIN_HOME"
  mkdir -p "$ODIN_HOME"
  if [ "$OS_NAME" = "windows" ]; then
    extract="$TMP_DIR/odin-win"
    rm -rf "$extract"
    mkdir -p "$extract"
    unzip -q "$archive" -d "$extract"
    cp -R "$extract/dist/." "$ODIN_HOME/"
  else
    tar -xzf "$archive" -C "$ODIN_HOME" --strip-components=1
  fi
  printf '%s\n' "$marker" >"$ODIN_HOME/.version"

  if [ "$OS_NAME" = "linux" ]; then
    build_stb "$ODIN_HOME"
  fi
}

install_odin_source() { # <tag> <marker>
  local tag="$1" marker="$2" url archive src_dir llvm_config cxx
  llvm_config="${LLVM_CONFIG:-$(find_llvm_config)}"
  cxx="${ODIN_CXX:-$(find_cxx)}"

  if [ -z "$llvm_config" ]; then
    echo "Error: no llvm-config found. Install LLVM 17 to 22, or set LLVM_CONFIG." >&2
    exit 1
  fi
  if [ -z "$cxx" ]; then
    echo "Error: no C++ compiler found. Install one, or set ODIN_CXX." >&2
    exit 1
  fi

  url="https://github.com/$ODIN_REPO/archive/$tag.tar.gz"
  archive="$TMP_DIR/odin-src.tar.gz"
  src_dir="$TMP_DIR/odin-src"

  echo "Downloading Odin $tag sources from $url..."
  if ! curl -fL --retry 3 --retry-delay 2 -o "$archive" "$url"; then
    echo "Error: failed to download $url" >&2
    exit 1
  fi

  mkdir -p "$src_dir"
  tar -xzf "$archive" -C "$src_dir" --strip-components=1

  echo "Building Odin $tag (LLVM: $llvm_config, C++: $cxx)..."
  if ! (
    cd "$src_dir"
    LLVM_CONFIG="$llvm_config" CXX="$cxx" ./build_odin.sh release-native
  ); then
    echo "Error: the Odin source build failed." >&2
    exit 1
  fi

  echo "Installing to $ODIN_HOME"
  rm -rf "$ODIN_HOME"
  mkdir -p "$ODIN_HOME"
  cp "$src_dir/odin" "$ODIN_HOME/odin"
  cp -R "$src_dir/core" "$src_dir/base" "$src_dir/shared" "$src_dir/vendor" "$ODIN_HOME/"
  printf '%s\n' "$marker" >"$ODIN_HOME/.version"

  if [ "$OS_NAME" = "linux" ]; then
    build_stb "$ODIN_HOME"
  fi
}

install_odin() {
  local tag marker installed bin_name
  bin_name="odin"
  if [ "$OS_NAME" = "windows" ]; then
    bin_name="odin.exe"
  fi
  tag="$ODIN_VERSION"
  if [ "$tag" = "latest" ]; then
    tag="$(resolve_latest_tag "$ODIN_REPO")"
  fi
  marker="$tag $OS_NAME-$ARCH_NAME"

  if [ "$FORCE" != true ]; then
    if command -v odin >/dev/null 2>&1; then
      installed="$(odin version 2>/dev/null | head -n 1 || true)"
      echo "Odin found on PATH: $(command -v odin)"
      echo "  $installed"
      if odin_pin_is_commit "$tag"; then
        echo "  Pinned commit $tag; the binary does not report commit hashes." >&2
      elif ! printf '%s\n' "$installed" | grep -q "$tag"; then
        echo "  Warning: expected '$tag'; builds may differ from the pinned version." >&2
      fi
      return 0
    fi
    if [ -x "$ODIN_HOME/$bin_name" ] && [ -f "$ODIN_HOME/.version" ] &&
      [ "$(cat "$ODIN_HOME/.version")" = "$marker" ]; then
      echo "Odin $tag ($OS_NAME-$ARCH_NAME) already installed: $ODIN_HOME"
      return 0
    fi
  fi

  if [ -z "$ODIN_HOME" ] || [ "$ODIN_HOME" = "/" ]; then
    echo "Error: refusing to replace '$ODIN_HOME'." >&2
    exit 1
  fi

  TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/setup-odin.XXXXXX")"

  if odin_needs_source "$tag"; then
    install_odin_source "$tag" "$marker"
  else
    install_odin_prebuilt "$tag" "$marker"
  fi

  if ! "$ODIN_HOME/$bin_name" version; then
    echo "Error: the installed Odin binary failed to run (wrong architecture?)." >&2
    exit 1
  fi
  echo "Odin $tag installed at $ODIN_HOME"
}

install_ols() {
  local tag marker url archive bin_name
  bin_name="odinfmt"
  if [ "$OS_NAME" = "windows" ]; then
    bin_name="odinfmt.exe"
  fi
  tag="$OLS_VERSION"
  if [ "$tag" = "latest" ]; then
    tag="$(resolve_latest_tag "$OLS_REPO")"
  fi
  marker="$tag $OLS_TARGET"

  if [ "$FORCE" != true ]; then
    if command -v odinfmt >/dev/null 2>&1; then
      echo "odinfmt found on PATH: $(command -v odinfmt)"
      return 0
    fi
    if [ -x "$OLS_HOME/$bin_name" ] && [ -f "$OLS_HOME/.version" ] &&
      [ "$(cat "$OLS_HOME/.version")" = "$marker" ]; then
      echo "ols $tag ($OLS_TARGET) already installed: $OLS_HOME"
      return 0
    fi
  fi

  url="https://github.com/$OLS_REPO/releases/download/$tag/ols-$OLS_TARGET.zip"

  if [ -z "$OLS_HOME" ] || [ "$OLS_HOME" = "/" ]; then
    echo "Error: refusing to replace '$OLS_HOME'." >&2
    exit 1
  fi

  TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/setup-ols.XXXXXX")"
  archive="$TMP_DIR/ols.zip"
  echo "Downloading ols $tag ($OLS_TARGET)..."
  if ! curl -fL --retry 3 --retry-delay 2 -o "$archive" "$url"; then
    echo "Error: failed to download $url" >&2
    exit 1
  fi

  echo "Extracting to $OLS_HOME"
  rm -rf "$OLS_HOME"
  mkdir -p "$OLS_HOME"
  unzip -q -o "$archive" -d "$OLS_HOME"
  if [ "$OS_NAME" = "windows" ]; then
    mv "$OLS_HOME/ols-$OLS_TARGET.exe" "$OLS_HOME/ols.exe"
    mv "$OLS_HOME/odinfmt-$OLS_TARGET.exe" "$OLS_HOME/odinfmt.exe"
  else
    mv "$OLS_HOME/ols-$OLS_TARGET" "$OLS_HOME/ols"
    mv "$OLS_HOME/odinfmt-$OLS_TARGET" "$OLS_HOME/odinfmt"
    chmod +x "$OLS_HOME/ols" "$OLS_HOME/odinfmt"
  fi
  printf '%s\n' "$marker" >"$OLS_HOME/.version"

  if ! printf 'package check\n' | "$OLS_HOME/$bin_name" -stdin >/dev/null 2>&1; then
    echo "Warning: installed odinfmt failed a smoke test." >&2
  fi
  echo "ols $tag installed at $OLS_HOME"
}

# --- Run ---
detect_platform
require_command curl
require_command tar

if [ "$DO_OLS" = true ]; then
  require_command unzip "Install unzip (e.g. 'dnf install unzip' or 'brew install unzip')."
fi

if [ "$OS_NAME" = "windows" ] && [ "$DO_ODIN" = true ]; then
  require_command unzip "Install unzip (pacman -S unzip)."
fi

if [ "$OS_NAME" = "linux" ] && [ "$DO_ODIN" = true ]; then
  require_command "${CC:-cc}" "A C compiler is needed to build Odin's bundled STB libraries."
  require_command ar
fi

if [ "$OS_NAME" = "macos" ]; then
  if ! xcode-select -p >/dev/null 2>&1; then
    echo "Warning: Xcode command line tools not found; builds will fail to link." >&2
    echo "  Install them with: xcode-select --install" >&2
  fi
fi

if [ "$DO_ODIN" = true ]; then
  install_odin
fi
if [ "$DO_OLS" = true ]; then
  install_ols
fi
