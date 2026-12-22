#!/usr/bin/env bash
# harness-build ID: the start of /build. Checks that requirement ID exists and
# its plan is approved (merged into main), then switches to the branch req/ID
# (created from main if it doesn't exist) and prints the approved plan for
# Claude to build. Changes nothing if any check fails.
set -uo pipefail
die() { echo "build: $*" >&2; exit 1; }
id="${1:-}"
branch="req/$id"
[ -n "$id" ] || die "usage: harness-build REQUIREMENT-ID"
cd /workspace || exit 1
[ -f "docs/requirements/$id.md" ] || die "there's no docs/requirements/$id.md"
plan="$(/usr/local/lib/harness/approved-plan "$id")" \
  || die "the plan for $id isn't approved: run /plan $id, then merge the plan into main"

if [ "$(git branch --show-current)" != "$branch" ]; then
  [ -z "$(git status --porcelain)" ] || die "commit or discard the uncommitted changes first"
  if git rev-parse --verify --quiet "$branch" >/dev/null; then
    git checkout -q "$branch" || die "couldn't switch to $branch"
  else
    git checkout -q -b "$branch" main || die "couldn't create $branch from main"
  fi
fi
echo "build: on $branch. The approved plan for $id:"
printf '%s\n' "$plan"
