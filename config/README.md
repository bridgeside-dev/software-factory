# config

This folder sets up Claude Code inside the sandbox: what it's told, which commands it has, the agents it hands work to, and the hooks that hold it to the checks. It's built into the sandbox images, so every repository gets the same setup.

Some Claude Code terms used here:

- **`CLAUDE.md`** is a file of instructions Claude reads at the start of every session.
- **Settings** control how Claude Code behaves. **Managed settings** are set by an organisation, or here by the harness, and a repository can't override them.
- **Commands** are what you type in a session, like `/plan REQ-001`. Each is defined in a **skill**: a short file of instructions Claude follows when the command is run.
- **Agents** (subagents) are separate Claude instances with their own instructions and their own fresh context, that Claude hands a specific job to. Several can work at the same time.
- **Hooks** are scripts Claude Code runs automatically at set moments, such as before Claude edits a file or when it's about to finish. A hook can block the action and tell Claude why, so it enforces rules Claude can't skip.

| File | Installed at | Purpose |
|------|--------------|---------|
| `agents/` | `/etc/claude-code/.claude/agents/` | An agent for each role in the process (see [Agents](#agents)). |
| `CLAUDE.md`, `variants/<name>/CLAUDE.md` | joined into `/etc/claude-code/CLAUDE.md` when the sandbox starts | Instructions for every session: how the sandbox works, the process, and the variant's tools. |
| `knowledge/`, `variants/<name>/knowledge/` | `/etc/harness/knowledge/core/`, `/etc/harness/knowledge/<name>/` | The knowledge base's core and language layers (see [The knowledge base](#the-knowledge-base)). |
| `managed-settings.json` | `/etc/claude-code/managed-settings.json` | The managed settings. Claude doesn't ask permission for each action, because the sandbox and firewall already contain what it can do. Automatic updates and non-essential network traffic are off. It also turns on the hooks (below). |
| `skills/` | `/etc/claude-code/.claude/skills/` | The commands `/build`, `/plan`, `/review`, `/ship` and `/verify`. |

## The development process

Each piece of work starts as a **requirement**: a short document, written by a person, saying what's needed and its **acceptance criteria** (the things that must be true for it to be done, written so they can be tested). Each requirement has an ID such as `REQ-001`, and is a file in the repository, `docs/requirements/REQ-001.md`:

```markdown
# REQ-001: Personalised greeting

Why it's needed, and any context.

## Acceptance criteria
- AC-1: greeting("Ada") returns "Hello, Ada!"
- AC-2: a blank name is rejected with an IllegalArgumentException
```

Each acceptance criterion is a list item that starts with its own ID (`AC-1`, `AC-2`, ...), so tests can say which criterion they cover. A test covering `AC-1` of `REQ-001` is tagged with `REQ-001-AC-1`: in a comment, or in Java with JUnit's `@Tag("REQ-001-AC-1")`. That makes every criterion traceable to its tests, and `/verify` checks that none is left without one.

Everything about a requirement lives in the repository, next to the code:

```
docs/knowledge/                # the repository's own design decisions and patterns (optional; see The knowledge base)
docs/plans/REQ-001.md          # how it will be built: written by /plan, approved by you
docs/requirements/REQ-001.md   # what's needed: written by you; Claude can't change it
docs/reviews/REQ-001.md        # the latest /review report
```

The work then goes through four commands. Each one works on its own git branch (a separate line of changes), and the `main` branch only gets what you've approved:

| Command | What it does | What you do |
|---------|--------------|-------------|
| `/plan REQ-001` | The `planner` agent writes the plan, `docs/plans/REQ-001.md` (approach, changes, tests, what's out of scope, open questions), on the branch `plan/REQ-001`. | Read the plan. If you agree, merge `plan/REQ-001` into `main`: that's what approves it. |
| `/build REQ-001` | A script checks the plan is approved and switches to the branch `req/REQ-001`; without an approved plan it refuses. Then the `developer` agent writes the code and the `tester` agent writes the tests, tagged with the acceptance criteria they cover, at the same time. The tester works from the requirement, not the code, so the tests check what was asked for rather than repeating what was written. Then Claude runs the checks (`/verify`) and fixes what fails, until they all pass. | Nothing, unless Claude needs a protected file changed. |
| `/review REQ-001` | A council of reviewer agents, each looking for one kind of problem, reviews the work, and a judge agent confirms their findings. The report goes to `docs/reviews/REQ-001.md`: blocking issues that must be fixed, and suggestions. | Decide which findings to act on, and ask Claude to fix them. |
| `/ship REQ-001` | The final gate. It's a script, so it can't be talked round: the plan must be approved, everything committed, and the checks and a **fresh** review must both pass. Then it merges `req/REQ-001` into `main`. | Push `main` (the sandbox can't). |

The approved plan is always the one on `main` (on `origin/main`, the copy on GitHub, when the repository has one, which the sandbox can't change), so changing the plan on a branch changes nothing. Only you can start these commands; Claude won't run them on its own, except `/verify`.

## Agents

Each role in the process is done by an agent, defined in [`agents/`](agents). They're built into the image, so every repository has them.

| Agent | Used by | What it does |
|-------|---------|--------------|
| `planner` | `/plan` | Plans how to meet the requirement, following the knowledge base, and proposes new decisions and patterns worth keeping. |
| `developer` | `/build` | Writes the code for the approved plan, and nothing the plan doesn't ask for. |
| `tester` | `/build` | Writes the tests from the requirement and the plan, without looking at the developer's code. |
| `requirements-reviewer` | `/review` | Checks that everything the requirement asks for is done, and done correctly. |
| `scope-reviewer` | `/review` | Checks that nothing was added that wasn't asked for ("gold-plating"), and that nothing is more complex than it needs to be. |
| `test-reviewer` | `/review` | Checks that everything is tested, with tests that would catch the code being wrong. |
| `conformance-reviewer` | `/review` | Checks that the change follows the knowledge base's decisions and patterns. |
| `review-judge` | `/review` | Checks each reviewer finding against the code, merges duplicates, drops what it can't confirm, and decides what's blocking. |

`/ship` has no agent: it's a script. More specific roles, such as a `performance-tester` or a `security-reviewer`, can be added the same way. A repository can add its own reviewers as `.claude/agents/<name>-reviewer.md`, written like the harness's: `/review` includes every agent whose name ends in `-reviewer`.

## The knowledge base

The knowledge base holds design decisions and the patterns code should follow, grouped by topic (for example "testing" or "error handling"), so new work follows what's already been decided. It holds only what needs judgement: anything a tool can check (PMD's rules, the `/verify` checks) is left to the tool.

It has three layers, from the most general to the most specific, and Claude uses all of them:

| Layer | Kept in | For | Topics so far |
|-------|---------|-----|---------------|
| core | [`knowledge/`](knowledge) here, built into every image | good practice in any language | architecture, dependencies, error-handling, testing |
| language | [`variants/<name>/knowledge/`](variants/java/knowledge) here, built into that variant's image | how the core applies in one language, with examples | java: architecture, error-handling, testing |
| repository | the repository's own `docs/knowledge/` (optional) | decisions specific to one project, such as "we use jOOQ for database access" | |

Core and language change with a harness release; the repository's layer changes with the project. A language topic with the same name as a core one adds to it (java's `error-handling` covers `Optional` and Java's exceptions), and a file can be covered by topics in several layers.

A topic is a folder:

```
<topic>/checks/*.sh          # optional: scripts that check a decision is followed
<topic>/decisions/*.md       # one decision each: the context, the decision, why, and how it's checked
<topic>/patterns/*.md        # one pattern each: when to use it, with an example
<topic>/pmd.xml              # optional (java): extra PMD rules (see /verify)
<topic>/README.md            # the topic's summary, and the files it covers
```

A topic's `README.md` starts with two lines saying what it's about and which files it covers, as path patterns:

```
---
description: How we store and query data.
applies-to: src/main/java/**/persistence/** src/main/resources/db/**
---
```

- **Claude reads only what's relevant.** Reading the whole knowledge base every time would be slow and costly, so it's shown in stages (sometimes called "progressive disclosure"). Every session starts with just a list of the topics, one line each, made from their `description`. The first time Claude edits a file a topic covers, a hook holds the edit back and tells Claude to read that topic first. The decisions and patterns themselves are read when needed.
- **Decisions are enforced.** A topic's `checks/*.sh` run as part of `/verify`, and its `pmd.xml` rules are added to PMD's. Decisions a script can't check are covered by the `conformance-reviewer` in `/review`.
- **A repository's layer grows with the project, and you approve what goes in.** When `/plan` makes a decision worth keeping, it proposes it in `docs/knowledge/` on its branch; merging the plan into `main` approves it. Only the version on `main` counts, and `/ship` refuses a build branch that changes `docs/knowledge/`, so nothing gets in without your review.

## /verify

`/verify` runs the **checks**: automatic tests of the work that are deterministic, meaning the same code always gets the same result, so they can be trusted without judgement. They run on the working tree as it would be committed (new and changed files included, anything `.gitignore` excludes left out), with the same settings on every machine (time zone, language and timestamps). Each check prints `ok` or `FAILED`, with the reason:

| Check | Fails when |
|-------|------------|
| `secrets` | the change adds something that looks like a password, key or token. Found with [gitleaks](https://github.com/gitleaks/gitleaks). |
| `protected-files` | the change touches a protected file: build files, dependency pins, CI, `.harness/` or `docs/requirements/`. These are where checks could be weakened or requirements changed, so only a person may change them: review the change, then start the session with `HARNESS_ALLOW_PROTECTED_CHANGES=1 ./harnessw`. |
| `acceptance-criteria` | on a requirement's branch (`req/REQ-001`), an acceptance criterion in its requirement has no ID, or nothing outside `docs/` (a test) is tagged with it (`REQ-001-AC-1`). |
| `pinned-dependencies` (java) | the project's dependencies, or its Gradle/Maven wrapper, aren't pinned to exact versions with checksums, so the same code could build differently on another day. |
| `tests-not-weakened` (java) | the change removes tests (`@Test`) or skips them (`@Disabled`, `@Ignore`). |
| `static-analysis` (java) | [PMD](https://pmd.github.io), a tool that reads Java code looking for common problems (likely bugs, security holes, slow code, code that's too complex), finds one in a file the change touches, or the change hides a PMD finding instead of fixing it. |
| `new-tests-fail-on-main` (java) | a test the change adds passes without the change's code. A test that passes either way can't be testing the change. When the change adds tests (`@Test`) and changes code under `src/main/`, this check takes the code as it is on `main`, puts the change's test files on top, and runs the tests there, in a temporary copy: every new test must fail, and one that doesn't compile counts as failing. Tests the change only modifies aren't checked, and neither is a change to tests alone, which can test behaviour that already exists. |
| `mutation-testing` (java) | the tests wouldn't notice enough bugs in the code the change touches. **Mutation testing** checks the tests themselves: [PIT](https://pitest.org) puts small deliberate bugs, called **mutants**, into the production classes the change touches (it flips a comparison, removes a call, changes a return value), one at a time, and runs the tests against each. A test should fail; if none does, the mutant **survives**. The check fails if fewer than 80% of the mutants make a test fail, and lists the survivors (class, line and what was changed), so tests can be added for them. Not 100%, because some mutants don't change what the code does, and no test can catch those. |
| `build` | the project doesn't build or its tests fail. For java it runs `mvn verify` or `gradle check` (or the project's `./mvnw` / `./gradlew`) with no retries for failing tests, and then runs it again from scratch with the internet cut off, so tests that secretly depend on the network fail too. A repository's `.harness/verify` replaces this; `base` has no default build. |

"The change" means everything that differs from where the branch left `main`. A repository can add checks but can't weaken the built-in ones: its PMD rules in `.harness/pmd/*.xml` are applied on top of the harness's, and its scripts in `.harness/checks/*.sh` run after the built-in checks (shown as `repo: <name>`).

## /review

`/review` gets a second opinion from agents that weren't involved in the work. Each reviewer agent (see [Agents](#agents)) starts with a clean context, knowing nothing of how the work was done, can read but not change anything, and looks for one kind of problem against the requirement and its approved plan. They all work at the same time. The `review-judge` then checks every finding against the code itself, merges duplicates, drops anything it can't confirm, and decides what's **blocking** (must be fixed before `/ship`) and what's **advisory** (a suggestion), ending with a verdict: pass or fail.

## Hooks

The harness's hooks run in every session, and a repository can't turn them off; a repository's own hooks in `.claude/settings.json` run as well. The scripts are in [`sandbox/base/hooks/`](../sandbox/base/hooks).

| Hook | When | What it does |
|------|------|--------------|
| `lint-edit.sh` | after Claude edits a file | Runs the variant's code checker (java: PMD) on that file and shows Claude what it finds, straight away. |
| `protect-files.sh` | before Claude edits a file | Blocks edits to protected files (see `/verify`), unless the session was started with `HARNESS_ALLOW_PROTECTED_CHANGES=1`. A file changed some other way, by a shell command, isn't seen here, but the `protected-files` check catches it. |
| `read-topic.sh` | before Claude edits a file | The first edit of a file a knowledge topic covers is held back once, and Claude is told to read the topic first. |
| `verify-before-stop.sh` | when Claude is about to finish | Runs the `/verify` checks; if any fail, Claude has to keep working until they pass. Claude Code gives up after several attempts in a row. It's skipped if no files have changed since the checks last passed. |

## Authentication

Claude needs to be logged in to work. No credentials are stored in the image: `harnessw` passes `CLAUDE_CODE_OAUTH_TOKEN` (for a Claude subscription) or `ANTHROPIC_API_KEY` (for pay-as-you-go API usage) from your environment into the sandbox when it starts.
