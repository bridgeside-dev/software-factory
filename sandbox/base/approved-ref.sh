#!/usr/bin/env bash
# approved-ref: print the git ref that holds what's been approved: origin/main
# if the repository has it (the sandbox can't push there, so the agent can't
# approve its own work), otherwise main. Fails if there's neither.
cd /workspace || exit 1
for ref in origin/main main; do
  if git rev-parse --verify --quiet "$ref" >/dev/null; then echo "$ref"; exit 0; fi
done
exit 1
