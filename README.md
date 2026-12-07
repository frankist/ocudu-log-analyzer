# ocudu-tools

Claude Code skills for working with [OCUDU](https://github.com/srsran/ocudu) — an open-source 5G CU/DU implementation. Covers instrumentation, observability, and diagnostics across the OCUDU stack.

## Skills

### fix-issue

Autonomously investigates and fixes a GitLab or GitHub issue in an isolated git worktree. Trigger: share an issue URL and ask to fix or investigate it.

The skill reads the issue and all comments, assesses whether a local fix is feasible, creates a worktree on a new branch, locates the relevant code, attempts to reproduce the bug, implements a fix, and validates it with targeted builds and tests. It then writes a report and—on your approval—commits, pushes, and opens an MR (GitLab) or PR (GitHub).

Requires `glab` (GitLab) or `gh` (GitHub), installed and authenticated.

### synthesize-skill-update

Cleans up a personal branch before it is merged into `main`. Run it when reviewing a PR. It reads the diff, extracts generalisable knowledge, discards personal notes and overly specific hacks, edits the skill files in place, and produces a changelog entry with a list of what was kept and what was dropped.

## Installation

### Option A — Marketplace (read-only)

Add the marketplace, then install the plugin:

```
/plugin marketplace add frankist/ocudu-tools
/plugin install ocudu-tools
```

Or browse via `/plugin > Discover`.

### Option B — Clone and symlink (recommended if you want to edit skills)

Clone the repo and symlink each individual skill into Claude Code's skills directory so your changes are picked up immediately and you can source-control them:

```bash
git clone https://github.com/frankist/ocudu-tools
ln -s ./ocudu-tools/<your_skill_of_choice> <path_to_project_or_home>/.claude/skills
```

With this setup you can branch, edit skill instructions, and commit your findings — then open a PR to share them back.

## Configuration

### Forge CLI

`fix-issue` talks to the forge through its CLI. Authenticate the one hosting your issues:

```bash
# GitLab
glab auth login --hostname gitlab.com
# GitHub
gh auth login
```

## Usage

Skills trigger automatically from natural language. Examples:

**fix-issue**
- "Fix this issue: https://gitlab.com/ocudu/ocudu/-/issues/1234"
- "Investigate https://github.com/<owner>/<repo>/issues/42"
- "Look at issue #567 and fix it"

## Contributing

### Branch model

| Branch | Purpose |
|---|---|
| `main` | Stable, shared skills — the version installed by users |
| `<name>` | Personal branch — local improvements, lessons learned, experimental notes |

### Proposing a skill update

1. Branch off `main`: `git checkout -b <your-name>`
2. Make your changes — refine instructions, fix gaps
3. Run `/ocudu-tools:synthesize-skill-update` to clean up your branch before submitting
4. Open a PR against `main`

### Review process

PRs are reviewed with the `synthesize-skill-update` skill, which extracts the generalisable knowledge from your branch, discards personal or overly specific notes, and merges the result cleanly into `main`. You will receive a summary of what was kept and what was left out.

## License

BSD 3-Clause — see [LICENSE](LICENSE).
