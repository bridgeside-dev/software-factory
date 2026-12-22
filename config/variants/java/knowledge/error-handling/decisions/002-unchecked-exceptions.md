# 002: Unchecked exceptions, translated at the boundary

**Context.** Java has checked exceptions (which every caller must declare or
catch) and unchecked ones (subclasses of `RuntimeException`).

**Decision.** The project's own exceptions are unchecked, and named for what
went wrong (`PaymentFailedException`). Checked exceptions from libraries
(`IOException`, `SQLException`) are caught where the library is called and
rethrown as the project's own, with the original as the cause:

```java
try {
    return client.post("/charges", payment);
} catch (IOException e) {
    throw new PaymentFailedException("charging " + payment.amount() + " for order " + payment.orderId() + " failed", e);
}
```

**Why.** Failures the caller can't handle don't clutter every method
signature, and callers see errors in the project's terms, with the cause kept
for diagnosis.

**How it's checked.** By the `conformance-reviewer` in `/review`.
