#!/bin/bash
# Start a parallel OpenCode session in a git worktree + tmux window.
#
# Usage:
#   ./tools/worktree-start.sh <name> <branch>
#
# Examples:
#   ./tools/worktree-start.sh engine engine-refactor
#   ./tools/worktree-start.sh game  game-pong
#   ./tools/worktree-start.sh proto-1 main
#
# Creates:  ~/<project>-<name>  (git worktree at branch)
# Opens:    tmux session "dev", window "<name>", running opencode

set -euo pipefail

NAME="${1:?Usage: $0 <name> <branch>}"
BRANCH="${2:?Usage: $0 <name> <branch>}"
PROJECT_NAME=$(basename "$(git rev-parse --show-toplevel)")
WORKTREE_DIR="$HOME/$PROJECT_NAME-$NAME"
SESSION="dev"

# 1. Create git worktree if it doesn't exist
if ! git worktree list | grep -qF "$WORKTREE_DIR"; then
  git worktree add "$WORKTREE_DIR" "$BRANCH"
else
  echo "Worktree already exists at $WORKTREE_DIR"
fi

# 2. Create tmux session if it doesn't exist
if ! tmux has-session -t "$SESSION" 2>/dev/null; then
  tmux new-session -s "$SESSION" -d
fi

# 3. Add window or switch to existing one
if tmux list-windows -t "$SESSION" -F "#{window_name}" | grep -qxF "$NAME"; then
  tmux select-window -t "$SESSION:$NAME"
else
  tmux new-window -t "$SESSION" -n "$NAME" \
    "cd '$WORKTREE_DIR' && exec opencode"
fi

# 4. Attach if outside tmux
if [ -z "${TMUX:-}" ]; then
  tmux attach -t "$SESSION"
fi
