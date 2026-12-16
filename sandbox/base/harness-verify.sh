#!/usr/bin/env bash
# Runs the checks for ./harnessw verify, in a fresh sandbox, on a copy of the
# repository's working tree in /workspace. Each check is a script in
# /usr/local/lib/harness/checks/, run in name order (base and variants add
# their own). A check exits non-zero and says why if it fails; its output is
# only shown then. Every check runs; the exit status is 1 if any failed.
#
# Checks that look at what changed read /harness/changes.diff and
# /harness/changed-files: the working tree compared with its base branch
# (empty if none).
set -uo pipefail

# A fixed environment, so results don't depend on the machine.
# SOURCE_DATE_EPOCH (the commit time) is set by harnessw.
export TZ=UTC LANG=C.UTF-8 LC_ALL=C.UTF-8 CI=true
umask 022
cd /workspace || exit 1

failed=0
for check in /usr/local/lib/harness/checks/*.sh; do
  name="$(basename "$check" .sh)"
  name="${name#[0-9][0-9]-}"
  if out="$("$check" 2>&1)"; then
    echo "ok      $name"
  else
    echo "FAILED  $name"
    printf '%s\n' "$out" | tail -n 60 | sed 's/^/        /'
    failed=1
  fi
done
exit "$failed"
