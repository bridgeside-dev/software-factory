# 003: Test what the requirement implies

**Context.** Each requirement (`docs/requirements/<ID>.md`) lists acceptance
criteria: what must be true for it to be done. `/verify` checks that each one
has a test tagged with its ID, but not what the test checks.

**Decision.** A criterion's test would fail if the criterion weren't met. The
edge cases and failures the requirement implies, but doesn't list, get tests
too.

**Why.** Passing tests then mean the requirement is met, not just that the
code runs.

**How it's checked.** By the `test-reviewer` in `/review`. For java, `/verify`
also fails new tests that pass without the change's code.
