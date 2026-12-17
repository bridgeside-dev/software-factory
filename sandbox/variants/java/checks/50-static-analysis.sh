#!/usr/bin/env bash
# Runs PMD on the Java files the change touches, with the harness's rules
# (/etc/harness/pmd/harness.xml) plus the repository's own in .harness/pmd/*.xml.
# Fails on any finding, and if the change adds PMD suppressions (NOPMD or
# @SuppressWarnings("PMD...")) instead of fixing the code.
set -euo pipefail
failed=0

if suppressions="$(/usr/local/lib/harness/diff-lines + | awk -F'\t' '$1 ~ /\.java$/' \
    | grep -E 'NOPMD|@SuppressWarnings\(.*"PMD')"; then
  echo "the change suppresses PMD findings:"
  printf '%s\n' "$suppressions" | sed 's/\t/: /'
  failed=1
fi

files="$(mktemp)"
while read -r file; do
  if [[ "$file" == *.java ]] && [ -f "$file" ]; then echo "$file"; fi
done < /harness/changed-files > "$files"
if [ -s "$files" ]; then
  rulesets=/etc/harness/pmd/harness.xml
  for ruleset in .harness/pmd/*.xml; do
    if [ -f "$ruleset" ]; then rulesets="$rulesets,$ruleset"; fi
  done
  env -u JAVA_TOOL_OPTIONS pmd check --no-progress --no-cache -f text -R "$rulesets" --file-list "$files" || failed=1
fi
exit "$failed"
