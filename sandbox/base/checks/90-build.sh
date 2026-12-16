#!/usr/bin/env bash
# Builds and tests the code: the repository's .harness/verify if it has one
# (run directly if executable, otherwise with bash), else the variant's
# default build. base has no default build.
set -euo pipefail
default=/usr/local/lib/harness/build-default

# Check the mode bits: `test -x` can report non-executable files as
# executable on some bind mounts (e.g. Docker Desktop).
has_exec_bit() { [ -f "$1" ] && [ -n "$(find "$1" -maxdepth 0 -perm -u+x)" ]; }

if [ -f .harness/verify ]; then
  if has_exec_bit .harness/verify; then exec ./.harness/verify; fi
  exec bash .harness/verify
fi
if [ -x "$default" ]; then exec "$default"; fi
echo "this variant has no default build; add .harness/verify"
exit 1
