# 001: Add a library only when it clearly earns its place

**Context.** A library can save a lot of work, or add a lot of weight for one
small function.

**Decision.**
- Use the language's standard library, and libraries the project already has,
  first.
- Add a library only when it replaces a substantial amount of code, or code
  that's easy to get wrong (cryptography, dates across time zones, parsing
  formats).
- Use one library per job: no second JSON or HTTP library alongside the
  first.
- Prefer widely used, actively maintained libraries.
- The plan says which library is being added and why.

**Why.** Fewer dependencies mean fewer updates, fewer conflicts between them,
less to audit, and a smaller target for attackers.

**How it's checked.** A person reviews every build-file change (they're
protected); the `scope-reviewer` and `conformance-reviewer` in `/review` flag
libraries the work doesn't need.
