---
description: What to test and how, so tests catch real problems.
applies-to: src/test/* test/* tests/* *_test.* *.test.* *Test.*
---

# Testing

How tests are written, so they catch real problems, keep working when the
code is improved, and show what the code is meant to do. (That tests pass,
aren't skipped or removed, don't depend on the network, and that each
acceptance criterion has one is checked by `/verify`; this topic is about
writing good ones.)

## Decisions

- [001: Test behaviour, not implementation](decisions/001-test-behaviour.md)
- [002: Real objects and fakes over mocks](decisions/002-fakes-over-mocks.md)
- [003: Test what the requirement implies](decisions/003-test-what-the-requirement-implies.md)

## Patterns

- [Arrange, act, assert](patterns/arrange-act-assert.md)
