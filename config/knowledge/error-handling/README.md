---
description: Where input is validated, when to signal failure, and what errors say.
applies-to: src/* lib/* app/*
---

# Error handling

How the code deals with bad input and things going wrong, so failures are
caught early, handled in one place, and easy to diagnose. (Slips like empty
error handlers are caught by the language's lint; this topic is about the
design.)

## Decisions

- [001: Validate at the boundary, trust inside](decisions/001-validate-at-the-boundary.md)
- [002: Expected outcomes are results, not errors](decisions/002-expected-outcomes-are-results.md)

## Patterns

- [Translate errors at the boundary](patterns/translate-errors-at-the-boundary.md)
