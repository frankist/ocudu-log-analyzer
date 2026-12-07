# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repository is

A Claude Code plugin (`ocudu-tools`) containing skills for working with [OCUDU](https://github.com/srsran/ocudu) — an open-source 5G CU/DU implementation. Skills cover instrumentation, observability, and diagnostics.

## Repository structure

```
.claude-plugin/
  plugin.json          # Plugin manifest (name, description, author)
  marketplace.json     # Marketplace listing pointing to frankist/ocudu-tools on GitHub
skills/
  fix-issue/
    SKILL.md           # Skill for autonomously investigating and fixing a GitLab or GitHub issue
    scripts/
      get_context.sh   # Fetch issue metadata + comments
      create_mr.sh     # Open an MR or PR for the fix
  synthesize-skill-update/
    SKILL.md           # Skill for synthesizing user-branch changes into main
  manage-worktree/
    SKILL.md           # Skill for creating/removing worktrees and switching the session into them
```

## Skills

### fix-issue

Triggered when the user provides a GitLab or GitHub issue URL and asks to fix, investigate, or reproduce it. Reads the issue and comments, assesses feasibility, creates a git worktree on a new branch, searches for the relevant code, attempts reproduction, implements a fix, validates it with targeted builds and tests, and writes a report. On user approval, commits, pushes, and opens an MR or PR.

Scripts under `scripts/` wrap `glab` and `gh`; whichever the issue needs must be installed and authenticated.

### manage-worktree

Triggered when the user asks to create or remove a git worktree. Creates the worktree under
`<repo_parent>/<repo_name>-worktrees/<repo_name>-<branch>`, copies `CLAUDE.local.md` files and
`.claude/settings.local.json` into it, and switches the session into it with `EnterWorktree`. Handles
removal with unsaved-work checks.

### synthesize-skill-update

Run by the maintainer when reviewing a PR from a user branch. Reads the diff against `main`, extracts generalisable knowledge, discards personal notes and overly specific hacks, and edits the skill files in place. Produces a changelog entry and a list of discarded items.

## Contributing workflow

- `main` — stable, shared skills; protected, requires PR + approval to merge
- `<name>` — personal branch for local improvements and lessons learned

Before opening a PR: run `/ocudu-tools:synthesize-skill-update` on your branch to clean it up first.

## Extending the plugin

Before adding, editing, renaming or removing a skill, read [`DESIGN.md`](DESIGN.md).

To add a new skill, create `skills/<skill-name>/SKILL.md` with frontmatter (`name`, `description`, `version`) and the skill instructions. No build step or registration needed — Claude Code discovers skills from the directory structure defined in `plugin.json`.
