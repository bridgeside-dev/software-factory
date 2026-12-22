#!/usr/bin/env bash
# Runs /review in a Claude session. A council of reviewers, each a separate
# `claude -p` with a clean context (its own empty config directory, so no
# session history or memory), in read-only plan mode, and one brief (a
# "lens"), reviews the change against the repository's requirements, in
# parallel. A judge then checks every finding against the code, merges
# duplicates, drops what it can't confirm and gives the verdict.
#
# Lenses: /etc/harness/review/lenses/*.md, plus the repository's own in
# .harness/review/*.md. The change is the working tree compared with where it
# left main (see prepare-changes).
# harness-review [ID] reviews the change against requirement ID
# (docs/requirements/ID.md and its approved plan), or against all of
# docs/requirements/ without an ID.
# Exit status: 0 nothing blocking, 1 the judge found something blocking,
# 2 the review couldn't be completed.
set -uo pipefail
cd /workspace || exit 2
prompts=/etc/harness/review
changes="${HARNESS_CHANGES:-}"
if [ -z "$changes" ]; then
  changes="$(mktemp -d)"
  /usr/local/lib/harness/prepare-changes "$changes" >/dev/null
fi

# A reviewer or the judge: a fresh Claude that can read but not change anything.
# HARNESS_REVIEW tells the Stop hook there's nothing to verify.
ask() { HARNESS_REVIEW=1 CLAUDE_CONFIG_DIR="$(mktemp -d)" claude -p --permission-mode plan; }
if [ ! -s "$changes/changes.diff" ]; then
  echo "review: there are no changes to review"
  exit 0
fi
context="The change under review is in $changes/changes.diff; the files it touches are listed in $changes/changed-files. The repository is in /workspace. Read whatever you need."
if [ -n "${1:-}" ]; then
  plan="$(mktemp)"
  /usr/local/lib/harness/approved-plan "$1" > "$plan" || exit 2
  context="$context The requirement is /workspace/docs/requirements/$1.md, and its approved plan is in $plan."
else
  context="$context The requirements are in /workspace/docs/requirements/."
fi

out="$(mktemp -d)"
pids=()
for lens in "$prompts"/lenses/*.md .harness/review/*.md; do
  if [ ! -f "$lens" ]; then continue; fi
  name="$(basename "$lens" .md)"
  if [[ "$lens" == .harness/* ]]; then name="repo-$name"; fi
  { cat "$prompts/reviewer.md" "$lens"; echo; echo "$context"; } \
    | ask > "$out/$name.findings" 2> "$out/$name.err" &
  pids+=("$!")
done
for pid in "${pids[@]}"; do
  if ! wait "$pid"; then
    echo "review: a reviewer failed:"
    cat "$out"/*.err
    exit 2
  fi
done

if ! report="$({
    cat "$prompts/judge.md"
    echo
    echo "$context"
    for findings in "$out"/*.findings; do
      echo
      echo "## Reviewer: $(basename "$findings" .findings)"
      cat "$findings"
    done
  } | ask)"; then
  echo "review: the judge failed"
  exit 2
fi
printf '%s\n' "$report"
case "$(grep -E '^VERDICT: (pass|fail)' <<<"$report" | tail -n 1)" in
  "VERDICT: pass") exit 0 ;;
  "VERDICT: fail") exit 1 ;;
  *) echo "review: the judge gave no verdict"; exit 2 ;;
esac
