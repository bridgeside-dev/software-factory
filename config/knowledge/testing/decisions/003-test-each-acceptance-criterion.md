# 003: A test for each acceptance criterion

**Context.** Each requirement (`docs/requirements/<ID>.md`) lists acceptance
criteria: what must be true for it to be done.

**Decision.** Every acceptance criterion has at least one test that would
fail if the criterion weren't met, named so it's clear which criterion it
covers. Edge cases and failures the requirement implies get tests too.

**Why.** Passing tests then mean the requirement is met, not just that the
code runs.

**How it's checked.** By the `test-reviewer` and `requirements-reviewer` in
`/review`. For java, `/verify` also fails new tests that pass without the
change's code.
