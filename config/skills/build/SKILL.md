---
name: build
description: Implement a requirement's approved plan, with an implementer and a test author working in parallel, then make the checks pass.
argument-hint: <REQUIREMENT-ID>
disable-model-invocation: true
---

Build requirement $ARGUMENTS.

1. Run `/usr/local/lib/harness/approved-plan $ARGUMENTS`. It prints the plan
   as merged into `main`, which is what approves it. If it fails, stop and tell
   the user to run `/plan $ARGUMENTS` and merge the plan.
2. Switch to the branch `req/$ARGUMENTS`, creating it from `main` if needed.
3. In parallel, start the `implementer` and `test-author` subagents, telling
   each the requirement ID.
4. When both have finished, run `harness-verify`. Fix what fails and run it
   again, until every check passes. If a test looks wrong, check it against
   the requirement before changing it; never weaken a test to make it pass.
5. Commit on `req/$ARGUMENTS`, then tell the user to run `/review $ARGUMENTS`.
