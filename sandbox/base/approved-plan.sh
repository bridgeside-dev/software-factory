#!/usr/bin/env bash
# approved-plan ID: print requirement ID's approved plan, docs/plans/ID.md as
# it is on main. Merging a plan into main is what approves it. origin/main is
# used if the repository has it (the sandbox can't push, so the agent can't
# approve its own plan there), otherwise main. Fails if there's no approved plan.
set -uo pipefail
id="${1:?usage: approved-plan REQUIREMENT-ID}"
cd /workspace || exit 1
for ref in origin/main main; do
  if git rev-parse --verify --quiet "$ref" >/dev/null; then
    if git show "$ref:docs/plans/$id.md" 2>/dev/null; then exit 0; fi
    echo "approved-plan: docs/plans/$id.md isn't on $ref yet: merging it into main approves it" >&2
    exit 1
  fi
done
echo "approved-plan: there's no main branch" >&2
exit 1
