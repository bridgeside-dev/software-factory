#!/usr/bin/env bash
# Deterministic verification entry point, run by `./harnessw verify` in a fresh
# sandbox on a clean copy of the committed HEAD. Runs .harness/verify if the
# repository has one, otherwise the variant's default checks. The exit status
# is the verdict.
set -euo pipefail

# A normalised environment, so results don't depend on the host.
# SOURCE_DATE_EPOCH (the commit time) is set by harnessw.
export TZ=UTC LANG=C.UTF-8 LC_ALL=C.UTF-8 CI=true
umask 022
cd /workspace

# Check the file's mode bits: `test -x` can report non-executable files as
# executable on some bind mounts (e.g. Docker Desktop).
has_exec_bit() { [ -f "$1" ] && [ -n "$(find "$1" -maxdepth 0 -perm -u+x)" ]; }

repo_verify=.harness/verify
variant_verify=/usr/local/lib/harness/verify-variant

if [ -f "$repo_verify" ]; then
  echo "harness-verify: running $repo_verify"
  if has_exec_bit "$repo_verify"; then
    exec "./$repo_verify"
  fi
  exec bash "$repo_verify"
fi
if [ -x "$variant_verify" ]; then
  echo "harness-verify: running the default checks of the ${HARNESS_VARIANT:-?} variant"
  exec "$variant_verify"
fi
echo "harness-verify: nothing to verify: the ${HARNESS_VARIANT:-?} variant has no default checks; add .harness/verify" >&2
exit 2
