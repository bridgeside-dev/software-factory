#!/usr/bin/env bash
# Fails if the change touches files that control how the code is built and
# checked (build scripts, dependency pins, CI, the repository's own checks):
# that's where checks get loosened, so a human should look at them first.
# After reviewing, run ./harnessw verify --allow-build-changes.
set -euo pipefail
if [ "${HARNESS_ALLOW_BUILD_CHANGES:-0}" = 1 ]; then exit 0; fi

found=0
while read -r file; do
  if /usr/local/lib/harness/is-protected "$file"; then echo "changed: $file"; found=1; fi
done < "${HARNESS_CHANGES:-/harness}/changed-files"
if [ "$found" = 1 ]; then
  echo "review these changes, then run: ./harnessw verify --allow-build-changes"
  exit 1
fi
