#!/usr/bin/env bash
# Runs Claude Code. When an interactive session ends, Claude prints
# "Resume this session with: claude --resume <id>", which doesn't work from
# your machine. Replace it with the equivalent ./harnessw command.
set -uo pipefail

marker="$(mktemp)"
claude "$@"
status=$?

# Only interactive sessions in a terminal print the hint; -p (--print) doesn't.
interactive=1
[ -t 1 ] || interactive=0
for arg in "$@"; do
  case "$arg" in -p|--print) interactive=0 ;; esac
done

# The session Claude wrote to during this run, if any.
session="$(find "$CLAUDE_CONFIG_DIR/projects/-workspace" -maxdepth 1 -name '*.jsonl' -newer "$marker" \
  -printf '%T@ %f\n' 2>/dev/null | sort -rn | head -n 1 | awk '{print $2}')"
session="${session%.jsonl}"

if [ "$interactive" = 1 ] && [ -n "$session" ]; then
  # Claude's hint is three lines (blank, "Resume this session with:", the
  # command) and leaves the cursor below them: move up 3 lines and clear.
  printf '\r\033[3A\033[J'
  printf '\nResume this session with:\n  %s --resume %s\n\n' "${HARNESSW_CMD:-./harnessw}" "$session"
fi

rm -f "$marker"
exit "$status"
