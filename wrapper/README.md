# wrapper

`harnessw` is the script installed into, and committed to, each target repository. It works like `mvnw`: the repository pins which sandbox it uses, and everyone who runs it gets exactly that sandbox.

The installer creates these files in the target repository:

```
target-repo/
├── harnessw
└── .harness/
    ├── wrapper.properties     # image, variant, version, digest (the pin)
    ├── allowed-domains.txt    # extra firewall domains for this repository
    └── check                  # optional quality gate run before Claude finishes
```

The repository can also carry standard Claude Code project configuration (`CLAUDE.md`, `.claude/settings.json`, `.claude/skills/`, `.claude/agents/`, `.mcp.json`). See [config](../config/README.md#repository-level-configuration).

```properties
image=ghcr.io/bridgeside-dev/software-factory
variant=java
version=2026.12.15-42
digest=sha256:…
```

## Usage

| Command | What it does |
|---------|--------------|
| `./harnessw [args]` | Runs `claude [args]` in the sandbox. Use `./harnessw -- [args]` if an argument clashes with a harnessw command. |
| `./harnessw shell [cmd]` | Opens bash, or runs a command, in the sandbox |
| `./harnessw task [options] PROMPT` | Runs Claude headless on a new branch and commits the result. With `--push` / `--pr`, it also pushes the branch and opens a PR. See [Headless tasks](#headless-tasks-issue--pr). |
| `./harnessw version` | Shows the pinned variant, version, Claude Code version and image |
| `./harnessw doctor` | Checks the setup: pin file, API key, Docker daemon, image digest and variant, image signature (provenance), that the sandbox starts with its firewall verified, and whether an upgrade is available. Exits non-zero if any check fails. |
| `./harnessw upgrade [--version V] [--variant N] [--with-github-workflow]` | Re-runs the installer to pin a new version or variant. An installed issue workflow is updated too. |

`ANTHROPIC_API_KEY` must be set in your environment.

## Digest verification

The image is always run as `image/variant@sha256:…`, never by tag. Docker checks pulled content against the digest. `harnessw` also confirms that the local image's recorded digest and its `dev.harness.variant` label match the pin.

The pinned digest's build provenance (a Sigstore-signed attestation from `publish-sandbox.yml`) is verified when the pin is written (install/upgrade), using a logged-in `gh` or else `cosign` 2.5 or later (see [installer](../installer/README.md#signature-verification)). `./harnessw doctor` checks it again and reports `ok` when it verifies, `warn` when neither verifier is available, and `FAIL` when verification fails. With `HARNESS_REQUIRE_SIGNATURE=1`, upgrade and doctor fail when the provenance can't be checked.

## What it passes to `docker run`

- The repository root mounted at `/workspace`.
- A named volume, `harness-cache-<variant>`, mounted at `/cache` for dependency caches.
- A per-repository named volume, `harness-claude-<repo>-<hash>`, mounted at `/home/agent/.claude`. It holds Claude's sessions and history, so `./harnessw --resume <id>` and `./harnessw --continue` work across runs. When an interactive session ends, the resume command printed is the `harnessw` one. `./harnessw version` shows the volume name; delete it with `docker volume rm` to start fresh.
- `NET_ADMIN` and `NET_RAW`, used only by the entrypoint to set up the firewall. The agent process has no capabilities.
- `ANTHROPIC_API_KEY`, and your git name and email so commits are attributed to you.
- On Linux, your uid/gid so files written in the container are owned by you.

## Headless tasks (issue -> PR)

```sh
./harnessw task "Add input validation to the signup form"     # commit on a new local branch
./harnessw task --pr -f prompt.md --pr-body-file body.md      # also push it and open a PR
```

1. Requires a clean working tree. Creates the branch (default `harness/<slug>-<timestamp>`, or `--branch`) in a temporary `git worktree`, so your checkout is untouched.
2. Runs `claude -p` in the sandbox, with the worktree mounted at `/workspace` and the prompt on stdin.
3. On the host, commits everything in the worktree as one commit, then prints a summary. Hooks are disabled for this commit.
4. With `--push` or `--pr`: pushes only that branch, then runs `gh pr create`. It refuses to push the remote's default branch, `main` or `master`. If it can't work out the default branch, it doesn't push.

Exit status is 0 when a commit was made and 3 when Claude changed nothing (the branch is then deleted). If Claude fails, its changes are still committed locally, nothing is pushed, and Claude's exit status is returned. Run `./harnessw task --help` for every option.

**No git credentials in the sandbox.** The sandbox doesn't see the repository's `.git`. A read-only file hides the worktree's `.git` and points git at a throwaway git dir. That git dir reads the repository's objects through a read-only mount. Claude can use `git status/diff/log` and can commit, but its commits are thrown away (their changes are kept). Nothing the agent writes to a git dir is ever used by git on the host. Pushing and opening the PR use the host's own credentials.

### GitHub workflow

`installer/install.sh --with-github-workflow` installs `.github/workflows/harness-issue.yml` from [`github/harness-issue.yml`](github/harness-issue.yml). When an issue is labelled `harness`, the workflow runs `./harnessw task --pr` on `ubuntu-latest`. The issue is the prompt, and the PR closes the issue. If the run fails, it comments on the issue. Either way it removes the label, so adding the label again starts a new run.

- Needs an `ANTHROPIC_API_KEY` secret and the repository setting *Allow GitHub Actions to create and approve pull requests*.
- Issue text only reaches the script through environment variables, never `${{ }}` in `run:`. Checkout keeps no credentials. `GITHUB_TOKEN` (contents, pull-requests, issues: write) is used on the runner, by gh, only for the push and PR.
- Anyone who can open an issue can write the prompt. Only people allowed to add labels can start a run, so read the issue before you label it.
- PRs opened with `GITHUB_TOKEN` don't trigger other workflows. Close and reopen the PR, or push to it, to run CI.
- `GITHUB_TOKEN` can't push changes to `.github/workflows/`, so a run whose change edits a workflow fails at the push.

This file is copied into the image at build time (`/opt/harness/wrapper/harnessw`). The workflow template is copied to `/opt/harness/wrapper/github/`. The installer extracts both from the pinned image, so the wrapper and workflow versions always match the sandbox version.
