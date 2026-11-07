#!/bin/bash
# check-leaks.sh - Run a debug game and report unfreed allocations.
#
# The game installs a SIGINT handler and exits through its normal shutdown
# path, so a timed SIGINT runs the shutdown code and the tracking allocator
# prints any leaks to stderr. Needs a display and an audio device because the
# game opens a window and starts audio.
#
# Usage:
#   ./tools/check-leaks.sh            # runs the examples app (default GAME)
#   GAME=game_test ./tools/check-leaks.sh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
GAME="${GAME:-examples}"

if command -v timeout >/dev/null 2>&1; then
	TIMEOUT=timeout
elif command -v gtimeout >/dev/null 2>&1; then
	TIMEOUT=gtimeout
else
	echo "check-leaks: install timeout (coreutils) or gtimeout (brew install coreutils)" >&2
	exit 1
fi

if [[ -z "${DISPLAY:-}" && -z "${WAYLAND_DISPLAY:-}" ]]; then
	echo "check-leaks: set DISPLAY or WAYLAND_DISPLAY; the demo opens a window" >&2
	exit 1
fi

make build GAME="$GAME" ODIN_FLAGS="-debug -o:none"

LOG="$(mktemp "${TMPDIR:-/tmp}/robi2d-leaks.XXXXXX")"
trap 'rm -f "$LOG"' EXIT

# --preserve-status keeps the game's own exit status, so a clean SIGINT
# shutdown returns 0. Five seconds is enough to initialize and draw a frame.
status=0
"$TIMEOUT" --signal=INT --preserve-status 5 "./bin/$GAME" >/dev/null 2>"$LOG" || status=$?

if grep -q "allocations not freed" "$LOG"; then
	cat "$LOG" >&2
	echo "check-leaks: unfreed allocations found" >&2
	exit 1
fi

if [[ "$status" -ne 0 ]]; then
	cat "$LOG" >&2
	echo "check-leaks: demo exited with status $status" >&2
	exit 1
fi

echo "check-leaks: no unfreed allocations"
