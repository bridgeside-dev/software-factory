#!/usr/bin/env bash
# Runs Claude Code. After an interactive session, replaces Claude's own
# "Resume this session with: claude --resume <id>" hint (which doesn't work
# from the host) with the equivalent harnessw command.
set -uo pipefail

HARNESSW_CMD="${HARNESSW_CMD:-./harnessw}"
PROJECT_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects/-workspace"

# Claude prints the hint only for interactive sessions in a terminal.
interactive=1
[ -t 1 ] || interactive=0
case "${1:-}" in
  agents|auth|config|doctor|install|mcp|migrate-installer|plugin|remote-control|setup-token|update)
    interactive=0 ;;
esac
for arg in "$@"; do
  case "$arg" in
    -p|--print|-v|--version|-h|--help) interactive=0 ;;
  esac
done

marker="$(mktemp)"
claude "$@"
status=$?

if [ "$interactive" = 1 ]; then
  # The session transcript written (or appended to) during this run.
  session="$(find "$PROJECT_DIR" -maxdepth 1 -name '*.jsonl' -newer "$marker" -printf '%T@ %f\n' 2>/dev/null \
    | sort -rn | head -n 1 | awk '{print $2}')"
  session="${session%.jsonl}"
  if [ -n "$session" ]; then
    # Claude's hint is: a blank line, "Resume this session with:", and
    # "claude --resume <uuid>" (52 chars, which may wrap on narrow terminals).
    # The cursor is left on the line below it. Erase those lines.
    cols="$(stty size 2>/dev/null </dev/tty | awk '{print $2}')"
    [ -n "$cols" ] && [ "$cols" -gt 0 ] || cols=80
    lines=$((2 + (52 + cols - 1) / cols))
    printf '\r\033[%dA\033[J' "$lines"
    printf '\nResume this session with:\n  %s --resume %s\n\n' "$HARNESSW_CMD" "$session"
  fi
fi

rm -f "$marker"
exit "$status"
