#!/usr/bin/env bash
# harness-ship ID: /ship. The final gate for requirement ID: its plan must be
# approved (merged into main), the branch req/ID must be checked out with
# everything committed, the checks
# (harness-verify) must pass, and a fresh review (harness-review ID) must find
# nothing blocking. Then req/ID is merged into main here; the user pushes it.
set -uo pipefail
die() { echo "ship: $*" >&2; exit 1; }
id="${1:-}"
branch="req/$id"
[ -n "$id" ] || die "usage: harness-ship REQUIREMENT-ID"
cd /workspace || exit 1
[ -f "docs/requirements/$id.md" ] || die "there's no docs/requirements/$id.md"
/usr/local/lib/harness/approved-plan "$id" >/dev/null || die "the plan for $id isn't approved"
[ "$(git branch --show-current)" = "$branch" ] || die "check out $branch first"
[ -z "$(git status --porcelain)" ] || die "commit or discard the uncommitted changes first"
# Knowledge changes are approved by merging a plan that proposes them, not
# shipped alongside the code.
if [ -n "$(git diff --name-only "$(/usr/local/lib/harness/approved-ref)...$branch" -- docs/knowledge)" ]; then
  die "$branch changes docs/knowledge/: propose knowledge changes with /plan, and approve them by merging the plan"
fi

echo "--- checks"
harness-verify || die "the checks failed; fix them before shipping"
echo "--- review"
harness-review "$id" || die "the review found blocking issues (or couldn't finish); fix them before shipping"

git checkout -q main || die "couldn't check out main"
git merge --no-ff -q -m "Ship $id" "$branch" || die "couldn't merge $branch into main"
echo "ship: merged $branch into main. Push it with: git push origin main"
