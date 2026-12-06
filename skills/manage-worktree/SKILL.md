---
name: manage-worktree
description: >
  Create or remove a git worktree for the current project and switch the session into it. Trigger phrases: "create worktree", "add worktree", "setup worktree", "new worktree
  for <branch>", "remove worktree", "delete worktree", "clean up worktree".
version: 1.0.0
user-invocable: true
---

# manage-worktree

Create or remove a git worktree. Builds go through `rbuild-auto` from inside the worktree, which
shares ccache across checkouts, so the skill configures no build.

## Trigger detection

- If the user says "remove", "delete", or "clean up" a worktree → jump to **[Remove](#remove)**.
- Otherwise → proceed with **[Create](#create)**.

## Create

### Phase 1 — Gather inputs

**Determine repo layout:**
```bash
git rev-parse --show-toplevel
```
Extract:
- `REPO_ROOT` — absolute path of the main repo
- `REPO_NAME` — `basename "$REPO_ROOT"`
- `REPO_PARENT` — `dirname "$REPO_ROOT"`
- `WORKTREES_DIR` — `"$REPO_PARENT/$REPO_NAME-worktrees"`

**Ask the user for the branch name** to check out in the new worktree. Suggest the current branch
if it is not `main`/`master`/`dev`.

### Phase 2 — Run the setup script

Run the script directly:

```bash
"${CLAUDE_SKILL_DIR}/scripts/create_worktree.sh" "$REPO_ROOT" "$BRANCH" [BASE]
```

A branch that exists neither locally nor on `origin` is created from `BASE`, default `HEAD`.

The script handles worktree creation (with local/remote/new-branch detection) and copies every
`CLAUDE.local.md` of the main repo into the same relative path of the worktree, and its
`.claude/settings.local.json` into the worktree's `.claude/`. It prints the final summary itself;
relay it to the user.

### Phase 3 — Switch the session into the worktree

Unless the user asked to stay in the current checkout, call the `EnterWorktree` tool with `path`
set to the `Location` line of the summary. Without this the session cwd stays in `REPO_ROOT`, so
relative paths, Bash commands and the status line keep pointing at the main checkout. If the tool
refuses, tell the user and suggest `cd <Location> && claude` instead.

---

## Remove

### Phase 1 — Identify the worktree

```bash
git worktree list
```

Match the user's branch or path against the list. If ambiguous or unspecified, show the list
(excluding the main worktree) and ask the user to pick one.

### Phase 2 — Run the remove script

If the session cwd is inside `$WORKTREE_PATH` (entered with `EnterWorktree`), first call
`ExitWorktree` with `action: "keep"` to return to the main checkout; the script removes the
directory itself, and refuses while the cwd is still inside it.

```bash
"${CLAUDE_SKILL_DIR}/scripts/remove_worktree.sh" "$WORKTREE_PATH"
```

If the script exits non-zero (unsaved work detected), show the output to the user and ask for
explicit confirmation. On confirmation, re-run with `--force`:

```bash
"${CLAUDE_SKILL_DIR}/scripts/remove_worktree.sh" "$WORKTREE_PATH" --force
```

---

## Error handling

| Situation | Action |
|---|---|
| `create_worktree.sh` exits non-zero | Show the git error and ask how to proceed |
| `remove_worktree.sh` exits non-zero | Unsaved work — show details, ask for confirmation, re-run with `--force` |
| Branch already checked out in another worktree | Tell the user which worktree has it; offer to reuse or pick a different branch |
