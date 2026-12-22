#!/usr/bin/env bash
# Claude Code PreToolUse hook (Edit, Write, NotebookEdit): progressive
# disclosure of the knowledge base. The first time in a session that Claude
# edits a file a topic covers (the applies-to patterns in an approved
# docs/knowledge/<topic>/README.md), the edit is held back (exit 2) and Claude
# is told to read the topic first. Making the edit again then goes ahead.
set -uo pipefail
file="$(jq -r '.tool_input.file_path // .tool_input.notebook_path // empty')"
file="${file#/workspace/}"
if [ -z "$file" ]; then exit 0; fi
knowledge="$(mktemp -d)"
/usr/local/lib/harness/approved-knowledge "$knowledge"
seen=/tmp/harness-topics-read
mkdir -p "$seen"
for readme in "$knowledge"/docs/knowledge/*/README.md; do
  if [ ! -f "$readme" ]; then continue; fi
  topic="$(basename "$(dirname "$readme")")"
  if [ -e "$seen/$topic" ]; then continue; fi
  patterns="$(sed -n 's/^applies-to:[[:space:]]*//p' "$readme" | head -n 1)"
  set -f   # the patterns are matched, not expanded
  for pattern in $patterns; do
    # shellcheck disable=SC2053 # the pattern is a glob on purpose
    if [[ "$file" == $pattern ]]; then
      touch "$seen/$topic"
      echo "$file is covered by the knowledge topic '$topic'. Before changing it, read" \
        "docs/knowledge/$topic/README.md and the decisions and patterns it points to, and" \
        "follow them. Then make this edit again." >&2
      exit 2
    fi
  done
  set +f
done
