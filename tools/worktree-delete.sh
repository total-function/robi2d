#!/bin/bash
# Delete a worktree and its branch without merging (dead-end cleanup).
#
# Usage:
#   ./tools/worktree-delete.sh <name>
#
# Examples:
#   ./tools/worktree-delete.sh engine
#   ./tools/worktree-delete.sh game
#
# Must be run from the main checkout, not from a worktree.

set -euo pipefail

NAME="${1:?Usage: $0 <name>}"
WORKTREE_DIR="$(git rev-parse --show-toplevel)/.worktrees/$NAME"

if [ "$(git rev-parse --git-common-dir)" != ".git" ]; then
  echo "Run this from the main checkout, not from a worktree"
  exit 1
fi

BRANCH=$(git -C "$WORKTREE_DIR" rev-parse --abbrev-ref HEAD 2>/dev/null || echo "")

echo "Worktree: $WORKTREE_DIR"
if [ -n "$BRANCH" ]; then
  echo "Branch:   $BRANCH"
fi

read -p "Delete worktree, branch, and tmux window? (y/N) " -n 1
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
  echo "Aborted"
  exit 0
fi

if tmux has-session -t dev 2>/dev/null; then
  tmux kill-window -t "dev:$NAME" 2>/dev/null || true
fi

git worktree remove --force "$WORKTREE_DIR" 2>/dev/null || {
  echo "Could not remove worktree — remove manually: rm -rf $WORKTREE_DIR"
}

if [ -n "$BRANCH" ]; then
  git branch -D "$BRANCH" 2>/dev/null || {
    echo "Could not delete branch '$BRANCH'"
  }
fi

echo "Cleaned up"
