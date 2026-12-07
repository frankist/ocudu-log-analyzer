# Design rules for skills in this repo

Check a skill change against every rule below before committing it.

## Public and portable

This repo is public and its skills run on any OCUDU contributor's machine.

- Name only public tools: `git`, `glab`, `gh`, `jq`, CMake, and Claude Code's own tools. A
  private helper (a remote build wrapper, a profiler front end, an internal sandbox) stays out
  of skill text, scripts, and docs, even as an example.
- Build and test with the commands the target project's `CLAUDE.md` or `AGENTS.md` prescribes.
  The user's own instructions route those commands to whatever local tooling they run.
- Paths are relative to the repo, the skill (`${CLAUDE_SKILL_DIR}`), or the git toplevel.
  Home directories, hostnames, usernames, and internal project paths stay out.

## Checkpoints

A skill pauses for the user only at a gate: before code is written, and before anything leaves
the machine (commit, push, MR, issue comment). Analysis runs straight through; uncertainty goes
into the report as a confidence level and the missing evidence, rather than into a question.

## Token economy

- A script pre-digests API output into what the skill acts on: drop system events, bot state
  payloads, and unused fields; extract the values a later phase needs (URLs, IDs) as a list.
- Verify every field a script reads against real output before relying on it. `glab` returns
  issue comments as `.Notes`, not `.comments`; a wrong key fails silently as an empty list.
- Fetch everything, inline only what matters. Page through list endpoints (`glab issue view
  --comments` returns only the oldest 20 notes). Repetitive machine content, such as older bot
  comments, goes to a file; the context carries one index line per item, with a line number to
  read it by.
- Fetch once. Later phases reuse the context output rather than re-querying.
- Locate, then read: grep for the exact string, read the line range, and hand multi-file sweeps
  to a subagent that returns file:line.
- Write a large artifact once. A report goes to a file; the reply carries its path and the
  sections the user decides on.
- Invoke scripts exactly as `allowed-tools` lists them (`"${CLAUDE_SKILL_DIR}/scripts/x.sh"`,
  not `bash x.sh`); a mismatch costs a permission prompt on every run.

## Renaming or removing a skill

A skill's name lives in more places than its directory. In the same change, update:

- the skill's frontmatter `name` and heading;
- `README.md`, `CLAUDE.md`, and other skills that name it;
- every symlink and skills list outside this repo that points at the old path. Find them with
  `find ~ -xdev -type l -lname '*<old-name>*'` and say which ones the change leaves behind.
