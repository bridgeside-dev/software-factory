# Functional core, imperative shell

**When to use it.** Whenever code both makes decisions and does I/O. Split it
in two: a **core** that makes the decisions from the data it's given, and a
thin **shell** that fetches the data, calls the core and acts on the result.

**Example** (in outline):

```
core:   refundAllowed(order, today) -> today is within 30 days of order.shippedOn

shell:  refund(orderId):
          order = database.find(orderId)
          if not refundAllowed(order, clock.today()): fail "refund not allowed"
          database.save(order marked refunded)
```

The core can be tested with plain values, no database or clock; the shell is
thin enough that a few integration tests cover it.
