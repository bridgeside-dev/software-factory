#!/usr/bin/env bash
# On a requirement's build branch (req/<ID>), fails unless every acceptance
# criterion in docs/requirements/<ID>.md has an ID (a list item "- AC-1: ...")
# and something outside docs/, a test, references it as <ID>-<AC-ID> (e.g.
# REQ-001-AC-1). Searches the working tree as it would be committed: the copy
# of the index prepare-changes made. Not applicable on other branches.
set -euo pipefail
branch="$(git branch --show-current 2>/dev/null)" || exit 0
case "$branch" in req/?*) id="${branch#req/}" ;; *) exit 0 ;; esac
req="docs/requirements/$id.md"
[ -f "$req" ] || { echo "there's no $req"; exit 1; }

ids=0 unnamed=0 uncovered=0
while IFS= read -r item; do
  if [[ "$item" =~ ^-\ (AC-[0-9]+): ]]; then
    ids=$((ids + 1))
    token="$id-${BASH_REMATCH[1]}"
    # -w: REQ-001-AC-1 doesn't count as a reference to REQ-001-AC-10.
    if ! GIT_INDEX_FILE="${HARNESS_CHANGES:-/harness}/index" \
        git grep -q --cached -w -F -e "$token" -- . ':(exclude)docs/'; then
      echo "not covered: $token (${item#- })"
      uncovered=1
    fi
  else
    echo "no ID: $item"
    unnamed=1
  fi
# The list items in the "## Acceptance criteria" section, up to the next heading.
done < <(awk '/^#/ { in_ac = ($0 == "## Acceptance criteria") } in_ac && /^- /' "$req")

if [ "$ids" = 0 ] || [ "$unnamed" = 1 ]; then
  echo "$req needs each acceptance criterion, under '## Acceptance criteria', to start with an ID, e.g. '- AC-1: ...'; only a human can change it"
fi
if [ "$uncovered" = 1 ]; then
  echo "tag the test that covers each criterion with it, e.g. $id-AC-1 in a comment or a tag (JUnit: @Tag(\"$id-AC-1\"))"
fi
[ "$ids" -gt 0 ] && [ "$unnamed" = 0 ] && [ "$uncovered" = 0 ]
