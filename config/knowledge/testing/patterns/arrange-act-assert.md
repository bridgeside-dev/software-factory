# Arrange, act, assert

**When to use it.** In every test. Lay it out in three parts, in this order:
set up what the test needs (arrange), do the one thing being tested (act),
then check the result (assert).

**Example** (in outline):

```
test "a refund is allowed within 30 days of shipping":
  order = an order shipped on 1 January        # arrange
  allowed = refundAllowed(order, 31 January)   # act
  check allowed is true                        # assert
```

One act per test keeps each test about one behaviour, so a failure points
straight at what broke.
