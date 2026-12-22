#!/usr/bin/env bash
# Claude Code PreToolUse hook (Edit, Write, NotebookEdit): progressive
# disclosure of the knowledge base. Its three layers are core and the
# variant's (in the image, /etc/harness/knowledge/<layer>/<topic>/) and the
# repository's (docs/knowledge/<topic>/, as approved on main). The first time
# in a session that Claude edits a file topics cover (the applies-to patterns
# in their README.md), the edit is held back (exit 2) and Claude is told to
# read those topics first. Making the edit again then goes ahead.
set -uo pipefail
file="$(jq -r '.tool_input.file_path // .tool_input.notebook_path // empty')"
file="${file#/workspace/}"
if [ -z "$file" ]; then exit 0; fi
knowledge="$(mktemp -d)"
/usr/local/lib/harness/approved-knowledge "$knowledge"
seen=/tmp/harness-topics-read
mkdir -p "$seen"
unread=()
for readme in /etc/harness/knowledge/*/*/README.md "$knowledge"/docs/knowledge/*/README.md; do
  if [ ! -f "$readme" ]; then continue; fi
  where="${readme#"$knowledge"/}"   # repository topics are named by their path in the repository
  key="${where//\//_}"
  if [ -e "$seen/$key" ]; then continue; fi
  patterns="$(sed -n 's/^applies-to:[[:space:]]*//p' "$readme" | head -n 1)"
  set -f   # the patterns are matched, not expanded
  for pattern in $patterns; do
    # shellcheck disable=SC2053 # the pattern is a glob on purpose
    if [[ "$file" == $pattern ]]; then
      touch "$seen/$key"
      unread+=("$where")
      break
    fi
  done
  set +f
done
if [ "${#unread[@]}" -gt 0 ]; then
  echo "$file is covered by the knowledge base. Before changing it, read these, and" \
    "the decisions and patterns they point to, and follow them: ${unread[*]}." \
    "Then make this edit again." >&2
  exit 2
fi
