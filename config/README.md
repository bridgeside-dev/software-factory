# config

The Claude Code configuration bundled into the sandbox images: what Claude is told, the commands it has, and the hooks that hold it to the checks.

| File | Installed at | Purpose |
|------|--------------|---------|
| `managed-settings.json` | `/etc/claude-code/managed-settings.json` | Managed (policy) settings, which a repository can't override. Permission prompts are skipped because the container and firewall are the security boundary. Auto-update and non-essential traffic are disabled. Registers the hooks (below). |
| `CLAUDE.md`, `variants/<name>.md` | joined into `/etc/claude-code/CLAUDE.md` at startup | Guidance for every session, plus the variant's toolchain. |
| `skills/verify`, `skills/review` | `/etc/claude-code/.claude/skills/` | The `/verify` and `/review` commands (below). |
| `review/` | `/etc/harness/review/` | The reviewers' and judge's briefs for `/review`. |

## /verify

Runs the deterministic checks on the working tree (as `git add -A` would commit it: uncommitted and new files included, anything `.gitignore` excludes left out) in a fixed environment (`TZ=UTC`, `LANG=C.UTF-8`, `SOURCE_DATE_EPOCH`), one line per check:

| Check | Fails when |
|-------|------------|
| `secrets` | the change adds something that looks like a key, token or password |
| `protected-files` | the change touches protected files: build files, dependency pins, CI, `.harness/` or `requirements/`. Only a human can approve these: review them, then start the session with `HARNESS_ALLOW_PROTECTED_CHANGES=1 ./harnessw` |
| `pinned-dependencies` (java) | the Gradle/Maven wrapper has no checksum, Gradle dependencies have no `gradle/verification-metadata.xml` or lock files, or Maven uses SNAPSHOTs or version ranges |
| `tests-not-weakened` (java) | the change removes `@Test`s or adds `@Disabled` / `@Ignore` |
| `static-analysis` (java) | PMD finds problems (bug-prone code, security, performance, complexity) in the Java files the change touches, or the change adds PMD suppressions |
| `build` | the build or tests fail. For java: `mvn verify` or `gradle check` (or `./mvnw` / `./gradlew`), no test retries, run twice: then again from clean with the network off, so a build that needs the network fails. A repository's `.harness/verify` replaces this; `base` has no default build |

"The change" is the working tree compared with where it left `origin/main` (or `main`). A repository can add to the checks but not weaken them: its PMD rules in `.harness/pmd/*.xml` apply on top of the harness's, and its checks in `.harness/checks/*.sh` run after the built-in ones (`repo: <name>`).

## /review

A council of reviewers reviews the change against `requirements/`. Each is a separate Claude with a clean context (no session history or memory) in read-only plan mode, and one brief: **requirements** (gaps, partial or wrong implementations), **gold-plating** (anything not asked for, unneeded complexity) and **tests** (untested behaviour, weak assertions). They run in parallel. A **judge** then checks every finding against the code, merges duplicates, drops what it can't confirm, and reports what's blocking and what's advisory, with a verdict. A repository can add reviewers as `.harness/review/*.md`. Only you can start it; Claude won't on its own.

## Hooks

Three hooks run in every session, and a repository can't turn them off (its own hooks in `.claude/settings.json` run too). The scripts are in [`sandbox/base/hooks/`](../sandbox/base/hooks).

| Hook | When | What it does |
|------|------|--------------|
| `protect-files.sh` | before Claude edits a file | Blocks edits to protected files, unless the session was started with `HARNESS_ALLOW_PROTECTED_CHANGES=1`. Files changed by shell commands aren't seen here; the checks catch those. |
| `lint-edit.sh` | after Claude edits a file | Runs the variant's linter (java: PMD) on that file and shows Claude the findings. |
| `verify-before-stop.sh` | when Claude tries to finish | Runs `/verify`'s checks; if any fail, Claude has to keep working. Claude Code gives up after several attempts in a row. Skipped if nothing changed since the last pass. |

## Authentication

No credentials are stored in the image. `harnessw` passes `CLAUDE_CODE_OAUTH_TOKEN` or `ANTHROPIC_API_KEY` from the host environment into the container.
