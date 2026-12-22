# 002: Records for data

**Context.** Much of the code passes data around: orders, amounts, requests.
Java classes for data are mutable and verbose unless written carefully.

**Decision.** Use a `record` for a type that's just data, and check its values
in the record's constructor, so an instance is always valid (see the core
"validate at the boundary"). Don't add setters or mutable fields to data
types; return a changed copy instead.

```java
record Quantity(int value) {
    Quantity {
        if (value < 0) throw new IllegalArgumentException("quantity can't be negative: " + value);
    }
}
```

**Why.** Records are short, immutable, and compare by value, so data can be
shared without being changed underneath you.

**How it's checked.** By the `conformance-reviewer` in `/review`.
