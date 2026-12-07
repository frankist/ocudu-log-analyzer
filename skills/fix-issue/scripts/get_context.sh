#!/usr/bin/env bash
# get_context.sh <issue_url>
# Detects the forge from the URL, checks its CLI is installed and authenticated, fetches the issue.
# Outputs: forge, host, project path, issue iid, issue fields, human comments oldest first, and
# the CI job URLs referenced, newest last.
set -euo pipefail

URL="${1:-}"
if [[ -z "$URL" ]]; then
  echo "Error: issue URL required as argument" >&2
  exit 1
fi

# GitLab: https://<host>/<project_path>/-/issues/<iid>
# GitHub: https://<host>/<owner>/<repo>/issues/<number>
if [[ "$URL" =~ ^https://([^/]+)/(.+)/-/(issues|work_items)/([0-9]+) ]]; then
  FORGE=gitlab
  CLI=glab
elif [[ "$URL" =~ ^https://([^/]+)/([^/]+/[^/]+)/issues/([0-9]+) ]]; then
  FORGE=github
  CLI=gh
else
  echo "Error: not a GitLab or GitHub issue URL: $URL" >&2
  exit 1
fi
HOST=${BASH_REMATCH[1]}
PROJECT_PATH=${BASH_REMATCH[2]}
ISSUE_IID=${BASH_REMATCH[${#BASH_REMATCH[@]}-1]}

if ! command -v "$CLI" >/dev/null 2>&1; then
  echo "Error: $CLI is not installed." >&2
  exit 1
fi
if ! "$CLI" auth status --hostname "$HOST" >/dev/null 2>&1; then
  echo "Error: not authenticated with $HOST. Run: $CLI auth login --hostname $HOST" >&2
  exit 1
fi

echo "forge:        $FORGE"
echo "host:         $HOST"
echo "project path: $PROJECT_PATH"
echo "issue iid:    $ISSUE_IID"

# Normalise both forges to {url, title, state, labels, milestone, assignees, description, notes}.
# glab returns comments as .Notes; system notes (label, assignee and mention events) carry no
# diagnostic content, and GitHub's issue view has no equivalent events.
if [[ $FORGE == gitlab ]]; then
  glab issue view "$ISSUE_IID" --repo "$HOST/$PROJECT_PATH" --comments --output json | jq '{
    url: .web_url, title, state, labels,
    milestone: .milestone.title, assignees: [.assignees[].username], description,
    notes: [(.Notes // [])[] | select(.system | not) | {at: .created_at, who: .author.username, body}]}'
else
  GH_HOST="$HOST" gh issue view "$ISSUE_IID" --repo "$PROJECT_PATH" \
    --json url,title,state,labels,milestone,assignees,body,comments | jq '{
    url, title, state, labels: [.labels[].name],
    milestone: .milestone.title, assignees: [.assignees[].login], description: .body,
    notes: [.comments[] | {at: .createdAt, who: .author.login, body}]}'
fi | jq -r '
  # HTML comments hold bot state payloads, not text meant for readers.
  def clean: (. // "") | gsub("(?s)<!--.*?-->"; "") | gsub("^\\s+|\\s+$"; "");
  [.notes[] | {at: .at[0:16], who: (.who | sub("^group_[0-9]+_bot_.*"; "bot")), body: (.body | clean)}
   | select(.body != "")] as $notes
  | "url:        " + .url,
    "title:      " + .title,
    "state:      " + .state,
    "labels:     " + (.labels | join(", ")),
    "milestone:  " + (.milestone // "(none)"),
    "assignees:  " + (.assignees | join(", ")),
    "\ndescription:",
    (.description | clean),
    "\ncomments (\($notes | length), oldest first):",
    ($notes[] | "--- [\(.at)] \(.who):\n\(.body)"),
    "\nCI jobs referenced (description first, newest comment last):",
    ([(.description | clean), $notes[].body]
     | map([scan("https://[^\\s)\\]]+/(?:-/jobs/[0-9]+|actions/runs/[0-9]+(?:/job/[0-9]+)?)")])
     | add // [] | reduce .[] as $u ([]; (. - [$u]) + [$u]) | if length == 0 then "(none)" else .[] end)
'
