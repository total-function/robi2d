#!/bin/bash
# Merge a worktree branch back into main and clean up.
#
# Usage:
#   ./tools/worktree-merge.sh <name>
#
# Examples:
#   ./tools/worktree-merge.sh engine       # merge into main, then cleanup
#   ./tools/worktree-merge.sh game
#
# Must be run from the main checkout, not from a worktree.

set -euo pipefail

NAME="${1:?Usage: $0 <name>}"
PROJECT_NAME=$(basename "$(git rev-parse --show-toplevel)")
WORKTREE_DIR="$HOME/$PROJECT_NAME-$NAME"

# Guard: must run from main checkout
if [ "$(git rev-parse --git-common-dir)" != ".git" ]; then
  echo "Run this from the main checkout, not from a worktree"
  exit 1
fi

# Guard: worktree must have no uncommitted changes
if ! git -C "$WORKTREE_DIR" diff --quiet; then
  echo "Worktree has uncommitted changes — commit or stash first"
  exit 1
fi

# Get worktree's branch name
BRANCH=$(git -C "$WORKTREE_DIR" rev-parse --abbrev-ref HEAD)

# Merge into main
git checkout main
git pull origin main
git merge "$BRANCH"

# Cleanup
echo "Merged $BRANCH -> main"
read -p "Delete worktree, branch, and tmux window? (y/N) " -n 1
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
  if tmux has-session -t dev 2>/dev/null; then
    tmux kill-window -t "dev:$NAME" 2>/dev/null || true
  fi
  git worktree remove "$WORKTREE_DIR" 2>/dev/null || {
    echo "Worktree has dirty files — use 'git worktree remove --force $WORKTREE_DIR'"
  }
  git branch -d "$BRANCH" 2>/dev/null || {
    echo "Branch not fully merged — use 'git branch -D $BRANCH' to force delete"
  }
  echo "Cleaned up"
fi
