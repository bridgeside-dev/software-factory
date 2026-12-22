---
name: plan
description: Plan how to implement a requirement (docs/requirements/<ID>.md), on a branch, for the user to approve by merging it into main.
argument-hint: <REQUIREMENT-ID>
disable-model-invocation: true
---

Plan requirement $ARGUMENTS.

1. If `docs/requirements/$ARGUMENTS.md` doesn't exist, stop and tell the user:
   requirements are theirs to write.
2. Switch to the branch `plan/$ARGUMENTS`, creating it from `main` if needed.
3. Have the `planner` subagent plan requirement $ARGUMENTS.
4. Commit what it wrote on `plan/$ARGUMENTS`. Tell the user to review the plan
   (`docs/plans/$ARGUMENTS.md`) and any knowledge changes and, if they agree,
   merge `plan/$ARGUMENTS` into `main`: that approves them.
