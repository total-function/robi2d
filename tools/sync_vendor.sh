#!/bin/bash
# Replace vendor/karl2d with the sources of a karl2d release tag.
# Downloads the GitHub archive, so vendor/ never holds a nested .git.
#
# Usage:
#   ./tools/sync_vendor.sh                    # beta-4
#   KARL2D_TAG=beta-3 ./tools/sync_vendor.sh  # any karl2d tag
set -euo pipefail

REPO="karl-zylinski/karl2d"
TAG="${KARL2D_TAG:-beta-4}"

cd "$(git rev-parse --show-toplevel)"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/karl2d.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "Downloading karl2d $TAG..."
curl -fL --retry 3 --retry-delay 2 -o "$TMP_DIR/karl2d.tar.gz" \
  "https://github.com/$REPO/archive/refs/tags/$TAG.tar.gz"

rm -rf vendor/karl2d
mkdir -p vendor/karl2d
tar -xzf "$TMP_DIR/karl2d.tar.gz" -C vendor/karl2d --strip-components=1

echo "vendor/karl2d is now karl2d $TAG"
