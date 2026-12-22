---
description: When to add a third-party library, and which.
applies-to: pom.xml */pom.xml *.gradle *.gradle.kts gradle/libs.versions.toml package.json */package.json Cargo.toml go.mod pyproject.toml requirements*.txt
---

# Dependencies

Each library a project depends on brings code you didn't write, updates to
keep up with, and possible security problems. (That dependencies are pinned to
exact versions is checked automatically by `/verify`; this topic is about
whether to add one at all.) Build files are protected, so a person makes these
changes; `/plan` should say which library it needs and why.

## Decisions

- [001: Add a library only when it clearly earns its place](decisions/001-add-libraries-sparingly.md)
