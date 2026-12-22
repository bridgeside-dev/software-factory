---
name: verify
description: Run the software-factory checks (secrets, protected files, acceptance criteria, pinned dependencies, tests not weakened, static analysis, build and tests) on the working tree, and fix what fails.
---

Run `harness-verify` in /workspace and show its output.

For each check marked FAILED, explain the problem and fix it, then run
`harness-verify` again, until every check passes. A failing `protected-files`
check can only be resolved by the user: build files, CI, `.harness/` and
`docs/requirements/` are theirs to change.
