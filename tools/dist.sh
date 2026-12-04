#!/bin/bash
# Build a source archive of one engine commit.
#
# Usage:
#   tools/dist.sh [commit]
#   COMMIT=WORKTREE tools/dist.sh
#   LABEL=beta-2026-12 tools/dist.sh
#
# A commit archive needs a clean tree, because `git archive` cannot see
# uncommitted files. WORKTREE builds from the working tree through a temporary
# git index, writes "<HEAD>-dirty" to COMMIT, and exists for local checks.
#
# Environment:
#   DIST_DIR      output directory (default: <repo>/dist)
#   COMMIT        commit to archive when no argument is given (default: HEAD)
#   LABEL         archive label (default: short hash, or "worktree")
#
# The archive holds COMMIT, so a game can check the source it pinned.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

dist_dir="${DIST_DIR:-$root/dist}"
requested="${1:-${COMMIT:-HEAD}}"

# The archive keeps engine/ and vendor/karl2d/ side by side, because the
# engine imports karl2d as ../vendor/karl2d. tools/assetlib must stay beside
# tools/assetc for the same reason.
paths=(
	engine
	engine_runtime
	engine_sdl3
	vendor/karl2d
	tools
	game/_template
	docs/reference/api_index.md
	docs/schemas
	LICENSE
	licenses
	README.md
)

for path in "${paths[@]}"; do
	if [ ! -e "$path" ]; then
		echo "dist: missing $path" >&2
		exit 1
	fi
done

mkdir -p "$dist_dir"
# The file must keep the name COMMIT, because `git archive --add-file` stores
# the basename inside the archive.
commit_dir="$(mktemp -d)"
commit_file="$commit_dir/COMMIT"
index_dir=""
cleanup() {
	rm -rf "$commit_dir"
	if [ -n "$index_dir" ]; then
		rm -rf "$index_dir"
	fi
}
trap cleanup EXIT

if [ "$requested" = "WORKTREE" ]; then
	# A temporary index lets git stage the working tree without touching the
	# real index, the refs, or the user's staged changes.
	label="${LABEL:-worktree}"
	commit="$(git rev-parse HEAD)-dirty"
	index_dir="$(mktemp -d)"
	GIT_INDEX_FILE="$index_dir/index" git read-tree HEAD
	GIT_INDEX_FILE="$index_dir/index" git add -A :/
	tree="$(GIT_INDEX_FILE="$index_dir/index" git write-tree)"
else
	if [ -n "$(git status --porcelain)" ]; then
		echo "dist: the working tree is dirty; commit first" >&2
		echo "dist: use COMMIT=WORKTREE for a local worktree archive" >&2
		exit 1
	fi
	tree="$(git rev-parse --verify "$requested^{commit}")"
	commit="$tree"
	label="${LABEL:-$(git rev-parse --short "$tree")}"
fi

case "$label" in
	*[!A-Za-z0-9._-]*)
		echo "dist: LABEL may contain only letters, numbers, dot, dash, and underscore" >&2
		exit 1
		;;
esac

printf '%s\n' "$commit" > "$commit_file"
archive="$dist_dir/robi2d-$label.tar.gz"

git archive --format=tar.gz --prefix="robi2d-$label/" \
	--add-file="$commit_file" "$tree" -- "${paths[@]}" > "$archive"

if command -v sha256sum >/dev/null 2>&1; then
	hash="$(sha256sum "$archive" | awk '{print $1}')"
else
	hash="$(shasum -a 256 "$archive" | awk '{print $1}')"
fi

# last holds the newest archive, its hash, and its commit. Tools read it so
# they do not have to guess the file name.
printf '%s\n%s\n%s\n' "$(basename "$archive")" "$hash" "$commit" > "$dist_dir/last"

echo "dist: wrote $archive"
echo "dist: commit $commit"
echo "dist: sha256 $hash"
