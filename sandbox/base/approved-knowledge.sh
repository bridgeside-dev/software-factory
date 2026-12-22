#!/usr/bin/env bash
# approved-knowledge DIR: extract the approved knowledge base, docs/knowledge/
# as it is on the approved ref (see approved-ref), into DIR/docs/knowledge/.
# Only this version is used to check work, so editing it on a branch changes
# nothing until it's merged. Does nothing if there's no knowledge base.
set -uo pipefail
dir="${1:?usage: approved-knowledge DIR}"
mkdir -p "$dir"
cd /workspace || exit 0
ref="$(/usr/local/lib/harness/approved-ref 2>/dev/null)" || exit 0
if git cat-file -e "$ref:docs/knowledge" 2>/dev/null; then
  git archive "$ref" docs/knowledge | tar -x -C "$dir"
fi
