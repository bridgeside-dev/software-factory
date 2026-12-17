#!/usr/bin/env bash
# Claude Code Stop hook: before Claude finishes a turn, run the same checks as
# ./harnessw verify on the working tree. If any fail, Claude is shown why and
# keeps working (exit 2). Claude Code gives up after several attempts in a
# row, and ./harnessw verify still has the final say. Skipped when the files
# haven't changed since the last run that passed.
set -uo pipefail
cd /workspace || exit 0
git rev-parse --git-dir >/dev/null 2>&1 || exit 0

# The working tree as `git add -A` would commit it, in a copy of the index.
dir=/tmp/harness-stop
mkdir -p "$dir"
cp "$(git rev-parse --absolute-git-dir)/index" "$dir/index" 2>/dev/null || rm -f "$dir/index"
GIT_INDEX_FILE="$dir/index" git add -A
tree="$(GIT_INDEX_FILE="$dir/index" git write-tree)"
if [ "$tree" = "$(cat "$dir/passed" 2>/dev/null)" ]; then exit 0; fi

# What changed since the base branch, for the checks that compare.
: > "$dir/changes.diff"
: > "$dir/changed-files"
for ref in origin/main main; do
  if since="$(git merge-base "$ref" HEAD 2>/dev/null)"; then
    git diff --no-color "$since" "$tree" > "$dir/changes.diff"
    git diff --name-only "$since" "$tree" > "$dir/changed-files"
    break
  fi
done

if out="$(HARNESS_CHANGES="$dir" harness-verify 2>&1)"; then
  echo "$tree" > "$dir/passed"
  exit 0
fi
printf './harnessw verify would fail. Fix this before finishing:\n%s\n' "$out" >&2
exit 2
