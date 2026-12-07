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

# Every comment is saved in full here; the context prints older bot comments only as an index.
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/fix-issue"
mkdir -p "$CACHE_DIR"
chmod 700 "$CACHE_DIR"
COMMENTS_FILE="$CACHE_DIR/${HOST}_${PROJECT_PATH//\//_}_${ISSUE_IID}.md"
ISSUE_FILE=$(mktemp "$CACHE_DIR/issue.XXXXXX.json")
trap 'rm -f "$ISSUE_FILE"' EXIT

# Normalise both forges to {url, title, state, labels, milestone, assignees, description, notes}.
# System notes (label, assignee and mention events) carry no diagnostic content.
if [[ $FORGE == gitlab ]]; then
  # glab issue view --comments returns only the oldest 20 notes, dropping the newest; page
  # through the notes API instead. GitLab has no bot flag: access-token bots are named
  # group_<id>_bot_<hash> or project_<id>_bot_<hash>.
  API_PATH="projects/$(jq -rn --arg p "$PROJECT_PATH" '$p | @uri')/issues/$ISSUE_IID"
  glab api --hostname "$HOST" "$API_PATH" | jq --slurpfile pages <(
    glab api --hostname "$HOST" --paginate "$API_PATH/notes?per_page=100&sort=asc&order_by=created_at") '{
    url: .web_url, title, state, labels,
    milestone: .milestone.title, assignees: [.assignees[].username], description,
    notes: [($pages | add // [])[] | select(.system | not)
            | {at: .created_at, who: .author.username, body,
               bot: (.author.username | test("^(group|project)_[0-9]+_bot_"))}]}' >"$ISSUE_FILE"
else
  # The REST comments endpoint, unlike gh issue view, says which authors are bots.
  GH_HOST="$HOST" gh issue view "$ISSUE_IID" --repo "$PROJECT_PATH" \
    --json url,title,state,labels,milestone,assignees,body | jq --slurpfile pages <(
    GH_HOST="$HOST" gh api --paginate "repos/$PROJECT_PATH/issues/$ISSUE_IID/comments?per_page=100") '{
    url, title, state, labels: [.labels[].name],
    milestone: .milestone.title, assignees: [.assignees[].login], description: .body,
    notes: [($pages | add // [])[]
            | {at: .created_at, who: .user.login, body, bot: (.user.type == "Bot")}]}' >"$ISSUE_FILE"
fi

# HTML comments hold bot state payloads, not text meant for readers.
# shellcheck disable=SC2016
NOTES_JQ='
  def clean: (. // "") | gsub("(?s)<!--.*?-->"; "") | gsub("^\\s+|\\s+$"; "");
  [.notes[] | {at: .at[0:16], who: (if .bot then "bot" else .who end), bot, body: (.body | clean)}
   | select(.body != "")]
  | (map(select(.bot)) | length) as $nbots
  | reduce .[] as $n ({line: 1, bots: 0, out: []};
      .bots += (if $n.bot then 1 else 0 end)
      | .out += [$n + {line, older_bot: ($n.bot and .bots < $nbots)}]
      | .line += 1 + ($n.body | split("\n") | length))
  | .out'

jq -r "$NOTES_JQ"' | .[] | "--- [\(.at)] \(.who):\n\(.body)"' "$ISSUE_FILE" >"$COMMENTS_FILE"

jq -r --arg file "$COMMENTS_FILE" '
  def clean: (. // "") | gsub("(?s)<!--.*?-->"; "") | gsub("^\\s+|\\s+$"; "");
  ('"$NOTES_JQ"') as $notes
  | ($notes | map(select(.older_bot)) | length) as $indexed
  | "url:        " + .url,
    "title:      " + .title,
    "state:      " + .state,
    "labels:     " + (.labels | join(", ")),
    "milestone:  " + (.milestone // "(none)"),
    "assignees:  " + (.assignees | join(", ")),
    "\ndescription:",
    (.description | clean),
    "\ncomments (\($notes | length), oldest first; \($indexed) older bot comments as one-line index entries):",
    "full text of every comment: \($file)",
    ($notes[] | if .older_bot
       then "--- [\(.at)] bot, line \(.line): \(.body | split("\n") | map(select(test("\\S"))) | first | .[0:160])"
       else "--- [\(.at)] \(.who):\n\(.body)" end),
    "\nCI jobs referenced (description first, newest comment last):",
    ([(.description | clean), $notes[].body]
     | map([scan("https://[^\\s)\\]]+/(?:-/jobs/[0-9]+|actions/runs/[0-9]+(?:/job/[0-9]+)?)")])
     | add // [] | reduce .[] as $u ([]; (. - [$u]) + [$u]) | if length == 0 then "(none)" else .[] end)
' "$ISSUE_FILE"
