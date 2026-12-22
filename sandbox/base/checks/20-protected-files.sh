#!/usr/bin/env bash
# Fails if the change touches protected files: those that control how the
# code is built and checked (build scripts, dependency pins, CI, the
# repository's own checks), where checks get loosened, and the requirements,
# where goalposts get moved. A human should look at them first.
# Allowed when the session was started with HARNESS_ALLOW_PROTECTED_CHANGES=1.
set -euo pipefail
if [ "${HARNESS_ALLOW_PROTECTED_CHANGES:-0}" = 1 ]; then exit 0; fi

found=0
while read -r file; do
  if /usr/local/lib/harness/is-protected "$file"; then echo "changed: $file"; found=1; fi
done < "${HARNESS_CHANGES:-/harness}/changed-files"
if [ "$found" = 1 ]; then
  echo "only a human can approve these: review them, then start the session with HARNESS_ALLOW_PROTECTED_CHANGES=1 ./harnessw"
  exit 1
fi
