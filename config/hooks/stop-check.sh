#!/usr/bin/env bash
# Claude Code Stop hook: the repository's quality gate.
#
# If the repository has a .harness/check file, run it before Claude is allowed
# to finish. If it fails, block the stop and hand Claude the output so it fixes
# the problem. No .harness/check (or one with only comments) means no gate.
#
#   .harness/check executable      -> run directly (any language, via shebang)
#   .harness/check not executable  -> run with bash (e.g. a single command line)
#
# Environment:
#   HARNESS_CHECK_TIMEOUT       seconds before the check is killed (default 900)
#   HARNESS_CHECK_MAX_ATTEMPTS  consecutive failed checks in one session before
#                               Claude is allowed to stop anyway (default 3)
#
# Reads the hook payload (JSON) on stdin; writes a JSON decision on stdout.
set -uo pipefail

input="$(cat)"
field() { jq -r "$1 // empty" <<<"$input" 2>/dev/null; }

cwd="$(field .cwd)"
[ -d "$cwd" ] || cwd=/workspace
root="$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null)" || root="$cwd"
check="$root/.harness/check"

[ -f "$check" ] || exit 0
# Skip a file that has nothing but comments and blank lines.
grep -qv '^[[:space:]]*\(#.*\)\{0,1\}$' "$check" || exit 0

timeout_s="${HARNESS_CHECK_TIMEOUT:-900}"
max_attempts="${HARNESS_CHECK_MAX_ATTEMPTS:-3}"
session="$(field .session_id | tr -cd 'A-Za-z0-9_-')"
state="${TMPDIR:-/tmp}/harness-check-${session:-default}.failures"

if [ -x "$check" ]; then cmd=("$check"); else cmd=(bash "$check"); fi

out="$(cd "$root" && timeout "$timeout_s" "${cmd[@]}" </dev/null 2>&1)"
status=$?

if [ "$status" -eq 0 ]; then
  rm -f "$state"
  exit 0
fi

failures=$(( $(cat "$state" 2>/dev/null || echo 0) + 1 ))
echo "$failures" > "$state"

[ "$status" -eq 124 ] && out="${out}
(killed after ${timeout_s}s)"
tail_out="$(tail -n 80 <<<"$out")"

if [ "$failures" -ge "$max_attempts" ]; then
  rm -f "$state"
  jq -n --arg n "$failures" '{
    systemMessage: ("harness: .harness/check still failing after " + $n + " attempts; allowing stop")
  }'
  exit 0
fi

jq -n --arg out "$tail_out" --arg code "$status" '{
  decision: "block",
  reason: ("The repository quality gate .harness/check failed (exit " + $code + "). Fix the problem, then finish. Last lines of output:\n" + $out)
}'
exit 0
