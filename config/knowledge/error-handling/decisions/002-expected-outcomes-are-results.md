# 002: Expected outcomes are results, not errors

**Context.** Some outcomes are a normal part of the job (a customer isn't
found, a discount code has expired); others mean something went wrong (the
database is down, a bug broke an invariant).

**Decision.** Expected outcomes are part of what a function returns, so its
signature shows them and the caller has to deal with them. Errors (exceptions,
or the language's equivalent) are for failures the caller can't reasonably
handle where it is.

**Why.** Callers handle each outcome where they should, and errors stay
meaningful: when one is raised, something really went wrong.

**How it's checked.** By the `conformance-reviewer` in `/review`.
