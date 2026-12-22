# 001: Test behaviour, not implementation

**Context.** A test can check what code does (given this input, the result is
that) or how it does it (that a particular private function or collaborator
was called).

**Decision.** Test through the public interface, and check results and
visible effects. Don't test private functions, or check which internal calls
were made.

**Why.** Tests of behaviour keep passing when the code is restructured without
changing what it does, and fail when it really breaks. Tests of
implementation fail on every refactoring, and can pass while the behaviour is
wrong.

**How it's checked.** By the `test-reviewer` and `conformance-reviewer` in
`/review`.
