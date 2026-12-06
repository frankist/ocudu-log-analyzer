#!/usr/bin/env bash
# Usage: create_worktree.sh <repo_root> <branch> [base]
#   repo_root  — absolute path to the main git repo
#   branch     — branch to check out in the new worktree
#   base       — ref a new branch starts from (default: HEAD)
set -euo pipefail

REPO_ROOT="$1"
BRANCH="$2"
BASE="${3:-HEAD}"

REPO_NAME="$(basename "$REPO_ROOT")"
REPO_PARENT="$(dirname "$REPO_ROOT")"
WORKTREES_DIR="$REPO_PARENT/$REPO_NAME-worktrees"
# Flattened so a branch like fix/x gives one directory, not a nested one.
WORKTREE_PATH="$WORKTREES_DIR/$REPO_NAME-${BRANCH//\//-}"

# --- Create worktree ---
mkdir -p "$WORKTREES_DIR"

if [ -d "$WORKTREE_PATH" ]; then
    existing_branch="$(git -C "$WORKTREE_PATH" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
    if [ "$existing_branch" = "$BRANCH" ]; then
        echo "Worktree already exists at $WORKTREE_PATH, reusing it."
    else
        WORKTREE_PATH="${WORKTREE_PATH}-2"
        git -C "$REPO_ROOT" worktree add -b "$BRANCH" "$WORKTREE_PATH" "$BASE"
    fi
elif git -C "$REPO_ROOT" show-ref --verify --quiet "refs/heads/$BRANCH"; then
    git -C "$REPO_ROOT" worktree add "$WORKTREE_PATH" "$BRANCH"
elif git -C "$REPO_ROOT" show-ref --verify --quiet "refs/remotes/origin/$BRANCH"; then
    git -C "$REPO_ROOT" fetch origin "$BRANCH"
    git -C "$REPO_ROOT" worktree add "$WORKTREE_PATH" -b "$BRANCH" "origin/$BRANCH"
else
    git -C "$REPO_ROOT" worktree add -b "$BRANCH" "$WORKTREE_PATH" "$BASE"
fi

# --- Copy personal agent instructions ---
# Untracked, so git worktree add does not bring them. Symlinks stay symlinks. Existing copies are kept.
LOCAL_MD_COUNT=0
while IFS= read -r -d '' src; do
    dst="$WORKTREE_PATH/${src#"$REPO_ROOT"/}"
    if [ ! -e "$dst" ]; then
        mkdir -p "$(dirname "$dst")"
        cp -P "$src" "$dst"
        LOCAL_MD_COUNT=$((LOCAL_MD_COUNT + 1))
    fi
done < <(find "$REPO_ROOT" \( -name .git -o -name 'build*' \) -prune -o -name CLAUDE.local.md \( -type f -o -type l \) -print0)

# Project settings are read from the worktree root only, so without a copy every local permission is lost.
LOCAL_SETTINGS=none
if [ -e "$REPO_ROOT/.claude/settings.local.json" ] && [ ! -e "$WORKTREE_PATH/.claude/settings.local.json" ]; then
    mkdir -p "$WORKTREE_PATH/.claude"
    cp -P "$REPO_ROOT/.claude/settings.local.json" "$WORKTREE_PATH/.claude/settings.local.json"
    LOCAL_SETTINGS=copied
fi

# --- Summary ---
cat <<EOF

Worktree ready.

  Location  : $WORKTREE_PATH
  Branch    : $BRANCH

To build, from the worktree:
  rbuild-auto build -q --target <target>

CLAUDE.local.md: $LOCAL_MD_COUNT file(s) copied from $REPO_ROOT
settings.local : $LOCAL_SETTINGS
EOF
