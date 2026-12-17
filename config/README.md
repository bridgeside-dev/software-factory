# config

The Claude Code configuration bundled into the sandbox images. It is kept deliberately basic for now.

| File | Installed at | Purpose |
|------|--------------|---------|
| `managed-settings.json` | `/etc/claude-code/managed-settings.json` | Managed (policy) settings. Code in the workspace can't override them. Permission prompts are skipped because the container and firewall are the security boundary. Auto-update and non-essential traffic are disabled. Registers the harness's hooks (below). |
| `CLAUDE.md` | `/etc/harness/claude.d/00-base.md` | Guidance for every variant: where the workspace is, the firewall, no sudo. |
| `variants/<name>.md` | `/etc/harness/claude.d/50-<name>.md` | Extra guidance for a variant's toolchain. |

At startup the entrypoint joins `/etc/harness/claude.d/*.md` into the managed `/etc/claude-code/CLAUDE.md`.

## Hooks

The managed settings run three hooks during a Claude session, which a repository can't turn off (its own hooks in `.claude/settings.json` run too). The scripts are in [`sandbox/base/hooks/`](../sandbox/base/hooks).

| Hook | When | What it does |
|------|------|--------------|
| `protect-files.sh` | before Claude edits a file | Blocks edits to build files, dependency pins, CI and the repository's own checks. Start the session with `HARNESS_ALLOW_BUILD_CHANGES=1 ./harnessw` to allow them. Files changed by shell commands aren't seen here; `./harnessw verify` catches those. |
| `lint-edit.sh` | after Claude edits a file | Runs the variant's linter (java: PMD) on that file and shows Claude the findings straight away. |
| `verify-before-stop.sh` | when Claude tries to finish | Runs the `./harnessw verify` checks on the working tree; if any fail, Claude has to keep working. Claude Code gives up after several attempts in a row. Skipped if nothing changed since the last pass. |

## Authentication

No credentials are stored in the image. `harnessw` passes `CLAUDE_CODE_OAUTH_TOKEN` or `ANTHROPIC_API_KEY` from the host environment into the container.
