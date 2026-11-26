#!/bin/bash
# Create a game repository outside the engine repository.
#
# Usage:
#   tools/new_game.sh <name> <out_dir>
#   make new GAME=<name> OUT=<out_dir>
#
# The game source comes from the engine archive, so the template and the pin
# always describe the same commit. The script writes robi2d.lock, fetches the
# engine into <out_dir>/vendor/robi2d, and builds the asset tools.
set -euo pipefail

usage() {
	echo "usage: tools/new_game.sh <name> <out_dir>" >&2
	exit 2
}

die() {
	echo "new_game: $*" >&2
	exit 1
}

name="${1:-}"
out="${2:-}"
if [ -z "$name" ] || [ -z "$out" ]; then
	usage
fi

case "$name" in
[0-9]*|"")
	die "the name must start with a letter or underscore"
	;;
*)
	case "$name" in
	*[!A-Za-z0-9_]*)
		die "use letters, digits, and underscores only"
		;;
	esac
	;;
esac

if [ "${#name}" -gt 48 ]; then
	die "the name is longer than 48 characters"
fi

# Resolve the output before changing directory, so a relative OUT stays
# relative to the caller.
case "$out" in
/*) ;;
*) out="$(pwd)/$out" ;;
esac

if [ -e "$out" ]; then
	die "$out already exists; pick another directory"
fi

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo"

commit="${COMMIT:-HEAD}"
make dist COMMIT="$commit"

last="$repo/dist/last"
[ -f "$last" ] || die "$last is missing"
archive_name="$(sed -n 1p "$last")"
archive_hash="$(sed -n 2p "$last")"
archive_commit="$(sed -n 3p "$last")"

workdir="$(mktemp -d)"
cleanup() {
	rm -rf "$workdir"
}
trap cleanup EXIT

tar -xzf "$repo/dist/$archive_name" -C "$workdir"
root="$(find "$workdir" -mindepth 1 -maxdepth 1 -type d)"
[ -d "$root/game/_template" ] || die "the archive has no game/_template"

mkdir -p "$out"
cp -a "$root/game/_template/." "$out/"
# The fetch script lives in the engine tree, so both stay in sync.
mkdir -p "$out/tools"
cp "$repo/tools/robi2d.sh" "$out/tools/robi2d.sh"
chmod +x "$out/tools/robi2d.sh"

odin_pin="$(sed -n 's/^DEFAULT_ODIN_VERSION="\(.*\)"$/\1/p' "$repo/tools/setup-odin.sh" | head -n1)"

lock_tmp="$out/robi2d.lock.template"
[ -f "$lock_tmp" ] || die "the template has no robi2d.lock.template"
sed \
	-e "s|@REPO@|$repo|g" \
	-e "s|@COMMIT@|$archive_commit|g" \
	-e "s|@SOURCE@|file://$repo/dist/$archive_name|g" \
	-e "s|@SHA256@|$archive_hash|g" \
	-e "s|@ODIN@|$odin_pin|g" \
	"$lock_tmp" > "$out/robi2d.lock"
rm -f "$lock_tmp"

make -C "$out" vendor
make -C "$out" tools

echo
echo "Created $out from $archive_commit."
echo "Build it with: cd $out && make build"
echo "Run it with:   cd $out && make run"
echo "Test it with:  cd $out && make test"
echo "Update it with: cd $out && make update COMMIT=<hash>"
