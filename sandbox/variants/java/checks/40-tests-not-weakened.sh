#!/usr/bin/env bash
# Fails if the change removes tests (@Test) or adds ways to skip them
# (@Disabled, @Ignore) in Java or Kotlin code.
set -euo pipefail
lines() { /usr/local/lib/harness/diff-lines "$1" | awk -F'\t' '$1 ~ /\.(java|kt)$/'; }
count_tests() { grep -cE '@Test([^A-Za-z]|$)' || true; }

removed="$(lines - | count_tests)"
added="$(lines + | count_tests)"
failed=0
if [ "$removed" -gt "$added" ]; then
  echo "the change removes $((removed - added)) test(s): $removed @Test removed, $added added"
  failed=1
fi
if skips="$(lines + | grep -E '@(Disabled|Ignore)([^A-Za-z]|$)')"; then
  echo "the change skips tests:"
  printf '%s\n' "$skips" | sed 's/\t/: /'
  failed=1
fi
exit "$failed"
