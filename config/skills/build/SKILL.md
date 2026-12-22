---
name: build
description: Implement a requirement's approved plan, with an implementer and a test author working in parallel, then make the checks pass.
argument-hint: <REQUIREMENT-ID>
disable-model-invocation: true
---

Build requirement $ARGUMENTS.

1. Run `harness-build $ARGUMENTS`. If it fails, stop and tell the user why;
   don't try to get around it. Otherwise you're on the branch
   `req/$ARGUMENTS`, and it has printed the approved plan.
2. In parallel, start the `implementer` and `test-author` subagents, telling
   each the requirement ID.
3. When both have finished, run `harness-verify`. Fix what fails and run it
   again, until every check passes. If a test looks wrong, check it against
   the requirement before changing it; never weaken a test to make it pass.
4. Commit on `req/$ARGUMENTS`, then tell the user to run `/review $ARGUMENTS`.
