#!/usr/bin/env bash
# Claude Code PostToolUse hook (Edit, Write): lints the edited file with the
# variant's linter, if it has one (/usr/local/lib/harness/lint-file), and shows
# Claude the findings straight away (exit 2).
set -uo pipefail
lint=/usr/local/lib/harness/lint-file
file="$(jq -r '.tool_input.file_path // empty')"
if [ -z "$file" ] || [ ! -x "$lint" ]; then exit 0; fi
cd /workspace || exit 0
if ! out="$("$lint" "${file#/workspace/}" 2>&1)"; then
  printf '%s\n' "$out" >&2
  exit 2
fi
