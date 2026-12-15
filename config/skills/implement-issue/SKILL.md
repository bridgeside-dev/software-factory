---
name: implement-issue
description: Implement a feature, bug fix or issue end to end - understand, plan, implement, test, review and summarise. Use when asked to implement an issue, ticket or change request in the repository.
argument-hint: "[issue text, number or description]"
---

Implement the requested change: $ARGUMENTS

Work through these steps in order. Don't skip any.

1. **Understand.** Restate the goal and the acceptance criteria in a sentence or
   two. Read the code the change touches and the repository's own guidance
   (`CLAUDE.md`, `README`, `CONTRIBUTING`). Find how the project builds and
   tests itself. If the request is ambiguous in a way that changes the design,
   say what you assumed.
2. **Plan.** List the files you expect to change and the tests that will prove
   the change works. Prefer the smallest change that fully solves the problem
   and follows existing patterns in the codebase.
3. **Implement.** Make the change. Match the surrounding style. Don't refactor
   unrelated code or add dependencies unless the task needs them.
4. **Test.** Add or update tests that fail without the change and pass with it
   (use the `write-tests` skill). Run the relevant tests, then the full build
   or test suite if it is reasonably fast. Fix failures before going on.
5. **Review.** Ask the `code-reviewer` subagent to review the diff. Fix every
   real problem it reports; ignore style nits that contradict the codebase.
6. **Summarise.** Finish with a short summary: what changed and why, the files
   touched, how it was tested (commands and results), and anything left
   undone, assumed or needing a human decision.

If `.harness/check` exists, it runs automatically when you finish and you
won't be able to stop until it passes, so run it yourself before step 6.
