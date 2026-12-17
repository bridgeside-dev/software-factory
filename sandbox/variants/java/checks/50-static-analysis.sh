#!/usr/bin/env bash
# Runs PMD (see lint-file) on the Java files the change touches. Fails on
# findings, and if the change adds PMD suppressions (NOPMD or
# @SuppressWarnings("PMD...")) instead of fixing the code.
set -euo pipefail
failed=0
if suppressions="$(/usr/local/lib/harness/diff-lines + | awk -F'\t' '$1 ~ /\.java$/' \
    | grep -E 'NOPMD|@SuppressWarnings\(.*"PMD')"; then
  echo "the change suppresses PMD findings:"
  printf '%s\n' "$suppressions" | sed 's/\t/: /'
  failed=1
fi
mapfile -t files < "${HARNESS_CHANGES:-/harness}/changed-files"
/usr/local/lib/harness/lint-file ${files[@]+"${files[@]}"} || failed=1
exit "$failed"
