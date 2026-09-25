#!/bin/bash
# setup-odin.sh - Provision a local Odin toolchain (and ols/odinfmt) for this repo
#
# Downloads the platform-specific Odin release tarball from GitHub into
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
#   ODIN_VERSION   Odin release tag (default: dev-2026-09)
#   OLS_VERSION    ols release tag (default: dev-2026-08)
#   TOOLS_DIR      Install root (default: <repo>/.tools)
#   CC             C compiler used to build Odin's bundled STB libraries on Linux
#
# Requirements:
#   - curl, tar
#   - unzip (only needed for ols/odinfmt)
#   - Linux: a C compiler (cc) and ar, to build the bundled STB libraries
#   - macOS: Xcode command line tools (`xcode-select --install`) to link programs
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
#   - Odin dev releases are monthly; bump ODIN_VERSION here and in Containerfile.dev
#   - On Apple Silicon under Rosetta the arm64 build is downloaded, not amd64

set -euo pipefail

DEFAULT_ODIN_VERSION="dev-2026-09"
DEFAULT_OLS_VERSION="dev-2026-08"
ODIN_REPO="odin-lang/Odin"
OLS_REPO="DanielGavin/ols"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

TOOLS_DIR="${TOOLS_DIR:-$PROJECT_DIR/.tools}"
ODIN_VERSION="${ODIN_VERSION:-$DEFAULT_ODIN_VERSION}"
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
  *)
    echo "Error: unsupported OS '$os'. This script supports Linux and macOS." >&2
    echo "On Windows, use tools/enter-machine.sh or download Odin manually." >&2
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

install_odin() {
  local tag marker url archive installed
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
      if ! printf '%s\n' "$installed" | grep -q "$tag"; then
        echo "  Warning: expected '$tag'; builds may differ from the pinned version." >&2
      fi
      return 0
    fi
    if [ -x "$ODIN_HOME/odin" ] && [ -f "$ODIN_HOME/.version" ] &&
      [ "$(cat "$ODIN_HOME/.version")" = "$marker" ]; then
      echo "Odin $tag ($OS_NAME-$ARCH_NAME) already installed: $ODIN_HOME"
      return 0
    fi
  fi

  url="https://github.com/$ODIN_REPO/releases/download/$tag/odin-$OS_NAME-$ARCH_NAME-$tag.tar.gz"

  if [ -z "$ODIN_HOME" ] || [ "$ODIN_HOME" = "/" ]; then
    echo "Error: refusing to replace '$ODIN_HOME'." >&2
    exit 1
  fi

  TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/setup-odin.XXXXXX")"
  archive="$TMP_DIR/odin.tar.gz"
  echo "Downloading Odin $tag ($OS_NAME-$ARCH_NAME)..."
  if ! curl -fL --retry 3 --retry-delay 2 -o "$archive" "$url"; then
    echo "Error: failed to download $url" >&2
    exit 1
  fi

  echo "Extracting to $ODIN_HOME"
  rm -rf "$ODIN_HOME"
  mkdir -p "$ODIN_HOME"
  tar -xzf "$archive" -C "$ODIN_HOME" --strip-components=1
  printf '%s\n' "$marker" >"$ODIN_HOME/.version"

  if [ "$OS_NAME" = "linux" ]; then
    build_stb "$ODIN_HOME"
  fi

  if ! "$ODIN_HOME/odin" version; then
    echo "Error: the installed Odin binary failed to run (wrong architecture?)." >&2
    exit 1
  fi
  echo "Odin $tag installed at $ODIN_HOME"
}

install_ols() {
  local tag marker url archive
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
    if [ -x "$OLS_HOME/odinfmt" ] && [ -f "$OLS_HOME/.version" ] &&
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
  mv "$OLS_HOME/ols-$OLS_TARGET" "$OLS_HOME/ols"
  mv "$OLS_HOME/odinfmt-$OLS_TARGET" "$OLS_HOME/odinfmt"
  chmod +x "$OLS_HOME/ols" "$OLS_HOME/odinfmt"
  printf '%s\n' "$marker" >"$OLS_HOME/.version"

  if ! printf 'package check\n' | "$OLS_HOME/odinfmt" -stdin >/dev/null 2>&1; then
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
