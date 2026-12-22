# 001: Organise code by feature

**Context.** Code can be grouped by technical layer (all controllers in one
place, all database access in another) or by feature (everything about orders
in one place, everything about invoices in another).

**Decision.** Group by feature: `orders/`, `invoices/`. Inside a feature, split
further only when it grows large. Shared code goes in a module named for what
it does (`money/`), never `util` or `common`.

**Why.** A change to a feature then touches one place instead of every layer,
related code is easy to find, and a feature can keep its internals private
from the rest of the code.

**How it's checked.** By the `conformance-reviewer` in `/review`: whether code
belongs to a feature is a judgement no tool makes.
