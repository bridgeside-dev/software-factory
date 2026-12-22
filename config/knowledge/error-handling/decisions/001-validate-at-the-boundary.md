# 001: Validate at the boundary, trust inside

**Context.** Data comes in from outside (HTTP requests, files, messages,
configuration, users). If every function checks its inputs "just in case", the
same checks are repeated everywhere and the real rules get lost.

**Decision.** Check outside data once, where it enters, and turn it into types
that can only hold valid values (a quantity that can't be negative, an email
address that's been parsed). Code inside then trusts its inputs and doesn't
re-check them.

**Why.** Each rule is written once, in an obvious place; invalid data is
rejected with a clear message before it does damage; and the rest of the code
is shorter and easier to read.

**How it's checked.** By the `conformance-reviewer` in `/review`.
