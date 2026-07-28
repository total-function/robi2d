#!/bin/bash
# Create a git worktree under .worktrees/<name> and open a tmux
# session pointing at it.
#
# Usage:
#   ./tools/worktree-start.sh <name> <branch>
#
# Examples:
#   ./tools/worktree-start.sh engine engine-refactor
#   ./tools/worktree-start.sh game  game-pong
#
# Run this on the host. Then work in the tmux window named <name>.

set -euo pipefail

NAME="${1:?Usage: $0 <name> <branch>}"
BRANCH="${2:?Usage: $0 <name> <branch>}"
WORKTREE_DIR="$(git rev-parse --show-toplevel)/.worktrees/$NAME"
SESSION="dev"

# Create the worktree
if ! git show-ref --verify --quiet "refs/heads/$BRANCH"; then
  git branch "$BRANCH"
fi

if ! git worktree list | grep -qF "$WORKTREE_DIR"; then
  git worktree add --relative "$WORKTREE_DIR" "$BRANCH"
else
  echo "Worktree already exists at $WORKTREE_DIR"
fi

# Open a tmux window for it
if ! tmux has-session -t "$SESSION" 2>/dev/null; then
  tmux new-session -s "$SESSION" -d
fi

if tmux list-windows -t "$SESSION" -F "#{window_name}" | grep -qxF "$NAME"; then
  tmux select-window -t "$SESSION:$NAME"
else
  tmux new-window -t "$SESSION" -n "$NAME" \
    "cd '$WORKTREE_DIR' && exec opencode"
fi

if [ -z "${TMUX:-}" ]; then
  tmux attach -t "$SESSION"
fi
