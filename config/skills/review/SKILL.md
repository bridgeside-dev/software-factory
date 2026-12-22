---
name: review
description: A council of independent reviewers, each with a clean context, reviews a requirement's implementation, and a judge confirms their findings. Takes a few minutes.
argument-hint: <REQUIREMENT-ID>
disable-model-invocation: true
---

Run `harness-review $ARGUMENTS` in /workspace. It takes a few minutes.

Save the judge's report, exactly as it is, to `docs/reviews/$ARGUMENTS.md`,
commit it, and show it. Then list the blocking findings, which must be fixed
before `/ship`, and the advisory ones, and ask the user which to address.
