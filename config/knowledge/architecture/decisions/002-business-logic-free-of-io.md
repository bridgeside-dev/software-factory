# 002: Keep business logic free of I/O and frameworks

**Context.** Business rules (what an order costs, whether a refund is allowed)
are the most important code and the code that changes most. Mixed with
database calls, HTTP, files, the clock or framework code, they're hard to test
and hard to read.

**Decision.** Business rules live in plain code that takes data in and gives
results back. It doesn't read or write databases, files or the network,
doesn't read the clock or random numbers directly (they're passed in), and
doesn't depend on the web or persistence framework. The code around it does
the I/O and calls it (see [functional core, imperative shell](../patterns/functional-core-imperative-shell.md)).

**Why.** The rules can be tested fast, without mocks, and give the same result
every time; and a framework or database can change without touching them.

**How it's checked.** By the `conformance-reviewer` in `/review`.
