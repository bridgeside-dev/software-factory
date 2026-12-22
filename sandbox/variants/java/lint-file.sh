#!/usr/bin/env bash
# lint-file FILE...: runs PMD on the given Java files (others are ignored),
# with the harness's rules plus the repository's own (.harness/pmd/*.xml) and
# the knowledge base's (core's and java's /etc/harness/knowledge/<layer>/<topic>/pmd.xml,
# and the repository's docs/knowledge/<topic>/pmd.xml as approved on main).
# Fails on findings. Used by the static-analysis check and the after-edit hook.
set -euo pipefail
cd /workspace
files="$(mktemp)"
for file in "$@"; do
  if [[ "$file" == *.java ]] && [ -f "$file" ]; then echo "$file"; fi
done > "$files"
if [ ! -s "$files" ]; then exit 0; fi
knowledge="$(mktemp -d)"
/usr/local/lib/harness/approved-knowledge "$knowledge"
rulesets=/etc/harness/pmd/harness.xml
for ruleset in .harness/pmd/*.xml /etc/harness/knowledge/*/*/pmd.xml "$knowledge"/docs/knowledge/*/pmd.xml; do
  if [ -f "$ruleset" ]; then rulesets="$rulesets,$ruleset"; fi
done
env -u JAVA_TOOL_OPTIONS pmd check --no-progress --no-cache -f text -R "$rulesets" --file-list "$files"
