---
description: How code is organised, by feature, with business logic kept apart from frameworks and I/O.
applies-to: src/* lib/* app/*
---

# Architecture

How the production code is structured. The aim is code where each feature can
be found, understood and changed in one place, and where the business rules
can be tested without a database, network or framework.

## Decisions

- [001: Organise code by feature](decisions/001-organise-by-feature.md)
- [002: Keep business logic free of I/O and frameworks](decisions/002-business-logic-free-of-io.md)

## Patterns

- [Functional core, imperative shell](patterns/functional-core-imperative-shell.md)
