---
name: write-tests
description: Write or extend automated tests for new or changed code, following the repository's existing test framework and conventions. Use when adding tests, improving coverage or proving a bug fix.
argument-hint: "[code or behaviour to test]"
---

Write tests for: $ARGUMENTS

1. **Find the conventions.** Locate existing tests for nearby code. Use the same
   framework, directory layout, naming, fixtures and assertion style. Don't
   introduce a new test library.
2. **Choose the cases.** Cover the behaviour, not the implementation:
   - the main success path
   - edge cases (empty, boundary, large, unicode, null/missing values)
   - error handling and invalid input
   - for a bug fix, a regression test that reproduces the bug
3. **Write them.** Keep each test small, independent and deterministic: no
   real network (the sandbox firewall blocks most of it anyway), no sleeps, no
   dependence on test order, time zone or the current date. Use descriptive
   names that state the expected behaviour.
4. **Prove them.** Run the new tests and confirm they pass. For a bug fix,
   confirm the regression test fails without the fix. Then run the
   surrounding test suite to check nothing else broke.
5. **Report.** List the tests added and the command that runs them.
