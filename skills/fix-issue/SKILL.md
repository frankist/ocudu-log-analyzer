---
name: fix-issue
description: >
  Use when the user provides a GitLab or GitHub issue URL and asks to fix it, investigate it,
  work on it, or reproduce it. Trigger phrases: "fix this issue", "fix issue #N",
  "look at this issue", "work on this ticket", "work on this issue",
  followed by or combined with an issue URL or number.
version: 1.0.0
user-invocable: true
allowed-tools: Bash(${CLAUDE_SKILL_DIR}/scripts/get_context.sh:*), Bash(${CLAUDE_SKILL_DIR}/scripts/create_mr.sh:*), Bash(${CLAUDE_SKILL_DIR}/../manage-worktree/scripts/create_worktree.sh:*), Bash(${CLAUDE_SKILL_DIR}/../manage-worktree/scripts/remove_worktree.sh:*)
---

# fix-issue

Investigate a GitLab or GitHub issue and produce a report with the root cause and suggested fix for the user to review.

If the user accepts the report, proceed with the proposed fix, commit and MR. Below, **MR** means a GitLab merge
request or a GitHub pull request, whichever `FORGE` hosts the issue.

## Context

!`${CLAUDE_SKILL_DIR}/scripts/get_context.sh $ARGUMENTS`

## Phase 0 — Prerequisites

If the context script failed, stop — the error message already tells the user what to fix.

From the context output, assign:
- `FORGE` — from `forge:` (`gitlab` or `github`)
- `HOST` — from `host:`
- `PROJECT_PATH` — from `project path:`
- `ISSUE_IID` — from `issue iid:`

## Phase 1 — Read Issue

The context output above is the whole issue: fields, description, comments oldest first, and the CI jobs it
references. Work from it; re-fetch nothing. Human comments and the newest bot comment are inline; each older bot
comment is a one-line index entry with a line number in the comments file the context names. Read an entry's full
text (`Read` with that line as `offset`) only when its summary bears on the investigation. Open your first message with a compact summary, followed by the
Phase 2 assessment and entry point in that same message:
```
Issue #<IID>: <title>
Labels: <labels>  |  Milestone: <milestone>
<first 200 chars of description>...
Comments: <N> (<commenter usernames>)
```

## Phase 2 — Feasibility Assessment

Read both the issue description and **comments**. Both can contain important information about the setup, actual diagnosis, a narrowed-down root cause, or additional log evidence. Comments are newer: where one contradicts or narrows the description, the comment wins.

Assess the issue:

| Factor | Questions to answer |
|---|---|
| Scope clarity | Is the bug reproducible from the description alone, or is it vague? |
| Local reproducibility | Does it need external hardware (SDR, RU, EPC/5GC), a live network, or a specific lab environment? |
| Code signal | Is there a stack trace, error message, component name, or log snippet pointing to a specific code location? |
| Fix complexity | Is the fix likely a targeted code change vs. a major architectural rework? |

Show the feasibility assessment to the user before proceeding.

If the issue is clearly **not actionable** (e.g. pure environment issue, requires hardware you can't simulate, completely underspecified), write a brief assessment and stop skill.

If local reproduction is not possible but a code-level fix is still feasible (e.g. logic bug visible from reading the code), note this and proceed — marking reproduction as "skipped (requires external setup)".

State the investigation entry point in one sentence, then go straight to Phase 3:
> "Starting from [specific function / error string / component tag] because [one-line reason from the issue text]."

## Phase 3 — Code Investigation (read-only — no edits until Phase 6)

**Analyze logs.** Take the last entry of the context's `CI jobs referenced` list: a later comment often points
at a rerun. If `analyze-ran-log` is available, call it with the Skill tool on that job URL, or on the inline OCUDU
log output when no job is listed, before reading logs yourself. It covers Retina runs and unit-test (ctest/gtest)
jobs alike.

Tell the skill the reported symptom, affected component, and relevant error strings from the issue.

**Read code** in the current repo checkout, guided by log findings and the issue's stack traces, error strings, and component names. Identify the root cause (specific file:line), understand the fix scope, and list files that will change.

Locate before reading: Grep the exact error string or log tag to get file:line, then Read only that function's
line range with `offset`/`limit`, not the whole file. When a lead spans many files (every caller of X, every
implementation of an interface), hand the sweep to an `Explore` agent and keep only its file:line answer.

**Search discipline:** Start from the entry point. After each read, decide: is the root cause now clear enough to report? If yes, move to Phase 4. If no, follow the single most-specific lead from what you just read. When the leads run out, move to Phase 4 with your best hypothesis and the evidence that would confirm it.

## Phase 4 — Report Analysis

Report the analysis findings to the user:

```
## Analysis: Issue #<IID> — <title>

### Issue Summary
<2-4 sentences: what the issue reports, key clues from comments>

### Root Cause Hypothesis
<What is likely wrong at the code level — specific file:line, why it causes the reported symptom>

### Confidence
<high | medium | low> — <one sentence rationale>
```

If the root cause is unclear, set confidence to low and add a **Missing evidence** section naming what would settle it (e.g. a specific log, reproduction step, or configuration).

Continue to Phase 5 in the same message.

## Phase 5 — Propose Fix & Ask User

Present the fix plan:

```
## Proposed Fix: Issue #<IID> — <title>

### Fix
<What will be changed and why — rationale, alternatives considered>

### Files to Change
- `<path>` — <what changes>

### Branch
`fix/issue-<IID>-<slug>` based on `<base_branch>`

### Reproduction
<Will try to reproduce via: <test name/approach> — OR — will skip because <reason>>
```

Ask via `AskUserQuestion`: "Do you want to proceed with this fix?"

- **Proceed** → Phase 6
- **Revise the fix plan** or **Correct the analysis** → revise and re-ask
- **Abort** → stop

## Phase 6 — Create Worktree

**Determine base branch.** Default to the remote's default branch
(`git rev-parse --abbrev-ref origin/HEAD`, minus the `origin/` prefix). Override if:
- The issue description or milestone explicitly names a target branch.
- A label names one (e.g. `branch::xyz`).

**Create branch name:** `fix/issue-<IID>-<3-4-word-slug>` where the slug is a lowercase hyphenated summary of the issue title (e.g. `fix/issue-1234-null-ptr-in-scheduler`).

**Create the worktree** with the `manage-worktree` skill's script, which puts it in
`<repo>-worktrees/<repo>-<branch>`, reuses it if it exists, and starts a new branch from `origin/$BASE_BRANCH`:
```bash
git fetch origin "$BASE_BRANCH"
"${CLAUDE_SKILL_DIR}/../manage-worktree/scripts/create_worktree.sh" "$(git rev-parse --show-toplevel)" \
  "fix/issue-$ISSUE_IID-<slug>" "origin/$BASE_BRANCH"
```
Take `WORKTREE_PATH` from the `Location` line of its summary.

All subsequent file reads and edits must target paths under `$WORKTREE_PATH`, not the main repo checkout.

Build and test from inside the worktree, with the commands the project's `CLAUDE.md` or `AGENTS.md` prescribes.

## Phase 7 — Understand & Reproduce

**Attempt reproduction:**

- If a specific test or test target is mentioned → find it, then build and run only that test.
- If a runtime scenario is described → check if an existing test covers it, or write a minimal new unit test in the worktree.
- If external hardware is required → skip reproduction, note it, proceed to fix.

Document the result as one of:
- `Reproduced: yes — <evidence (test name, assertion, output snippet)>`
- `Reproduced: no — <what you tried and what happened instead>`
- `Reproduced: skipped — <reason (external hardware / insufficient description)>`

## Phase 8 — Implement Fix

Make the code changes in `$WORKTREE_PATH`. Follow all coding conventions from `CLAUDE.md` and the project's `.clang-format`.

**Build only the specific target(s) affected by the fix** — never build all targets. Find the test target that
covers a changed file from the test directory mirroring its path, then build that target alone. Fix any compiler
errors before proceeding.

**Run tests.** After a clean build, run only the relevant tests — never the full suite:
- The reproducing test (if created)
- The specific test target(s) built above

If tests fail after the fix, document it honestly in the report — do **not** paper over failures or silently skip them.

## Phase 9 — Write Report

Write the report file at `$WORKTREE_PATH/ISSUE_FIX_REPORT.md`. Do not stage or commit this file — it is a work artifact, not part of the fix.

```
# Fix Report: Issue #<IID> — <title>

**URL:** <issue URL>
**Labels:** <labels>
**Assessed:** <date>

---

## Issue Summary
<2-4 sentence summary of what the issue reports, key details from comments>

## Root Cause
<What was wrong at the code level — specific file:line where the defect lives>

## Reproduction
**Status:** reproduced | not reproduced | skipped (<reason>)
<Steps taken, test name, output snippet or failure message>

## Fix
<What was changed and why — rationale for the chosen approach, alternatives rejected>

## Changed Files
- `<path>` — <one line: what changed>

## Test Results
| Test | Result |
|---|---|
| <test name> | PASS / FAIL |

## Confidence
**Level:** high | medium | low
**Rationale:** <why>

---

## Suggested Next Steps

**Branch:** `fix/issue-<IID>-<slug>`
**Base:** `<base_branch>`

**Commit message:**
  <one-line summary>

  <paragraph: why this change, what it fixes>

  Assisted-by: Claude Code
  Fixes #<IID>

**MR title:** `<title>`

**MR description:**
  ## Root Cause
  <What was wrong and why — compiler/runtime mechanism, not just "the fix". Include any
  findings beyond what the original issue described: which commit introduced a regression,
  why a previous partial fix was insufficient, etc.>

  ## Summary
  <bullet points>

  ## Changes
  <files and what changed>

  Fixes #<IID>

**Issue comment** — if the analysis adds material information not in the original issue (regression commit, misidentified cause, new specific details), post a brief comment:
  gitlab: glab issue note create "$ISSUE_IID" --message "<comment>" --repo "$HOST/$PROJECT_PATH"
  github: GH_HOST="$HOST" gh issue comment "$ISSUE_IID" --body "<comment>" --repo "$PROJECT_PATH"
Reference the MR as `!<MR_IID>` on GitLab, `#<PR_NUMBER>` on GitHub.
```

Reply with the report path and only its Root Cause, Fix, Test Results and Confidence sections; the commit and MR
drafts stay in the file. Then **stop**. Wait for the user to explicitly approve before doing anything with git.

## Phase 10 — Commit, Push, Create MR (user-triggered only)

Only proceed when the user says "commit", "push", "create MR", "go ahead", or equivalent.

1. Stage changed files by name — never `git add -A`, and never stage `ISSUE_FIX_REPORT.md`:
   ```bash
   git -C "$WORKTREE_PATH" add <file1> <file2> ...
   ```
2. Commit (the `EOF` delimiter must be at column 0):
   ```bash
   git -C "$WORKTREE_PATH" commit -m "$(cat <<'EOF'
<one-line summary>

<paragraph body>

Assisted-by: Claude Code
Fixes #<IID>
EOF
)"
   ```
3. Push:
   ```bash
   git -C "$WORKTREE_PATH" push -u origin fix/issue-<IID>-<slug>
   ```
4. Create MR — store title and description in variables to handle special characters and newlines:
   ```bash
   MR_TITLE="<MR title>"
   MR_DESC="$(cat <<'EOF'
<MR description>
EOF
)"
   "${CLAUDE_SKILL_DIR}/scripts/create_mr.sh" \
     "$FORGE" "$HOST" "$WORKTREE_PATH" \
     "fix/issue-<IID>-<slug>" "$BASE_BRANCH" \
     "$MR_TITLE" "$MR_DESC"
   ```
   Print the returned URL.
5. Ask the user whether to remove the worktree, then if confirmed:
   ```bash
   "${CLAUDE_SKILL_DIR}/../manage-worktree/scripts/remove_worktree.sh" "$WORKTREE_PATH"
   ```

## Error handling

- `glab` or `gh` command fails → print the raw output and stop with a clear error.
- Build fails repeatedly → document errors, stop, include them in the report.
- Push rejected (non-fast-forward) → do not force-push; inform the user and stop.
- MR creation fails → print the raw `create_mr.sh` output and stop; the worktree is preserved for retry.
