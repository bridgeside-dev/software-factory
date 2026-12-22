---
name: plan
description: Plan how to implement a requirement (docs/requirements/<ID>.md), on a branch, for the user to approve by merging it into main.
argument-hint: <REQUIREMENT-ID>
disable-model-invocation: true
---

Plan requirement $ARGUMENTS.

1. Read `docs/requirements/$ARGUMENTS.md`. If it doesn't exist, stop and tell
   the user: requirements are theirs to write.
2. Switch to the branch `plan/$ARGUMENTS`, creating it from `main` if needed.
3. Study the code the requirement affects, and the knowledge base: read
   `docs/knowledge/README.md` and every topic that covers the code you'll
   change. The plan must follow their decisions and patterns.
4. Write `docs/plans/$ARGUMENTS.md` with:
   - **Approach**: how you'll meet the requirement, in a few sentences.
   - **Changes**: the files you'll add or change, and why.
   - **Tests**: the tests that will show each acceptance criterion is met.
   - **Out of scope**: anything you considered that the requirement doesn't ask for.
   - **Questions**: anything the requirement leaves unclear.
   Plan only what the requirement asks for; nothing more.
5. If the plan makes a design decision or uses a pattern worth keeping for
   future work, propose it in the knowledge base on the same branch: a
   decision in `docs/knowledge/<topic>/decisions/<NNN>-<slug>.md` (context,
   decision, why, and how it's enforced), or a pattern in
   `docs/knowledge/<topic>/patterns/<slug>.md` (when to use it, an example).
   For a new topic, add its `README.md` (with `description:` and `applies-to:`
   front matter) and a line in `docs/knowledge/README.md`. If a decision can be
   checked automatically, add `docs/knowledge/<topic>/checks/<name>.sh`.
6. Commit it all on `plan/$ARGUMENTS`. Tell the user to review the plan and
   any knowledge changes and, if they agree, merge `plan/$ARGUMENTS` into
   `main`: that approves them.
