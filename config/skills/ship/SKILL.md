---
name: ship
description: Final checks and a fresh review of a requirement's branch, then merge it into main.
argument-hint: <REQUIREMENT-ID>
disable-model-invocation: true
---

Run `harness-ship $ARGUMENTS` in /workspace and show its output. It runs the
checks and a fresh review, and only merges if both pass. If it refuses, explain
why; don't try to get around it. If it merges, tell the user to push `main`.
