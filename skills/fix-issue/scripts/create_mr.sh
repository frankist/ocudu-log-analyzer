#!/usr/bin/env bash
# create_mr.sh <forge> <host> <worktree_path> <source_branch> <target_branch> <title> <description>
# Opens a GitLab MR or a GitHub PR, assigned to the caller. Outputs: its web URL.
set -euo pipefail

FORGE="$1"
HOST="$2"
WORKTREE_PATH="$3"
SRC="$4"
TGT="$5"
TITLE="$6"
DESC="$7"

cd "$WORKTREE_PATH"
case "$FORGE" in
  gitlab)
    glab mr create \
      --source-branch "$SRC" \
      --target-branch "$TGT" \
      --title "$TITLE" \
      --description "$DESC" \
      --assignee "@me" \
      --remove-source-branch \
      --yes
    ;;
  github)
    GH_HOST="$HOST" gh pr create \
      --head "$SRC" \
      --base "$TGT" \
      --title "$TITLE" \
      --body "$DESC" \
      --assignee "@me"
    ;;
  *)
    echo "Error: unknown forge '$FORGE'" >&2
    exit 1
    ;;
esac
