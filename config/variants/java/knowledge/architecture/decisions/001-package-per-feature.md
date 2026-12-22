# 001: One package per feature, package-private by default

**Context.** The core decision is to organise code by feature. In Java, a
package is the unit of organisation, and the default (package-private)
visibility hides a class from other packages.

**Decision.** Each feature is a package (`com.example.orders`). Classes and
methods are package-private unless another feature needs them; only the
feature's entry points are `public`.

**Why.** The compiler then keeps one feature from reaching into another's
internals, and a feature's public surface is small and obvious.

**How it's checked.** By the `conformance-reviewer` in `/review`.
