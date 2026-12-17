#!/usr/bin/env bash
# Claude Code PreToolUse hook (Edit, Write, NotebookEdit): refuses edits to
# files that control how the code is built and checked, unless the session was
# started with HARNESS_ALLOW_BUILD_CHANGES=1. Exit 2 blocks the edit and shows
# Claude why. Files changed by shell commands aren't seen here;
# ./harnessw verify catches those.
set -euo pipefail
if [ "${HARNESS_ALLOW_BUILD_CHANGES:-0}" = 1 ]; then exit 0; fi
file="$(jq -r '.tool_input.file_path // .tool_input.notebook_path // empty')"
file="${file#/workspace/}"
if [ -n "$file" ] && /usr/local/lib/harness/is-protected "$file"; then
  echo "$file controls how the code is built and checked, so it can't be changed in this session." \
    "Ask the user to make the change, or to restart with: HARNESS_ALLOW_BUILD_CHANGES=1 ./harnessw" >&2
  exit 2
fi
