# Translate errors at the boundary

**When to use it.** Where your code calls something outside it (a database, an
HTTP API, the file system) whose errors mean nothing to the rest of your code.
Catch them there, and raise an error in your own terms instead, with the
details needed to diagnose it, keeping the original as its cause.

**Example** (in outline):

```
charge(payment):
  try: return paymentApi.post("/charges", payment)
  on network error e:
    fail PaymentFailed("charging " + payment.amount + " for order " + payment.orderId + " failed", cause: e)
```

Callers deal with `PaymentFailed`, a failure they understand, instead of a
network error from a library they shouldn't need to know about.
