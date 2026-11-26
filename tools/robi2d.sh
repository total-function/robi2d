#!/bin/bash
# Fetch and pin the Robi2D engine in a game repository.
#
# Usage:
#   tools/robi2d.sh fetch            # vendor the engine named by robi2d.lock
#   tools/robi2d.sh update [commit]  # build a new archive, show the API diff,
#                                    # rewrite the lock, then fetch
#   tools/robi2d.sh verify           # check the vendored tree against the lock
#   tools/robi2d.sh version          # print the vendored engine version
#
# The lock holds:
#   repo    local engine checkout (used by update)
#   commit  full commit hash, or "<hash>-dirty" for a worktree archive
#   source  archive URL, file:// or https://
#   sha256  archive hash
#   odin    Odin compiler pin
#
# Run this from the game root. Set ROBI2D_DIR to vendor elsewhere.
set -euo pipefail

game_root="$(pwd)"
lock="${LOCK:-$game_root/robi2d.lock}"
vendor_dir="${ROBI2D_DIR:-$game_root/vendor/robi2d}"

workdir="$(mktemp -d)"
cleanup() {
	rm -rf "$workdir"
}
trap cleanup EXIT

die() {
	echo "robi2d: $*" >&2
	exit 1
}

lock_get() {
	if [ ! -f "$lock" ]; then
		return 0
	fi
	sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$lock" | head -n1
}

hash_file() {
	if command -v sha256sum >/dev/null 2>&1; then
		sha256sum "$1" | awk '{print $1}'
	else
		shasum -a 256 "$1" | awk '{print $1}'
	fi
}

short_commit() {
	commit="$1"
	case "$commit" in
	*-dirty)
		sha="${commit%-dirty}"
		printf '%s-dirty' "${sha:0:7}"
		;;
	*)
		printf '%s' "${commit:0:7}"
		;;
	esac
}

download() {
	source="$1"
	out="$2"
	case "$source" in
	file://*|http://*|https://*)
		curl -fsSL "$source" -o "$out"
		;;
	*)
		cp "$source" "$out"
		;;
	esac
}

require_lock() {
	[ -f "$lock" ] || die "no $lock; run this from the game root"
	commit="$(lock_get commit)"
	source="$(lock_get source)"
	sha="$(lock_get sha256)"
	[ -n "$commit" ] || die "lock has no commit"
	[ -n "$source" ] || die "lock has no source"
	[ -n "$sha" ] || die "lock has no sha256"
}

cmd_fetch() {
	require_lock

	# A committed pin is immutable, so an existing checkout is enough.
	# A worktree pin can change without a new commit; fetch it every time.
	if [ -f "$vendor_dir/COMMIT" ] && [ "$(cat "$vendor_dir/COMMIT")" = "$commit" ]; then
		case "$commit" in
		*-dirty) ;;
		*)
			echo "robi2d: already vendored $(short_commit "$commit")"
			return 0
			;;
		esac
	fi

	echo "robi2d: fetching $source"
	archive="$workdir/archive.tar.gz"
	download "$source" "$archive"

	got="$(hash_file "$archive")"
	[ "$got" = "$sha" ] || die "sha256 mismatch: lock has $sha, archive has $got"

	if tar -tzf "$archive" | grep -qE '(^/|(^|/)\.\.(/|$))'; then
		die "archive has an unsafe path"
	fi

	unpack="$workdir/unpack"
	mkdir -p "$unpack"
	tar -xzf "$archive" -C "$unpack"

	count="$(find "$unpack" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ')"
	[ "$count" = "1" ] || die "archive must hold one top-level directory"

	top="$(find "$unpack" -mindepth 1 -maxdepth 1 -type d)"
	case "$top" in
	*/robi2d-*) ;;
	*) die "unexpected top-level directory in the archive: $top" ;;
	esac

	[ -f "$top/COMMIT" ] || die "archive has no COMMIT file"
	archive_commit="$(cat "$top/COMMIT")"
	[ "$archive_commit" = "$commit" ] || die "archive commit $archive_commit does not match lock $commit"
	[ -f "$top/engine/engine.odin" ] || die "archive is missing engine/engine.odin"
	[ -d "$top/vendor/karl2d" ] || die "archive is missing vendor/karl2d"

	mkdir -p "$(dirname "$vendor_dir")"
	rm -rf "$vendor_dir"
	mv "$top" "$vendor_dir"

	version="$(cat "$vendor_dir/VERSION" 2>/dev/null || echo unknown)"
	echo "robi2d: vendored $version ($(short_commit "$archive_commit"))"
}

diff_api() {
	new_index="$1"
	old_index="$vendor_dir/docs/reference/api_index.md"

	if [ ! -f "$old_index" ]; then
		echo "robi2d: no previous API index; skipping the API diff"
		return 0
	fi
	if [ ! -f "$new_index" ]; then
		echo "robi2d: new archive has no API index"
		return 0
	fi

	changes="$(diff -u "$old_index" "$new_index" | grep -E '^[+-][^+-]' || true)"
	if [ -z "$changes" ]; then
		echo "robi2d: public API index unchanged"
		return 0
	fi

	total="$(printf '%s\n' "$changes" | wc -l | tr -d ' ')"
	echo "robi2d: public API index changed ($total lines):"
	printf '%s\n' "$changes" | head -n 200
	if [ "$total" -gt 200 ]; then
		echo "... $((total - 200)) more lines"
	fi
}

cmd_update() {
	require_lock
	target="${1:-HEAD}"
	repo="$(lock_get repo)"
	[ -n "$repo" ] || die "lock has no repo; update a local engine or edit the lock"
	[ -d "$repo" ] || die "engine checkout not found: $repo"

	echo "robi2d: building $target in $repo"
	make -C "$repo" dist COMMIT="$target"

	last="$repo/dist/last"
	[ -f "$last" ] || die "$repo/dist/last is missing"
	archive_name="$(sed -n 1p "$last")"
	archive_hash="$(sed -n 2p "$last")"
	archive_commit="$(sed -n 3p "$last")"

	unpack="$workdir/update"
	mkdir -p "$unpack"
	tar -xzf "$repo/dist/$archive_name" -C "$unpack"
	new_root="$(find "$unpack" -mindepth 1 -maxdepth 1 -type d)"
	diff_api "$new_root/docs/reference/api_index.md"

	repo_abs="$(cd "$repo" && pwd)"
	new_source="file://$repo_abs/dist/$archive_name"
	odin="$(lock_get odin)"

	cat > "$lock" <<EOF
# Robi2D engine pin. Generated by tools/robi2d.sh.
repo   = $repo_abs
commit = $archive_commit
source = $new_source
sha256 = $archive_hash
odin   = $odin
EOF

	echo "robi2d: lock now pins $archive_commit"
	cmd_fetch
}

cmd_verify() {
	[ -d "$vendor_dir" ] || die "no vendored engine; run make vendor"
	commit="$(lock_get commit)"
	[ -n "$commit" ] || die "lock has no commit"

	have="$(cat "$vendor_dir/COMMIT" 2>/dev/null || true)"
	[ "$have" = "$commit" ] || die "vendor commit '$have' does not match lock '$commit'"

	source="$(lock_get source)"
	case "$source" in
	file://*)
		path="${source#file://}"
		if [ -f "$path" ]; then
			want="$(lock_get sha256)"
			got="$(hash_file "$path")"
			[ "$got" = "$want" ] || die "sha256 mismatch: lock has $want, archive has $got"
		fi
		;;
	esac

	echo "robi2d: vendor matches the lock at $commit"
}

cmd_version() {
	[ -d "$vendor_dir" ] || die "no vendored engine; run make vendor"
	version="$(cat "$vendor_dir/VERSION" 2>/dev/null || echo unknown)"
	commit="$(cat "$vendor_dir/COMMIT" 2>/dev/null || echo unknown)"
	echo "$version ($(short_commit "$commit"))"
}

cmd="${1:-}"
case "$cmd" in
fetch)
	cmd_fetch
	;;
update)
	shift
	cmd_update "${1:-HEAD}"
	;;
verify)
	cmd_verify
	;;
version)
	cmd_version
	;;
*)
	echo "usage: tools/robi2d.sh fetch|update [commit]|verify|version" >&2
	exit 2
	;;
esac
