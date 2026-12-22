# 001: Optional for "might not exist"

**Context.** The core decision is that expected outcomes are part of what a
function returns. In Java, the most common one is "not found".

**Decision.** A method that might find nothing returns `Optional<T>`, never
`null`. When the caller must choose between several outcomes, return a small
`sealed` interface with a `record` for each outcome, and `switch` over it.
Don't use `Optional` for fields or parameters.

```java
Optional<Customer> find(CustomerId id);
```

**Why.** The signature says the value may be missing, so the caller can't
forget to deal with it, and there's no `NullPointerException` waiting.

**How it's checked.** By the `conformance-reviewer` in `/review`.
