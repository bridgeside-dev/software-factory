#!/usr/bin/env bash
# Claude Code Stop hook: before Claude finishes a turn, run the checks
# (harness-verify) on the working tree. If any fail, Claude is shown why and
# keeps working (exit 2). Claude Code gives up after several attempts in a
# row. Skipped when the files haven't changed since the last run that passed.
set -uo pipefail
# Reviewers (/review) only read; there's nothing for them to verify.
if [ -n "${HARNESS_REVIEW:-}" ]; then exit 0; fi

dir=/tmp/harness-stop
tree="$(/usr/local/lib/harness/prepare-changes "$dir")"
if [ -z "$tree" ] || [ "$tree" = "$(cat "$dir/passed" 2>/dev/null)" ]; then exit 0; fi
if out="$(HARNESS_CHANGES="$dir" harness-verify 2>&1)"; then
  echo "$tree" > "$dir/passed"
  exit 0
fi
printf 'The checks (/verify) failed. Fix this before finishing:\n%s\n' "$out" >&2
exit 2
