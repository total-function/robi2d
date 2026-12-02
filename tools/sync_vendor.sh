#!/bin/bash
# Replace vendor/karl2d with the sources of a karl2d release tag.
# Downloads the GitHub archive, so vendor/ never holds a nested .git.
#
# Usage:
#   ./tools/sync_vendor.sh                          # beta-2026-12
#   KARL2D_TAG=beta-4 ./tools/sync_vendor.sh        # any karl2d tag
set -euo pipefail

REPO="karl-zylinski/karl2d"
TAG="${KARL2D_TAG:-beta-2026-12}"

cd "$(git rev-parse --show-toplevel)"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/karl2d.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "Downloading karl2d $TAG..."
curl -fL --retry 3 --retry-delay 2 -o "$TMP_DIR/karl2d.tar.gz" \
  "https://github.com/$REPO/archive/refs/tags/$TAG.tar.gz"

rm -rf vendor/karl2d
mkdir -p vendor/karl2d
tar -xzf "$TMP_DIR/karl2d.tar.gz" -C vendor/karl2d --strip-components=1

# Keep only the inputs the engine builds against. The examples carry
# third-party art and audio with separate terms. The tests, tools, and CI
# files are not used here. See docs/vendor/karl2d_changes.md.
rm -rf vendor/karl2d/examples vendor/karl2d/tests vendor/karl2d/tools vendor/karl2d/.github

# Apply the local patches. They are kept outside vendor/ so a sync keeps them.
# See docs/vendor/karl2d_changes.md.
shopt -s nullglob
patches=(tools/patches/*.patch)
shopt -u nullglob
for patch_file in "${patches[@]}"; do
  echo "Applying $patch_file..."
  patch -p1 --no-backup-if-mismatch --forward --batch < "$patch_file"
done

echo "vendor/karl2d is now karl2d $TAG with ${#patches[@]} local patch(es)"
