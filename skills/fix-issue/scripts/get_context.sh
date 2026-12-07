#!/usr/bin/env bash
# get_context.sh <issue_url>
# Checks glab is installed and authenticated, parses the issue URL, fetches issue data.
# Outputs: gitlab host, project path, issue iid, issue fields, human comments oldest first,
# and the CI job URLs referenced, newest last.
set -euo pipefail

URL="${1:-}"
if [[ -z "$URL" ]]; then
  echo "Error: GitLab issue URL required as argument" >&2
  exit 1
fi

if ! command -v glab >/dev/null 2>&1; then
  echo "Error: glab is not installed. See https://gitlab.com/gitlab-org/cli#installation" >&2
  exit 1
fi

# Parse https://<host>/<project_path>/-/issues/<iid>
GITLAB_HOST=$(echo "$URL" | sed 's|https://||' | cut -d/ -f1)
PROJECT_PATH=$(echo "$URL" | sed "s|https://$GITLAB_HOST/||" | sed 's|/-/.*||')
ISSUE_IID=$(echo "$URL" | grep -oE '[0-9]+$')

if [[ -z "$GITLAB_HOST" || -z "$PROJECT_PATH" || -z "$ISSUE_IID" ]]; then
  echo "Error: could not parse GitLab issue URL: $URL" >&2
  exit 1
fi

if ! glab auth status --hostname "$GITLAB_HOST" >/dev/null 2>&1; then
  echo "Error: not authenticated with $GITLAB_HOST. Run: glab auth login --hostname $GITLAB_HOST" >&2
  exit 1
fi

echo "gitlab host:  $GITLAB_HOST"
echo "project path: $PROJECT_PATH"
echo "issue iid:    $ISSUE_IID"

ISSUE_JSON=$(glab issue view "$ISSUE_IID" \
  --repo "$GITLAB_HOST/$PROJECT_PATH" \
  --comments \
  --output json)

# glab returns comments as .Notes. System notes (label, assignee and mention events) and
# HTML comments (bot state payloads) carry no diagnostic content.
echo "$ISSUE_JSON" | jq -r '
  def clean: gsub("(?s)<!--.*?-->"; "") | gsub("^\\s+|\\s+$"; "");
  [(.Notes // [])[] | select(.system | not) | {at: .created_at[0:16], who: (.author.username | sub("^group_[0-9]+_bot_.*"; "bot")), body: (.body | clean)}
   | select(.body != "")] as $notes
  | "url:        " + .web_url,
    "title:      " + .title,
    "state:      " + .state,
    "labels:     " + ([.labels[]] | join(", ")),
    "milestone:  " + (.milestone.title // "(none)"),
    "assignees:  " + ([.assignees[].username] | join(", ")),
    "\ndescription:",
    (.description | clean),
    "\ncomments (\($notes | length), oldest first):",
    ($notes[] | "--- [\(.at)] \(.who):\n\(.body)"),
    "\nCI jobs referenced (description first, newest comment last):",
    ([(.description | clean), $notes[].body] | map([scan("https://[^\\s)\\]]+/-/jobs/[0-9]+")]) | add // []
     | reduce .[] as $u ([]; (. - [$u]) + [$u]) | if length == 0 then "(none)" else .[] end)
'
