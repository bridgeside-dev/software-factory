#!/usr/bin/env bash
# Runs the checks (/verify in a Claude session, and the Stop hook) on the
# repository in /workspace. Each check is a script: first the harness's in
# /usr/local/lib/harness/checks/ (base and variants add their own), then the
# repository's own in .harness/checks/, then the knowledge base's: core's and
# the variant's in /etc/harness/knowledge/<layer>/<topic>/checks/, and the
# repository's in docs/knowledge/<topic>/checks/ (as approved on main; see
# approved-knowledge). A check exits non-zero and says why if it fails; its output is
# only shown then. Every check runs; the exit status is 1 if any failed.
#
# Checks that look at what changed read changes.diff and changed-files in
# $HARNESS_CHANGES: the working tree compared with where it left main (see
# prepare-changes, which runs here if it hasn't already).
set -uo pipefail
cd /workspace || exit 1
if [ -z "${HARNESS_CHANGES:-}" ]; then
  HARNESS_CHANGES="$(mktemp -d)"
  /usr/local/lib/harness/prepare-changes "$HARNESS_CHANGES" >/dev/null
fi

# A fixed environment, so results don't depend on the machine.
export HARNESS_CHANGES TZ=UTC LANG=C.UTF-8 LC_ALL=C.UTF-8 CI=true
export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-$(git log -1 --format=%ct 2>/dev/null || echo 0)}"
umask 022

knowledge="$(mktemp -d)"
/usr/local/lib/harness/approved-knowledge "$knowledge"

failed=0
for check in /usr/local/lib/harness/checks/*.sh .harness/checks/*.sh \
    /etc/harness/knowledge/*/*/checks/*.sh "$knowledge"/docs/knowledge/*/checks/*.sh; do
  if [ ! -f "$check" ]; then continue; fi
  name="$(basename "$check" .sh)"
  name="${name#[0-9][0-9]-}"
  if [[ "$check" == .harness/* ]]; then name="repo: $name"; fi
  if [[ "$check" == "$knowledge"/* || "$check" == /etc/harness/knowledge/* ]]; then
    topic="$(dirname "$(dirname "$check")")"   # e.g. core/testing, java/testing, or a repository topic
    topic="${topic#/etc/harness/knowledge/}"; topic="${topic#"$knowledge"/docs/knowledge/}"
    name="topic: $topic/$name"
  fi
  # Run with bash: a repository's check may not have its executable bit set.
  if out="$(bash "$check" 2>&1)"; then
    echo "ok      $name"
  else
    echo "FAILED  $name"
    printf '%s\n' "$out" | tail -n 60 | sed 's/^/        /'
    failed=1
  fi
done
exit "$failed"
