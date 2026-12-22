#!/usr/bin/env bash
# prepare-changes DIR: write DIR/changes.diff and DIR/changed-files, the
# repository's working tree (as `git add -A` would commit it: tracked and new
# files, without what .gitignore excludes) compared with where it left
# origin/main or main. Uses a copy of the index, so the staging area isn't
# touched. Prints the working tree's git tree id, which changes whenever a file
# does. Empty results outside a git repository or without a main branch.
set -uo pipefail
dir="$1"
mkdir -p "$dir"
: > "$dir/changes.diff"
: > "$dir/changed-files"
cd /workspace || exit 0
gitdir="$(git rev-parse --absolute-git-dir 2>/dev/null)" || exit 0
cp "$gitdir/index" "$dir/index" 2>/dev/null || rm -f "$dir/index"
GIT_INDEX_FILE="$dir/index" git add -A
tree="$(GIT_INDEX_FILE="$dir/index" git write-tree)"
for ref in origin/main main; do
  if since="$(git merge-base "$ref" HEAD 2>/dev/null)"; then
    git diff --no-color "$since" "$tree" > "$dir/changes.diff"
    git diff --name-only "$since" "$tree" > "$dir/changed-files"
    break
  fi
done
echo "$tree"
