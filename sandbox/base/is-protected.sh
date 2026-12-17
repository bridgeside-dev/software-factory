#!/usr/bin/env bash
# is-protected FILE: succeeds if FILE (relative to the repository) controls
# how the code is built and checked, per the patterns in
# /etc/harness/protected-files.d/*.txt (shell globs; * also matches /).
set -euo pipefail
patterns="$(sed 's/#.*//' /etc/harness/protected-files.d/*.txt)"
set -f   # from here on, the patterns are matched, not expanded
for pattern in $patterns; do
  # shellcheck disable=SC2053 # the pattern is a glob on purpose
  if [[ "$1" == $pattern ]]; then exit 0; fi
done
exit 1
