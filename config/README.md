# config

The Claude Code configuration bundled into the sandbox images: what Claude is told, the commands it has, and the hooks that hold it to the checks.

| File | Installed at | Purpose |
|------|--------------|---------|
| `managed-settings.json` | `/etc/claude-code/managed-settings.json` | Managed (policy) settings, which a repository can't override. Permission prompts are skipped because the container and firewall are the security boundary. Auto-update and non-essential traffic are disabled. Registers the hooks (below). |
| `CLAUDE.md`, `variants/<name>.md` | joined into `/etc/claude-code/CLAUDE.md` at startup | Guidance for every session, plus the variant's toolchain. |
| `skills/` | `/etc/claude-code/.claude/skills/` | The commands: `/plan`, `/build`, `/review`, `/ship` and `/verify` (below). |
| `agents/` | `/etc/claude-code/.claude/agents/` | The subagents `/build` uses: `implementer` and `test-author`. |
| `review/` | `/etc/harness/review/` | The reviewers' and judge's briefs for `/review`. |

## The development process

Each piece of work is a requirement with an ID, and its documents live in the repository:

```
docs/requirements/REQ-001.md   # what's needed and its acceptance criteria; written by people, protected
docs/plans/REQ-001.md          # how it will be built; written by /plan, approved by merging it into main
docs/reviews/REQ-001.md        # the latest /review report
docs/knowledge/                # design decisions and patterns, by topic (below)
```

| Command | What it does |
|---------|--------------|
| `/plan REQ-001` | Writes `docs/plans/REQ-001.md` (approach, changes, tests, out of scope, questions) on the branch `plan/REQ-001`. Merging that branch into `main` approves the plan. |
| `/build REQ-001` | A script checks the plan is approved and switches to `req/REQ-001` (refusing otherwise). Then an `implementer` writes the code and a `test-author` writes tests from the requirement (without reading the code), in parallel; then Claude runs `/verify` and fixes failures until the checks pass. |
| `/review REQ-001` | The review council (below) checks the work against the requirement and its approved plan, and writes `docs/reviews/REQ-001.md`: blocking issues to fix, and advisory suggestions. |
| `/ship REQ-001` | The final gate, a script rather than instructions to Claude: the plan must be approved, everything committed, and the checks and a **fresh** review must pass. Then it merges `req/REQ-001` into `main`; you push. |

The approved plan is the one on `main` (`origin/main` if the repository has a remote, which the sandbox can't push to), so changing it on a branch doesn't change what was approved. Only you can start these commands; Claude won't on its own (except `/verify`).

## The knowledge base

`docs/knowledge/` collects design decisions and patterns by topic, so work follows what's already been decided:

```
docs/knowledge/README.md                    # the index: one line per topic
docs/knowledge/<topic>/README.md            # description: and applies-to: front matter, then a summary
docs/knowledge/<topic>/decisions/*.md       # context, decision, why, how it's enforced
docs/knowledge/<topic>/patterns/*.md        # when to use it, with an example
docs/knowledge/<topic>/checks/*.sh          # optional: checks /verify runs
docs/knowledge/<topic>/pmd.xml              # optional (java): extra PMD rules
```

- **Progressive disclosure.** The index is added to Claude's instructions in every session. The first time Claude edits a file a topic's `applies-to` patterns cover, the edit is held back once and Claude is told to read that topic first.
- **Enforcement.** A topic's `checks/*.sh` run in `/verify` (as `topic: <topic>/<check>`) and its `pmd.xml` rules join PMD. Decisions no script can check are covered by the `conformance` reviewer in `/review`.
- **Growth and approval.** `/plan` proposes new decisions and patterns on its branch; merging the plan into `main` approves them. Only the version on `main` is used for disclosure and checks, so editing it on a branch changes nothing, and `/ship` refuses a build branch that changes `docs/knowledge/`.

## /verify

Runs the deterministic checks on the working tree (as `git add -A` would commit it: uncommitted and new files included, anything `.gitignore` excludes left out) in a fixed environment (`TZ=UTC`, `LANG=C.UTF-8`, `SOURCE_DATE_EPOCH`), one line per check:

| Check | Fails when |
|-------|------------|
| `secrets` | the change adds something that looks like a key, token or password |
| `protected-files` | the change touches protected files: build files, dependency pins, CI, `.harness/` or `docs/requirements/`. Only a human can approve these: review them, then start the session with `HARNESS_ALLOW_PROTECTED_CHANGES=1 ./harnessw` |
| `pinned-dependencies` (java) | the Gradle/Maven wrapper has no checksum, Gradle dependencies have no `gradle/verification-metadata.xml` or lock files, or Maven uses SNAPSHOTs or version ranges |
| `tests-not-weakened` (java) | the change removes `@Test`s or adds `@Disabled` / `@Ignore` |
| `static-analysis` (java) | PMD finds problems (bug-prone code, security, performance, complexity) in the Java files the change touches, or the change adds PMD suppressions |
| `build` | the build or tests fail. For java: `mvn verify` or `gradle check` (or `./mvnw` / `./gradlew`), no test retries, run twice: then again from clean with the network off, so a build that needs the network fails. A repository's `.harness/verify` replaces this; `base` has no default build |

"The change" is the working tree compared with where it left `origin/main` (or `main`). A repository can add to the checks but not weaken them: its PMD rules in `.harness/pmd/*.xml` apply on top of the harness's, and its checks in `.harness/checks/*.sh` run after the built-in ones (`repo: <name>`).

## /review

A council of reviewers reviews the change against the requirement (`docs/requirements/<ID>.md`) and its approved plan. Each is a separate Claude with a clean context (no session history or memory) in read-only plan mode, and one brief: **requirements** (gaps, partial or wrong implementations), **gold-plating** (anything not asked for, unneeded complexity), **tests** (untested behaviour, weak assertions) and **conformance** (going against the knowledge base). They run in parallel. A **judge** then checks every finding against the code, merges duplicates, drops what it can't confirm, and reports what's blocking and what's advisory, with a verdict. A repository can add reviewers as `.harness/review/*.md`.

## Hooks

Four hooks run in every session, and a repository can't turn them off (its own hooks in `.claude/settings.json` run too). The scripts are in [`sandbox/base/hooks/`](../sandbox/base/hooks).

| Hook | When | What it does |
|------|------|--------------|
| `read-topic.sh` | before Claude edits a file | The first edit of a file a knowledge topic covers is held back once, and Claude is told to read the topic. |
| `protect-files.sh` | before Claude edits a file | Blocks edits to protected files, unless the session was started with `HARNESS_ALLOW_PROTECTED_CHANGES=1`. Files changed by shell commands aren't seen here; the checks catch those. |
| `lint-edit.sh` | after Claude edits a file | Runs the variant's linter (java: PMD) on that file and shows Claude the findings. |
| `verify-before-stop.sh` | when Claude tries to finish | Runs `/verify`'s checks; if any fail, Claude has to keep working. Claude Code gives up after several attempts in a row. Skipped if nothing changed since the last pass. |

## Authentication

No credentials are stored in the image. `harnessw` passes `CLAUDE_CODE_OAUTH_TOKEN` or `ANTHROPIC_API_KEY` from the host environment into the container.
