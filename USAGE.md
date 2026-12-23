# Using software-factory

software-factory runs [Claude Code](https://code.claude.com), an AI coding agent, on your repository inside a **sandbox**: a container that can only see your repository and reach a few websites. Claude works through a fixed process (plan, build, review, ship) and has to pass automatic checks. You decide what gets built and what gets merged.

## What you need

- [Docker Desktop](https://www.docker.com/products/docker-desktop/), running.
- A Claude subscription or an Anthropic API key.
- git, and a repository to work on. Java projects need a Maven or Gradle build.
- Optional: the GitHub CLI `gh` (logged in) or `cosign` 2.5+, so the installer can check the sandbox is genuine.

## Install

From your repository:

```sh
curl -fsSL https://raw.githubusercontent.com/bridgeside-dev/software-factory/main/installer/install.sh | sh -s -- --variant java
git add -A && git commit -m "Add software-factory"
```

The **variant** is the kind of project: `java`, or `base` for no language tools. This adds `harnessw`, the script you run it with, and a `.harness/` folder. For java it also adds the checksums your build needs to pass the checks. Commit them all, so everyone uses the same version.

## Log in

Claude needs one of these set in your shell:

```sh
export CLAUDE_CODE_OAUTH_TOKEN=...   # Claude subscription: create it with `claude setup-token`
export ANTHROPIC_API_KEY=...         # or an API key (pay as you go)
```

## Start

```sh
./harnessw
```

This opens a Claude session in the sandbox. When you leave, it prints the command to pick the same session up again (`./harnessw --resume <id>`).

## How to work

Each piece of work starts with a **requirement** that you write: what's needed and how you'll know it's done. Save it as `docs/requirements/REQ-001.md` and commit it to `main`:

```markdown
# REQ-001: Personalised greeting

Greet a person by name.

## Acceptance criteria
- AC-1: greeting("Ada") returns "Hello, Ada!"
- AC-2: a blank name is rejected with an IllegalArgumentException
```

Every acceptance criterion needs an ID (`AC-1`, `AC-2`...). Then, in the session:

| Command | What happens | What you do |
|---------|--------------|-------------|
| `/plan REQ-001` | Claude writes a plan on the branch `plan/REQ-001`. | Read it. If you agree, merge it into `main`: that approves it. |
| `/build REQ-001` | Claude writes the code and tests on the branch `req/REQ-001`, until the checks pass. | Wait. |
| `/review REQ-001` | Independent reviewers check the work against the requirement. The report is saved in `docs/reviews/`. | Ask Claude to fix what matters. |
| `/ship REQ-001` | A final check, then the branch is merged into `main`. | Push `main` (Claude can't). |

`/verify` runs the checks at any time. Claude also runs them before it finishes.

## The checks

The work has to pass these:

- **Secrets:** no passwords, keys or tokens are added.
- **Protected files:** Claude hasn't changed files only people should change (below).
- **Acceptance criteria:** every criterion has a test, tagged with its ID (for example `@Tag("REQ-001-AC-1")`).
- **Pinned dependencies** (java): every dependency is at an exact version, with a checksum.
- **Tests not weakened** (java): no tests removed or skipped.
- **Code analysis** (java): [PMD](https://pmd.github.io) finds no problems in the changed files.
- **New tests fail without the change** (java), so they really test it.
- **Mutation testing** (java): the tests catch at least 80% of small deliberate bugs put into the changed code.
- **Build:** the project builds and its tests pass, also with the internet cut off.

## Security

- Claude sees only your repository: not your other files, passwords or SSH keys.
- It can reach only Claude's servers and the places your build downloads from. To allow another website, add it to `.harness/allowed-domains.txt`, one per line (`*.example.com` allows its subdomains).
- It has no git login, so it can't push. You review and push.
- It can't change protected files: CI, `.harness/`, `docs/requirements/`, build files and dependency pins. To let it, start the session with `HARNESS_ALLOW_PROTECTED_CHANGES=1 ./harnessw`.
- The sandbox version is pinned, so it doesn't change unless you change it, and the installer checks it was built by this project.

## Commands

| Command | What it does |
|---------|--------------|
| `./harnessw` | Starts a Claude session. Options after it go to Claude. |
| `./harnessw doctor` | Checks the sandbox works. |
| `./harnessw pin [VERSION]` | Changes the sandbox version (default: the latest). Commit the result. |
| `./harnessw prune` | Deletes other sandbox versions from your machine, to free space. |
| `./harnessw uninstall` | Removes the harness from the repository. Commit the result. |
| `./harnessw version` | Shows the version in use. |

## Settings

In `.harness/wrapper.properties` you can limit what the sandbox uses, for example `cpus=4` and `memory=8g`.

## Design decisions (optional)

To make Claude follow your project's own decisions (for example "we use jOOQ for database access"), add them to `docs/knowledge/`. See [the knowledge base](config/README.md#the-knowledge-base) for the format. `/plan` can propose new ones; merging the plan approves them.

## Upgrade

```sh
./harnessw pin            # or a version: ./harnessw pin 0.5.2
git add -A && git commit -m "Upgrade software-factory"
```

## Uninstall

```sh
./harnessw uninstall
git add -A && git commit -m "Remove software-factory"
```

Your `docs/` folder (requirements, plans, reviews) is left alone.

## If something goes wrong

- **The session doesn't start:** check Docker Desktop is running, then run `./harnessw doctor`.
- **"set CLAUDE_CODE_OAUTH_TOKEN ... or ANTHROPIC_API_KEY":** set `CLAUDE_CODE_OAUTH_TOKEN` or `ANTHROPIC_API_KEY` (see [Log in](#log-in)).
- **A download is blocked:** add the website to `.harness/allowed-domains.txt`.
- **A check fails on a protected file:** look at the change yourself; if it's right, start the session with `HARNESS_ALLOW_PROTECTED_CHANGES=1 ./harnessw`.
