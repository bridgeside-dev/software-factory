# 002: Real objects and fakes over mocks

**Context.** To test a piece of code, what it works with can be the real
thing, a simple fake (a small working version, like an in-memory database) or
a mock (an object programmed to return answers and record calls).

**Decision.** Use the project's real code where you can, and a simple fake
where the real thing does I/O. Use mocks only at the edge of the system, for
things you can't run in a test (a third-party API), and then check results
rather than calls.

**Why.** Tests with real code and fakes check that the pieces really work
together; heavy mocking tests only that the code calls what the test expects,
and breaks whenever that changes.

**How it's checked.** By the `test-reviewer` and `conformance-reviewer` in
`/review`.
