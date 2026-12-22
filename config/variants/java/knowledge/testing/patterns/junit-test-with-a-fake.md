# A JUnit 5 test, with a fake

**When to use it.** For a test of code that depends on something doing I/O,
such as a repository. Write a small in-memory implementation of its interface
(a fake) in the test sources, and lay the test out as arrange, act, assert.
Name the test for the behaviour, in words.

**Example.**

```java
class RefundServiceTest {
    @Test
    void refundIsAllowedWithin30DaysOfShipping() {
        // Arrange
        var orders = new InMemoryOrders();
        orders.save(anOrder(ORDER_ID).shippedOn(LocalDate.of(2026, 1, 1)));
        var service = new RefundService(orders, clockAt(LocalDate.of(2026, 1, 31)));

        // Act
        service.refund(ORDER_ID);

        // Assert
        assertTrue(orders.find(ORDER_ID).orElseThrow().isRefunded());
    }
}
```

For a failure, use `assertThrows` and check the exception's message, so the
test fails if it's thrown for the wrong reason.
