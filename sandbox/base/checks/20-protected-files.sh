#!/usr/bin/env bash
# Fails if the change touches files that control how the code is built and
# checked (build scripts, dependency locks, CI): that's where checks get
# loosened, so a human should look at them first. After reviewing, run
# ./harnessw verify --allow-build-changes.
# Patterns (shell globs; * also matches /) are in /etc/harness/protected-files.d/.
set -euo pipefail
if [ "${HARNESS_ALLOW_BUILD_CHANGES:-0}" = 1 ]; then exit 0; fi

patterns="$(sed 's/#.*//' /etc/harness/protected-files.d/*.txt)"
set -f   # from here on, the patterns are matched, not expanded
found=0
while read -r file; do
  for pattern in $patterns; do
    # shellcheck disable=SC2053 # the pattern is a glob on purpose
    if [[ "$file" == $pattern ]]; then echo "changed: $file"; found=1; break; fi
  done
done < /harness/changed-files
if [ "$found" = 1 ]; then
  echo "review these changes, then run: ./harnessw verify --allow-build-changes"
  exit 1
fi
