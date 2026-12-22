#!/usr/bin/env bash
# approved-plan ID: print requirement ID's approved plan: docs/plans/ID.md as
# it is on the approved ref (see approved-ref). Merging a plan into main is what
# approves it. Fails if there's no approved plan.
set -uo pipefail
id="${1:?usage: approved-plan REQUIREMENT-ID}"
cd /workspace || exit 1
ref="$(/usr/local/lib/harness/approved-ref)" || { echo "approved-plan: there's no main branch" >&2; exit 1; }
git show "$ref:docs/plans/$id.md" 2>/dev/null && exit 0
echo "approved-plan: docs/plans/$id.md isn't on $ref yet: merging it into main approves it" >&2
exit 1
