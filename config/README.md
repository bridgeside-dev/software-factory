# config

The Claude Code configuration bundled into the sandbox images. It is kept deliberately basic for now.

| File | Installed at | Purpose |
|------|--------------|---------|
| `managed-settings.json` | `/etc/claude-code/managed-settings.json` | Managed (policy) settings. Code in the workspace can't override them. Permission prompts are skipped because the container and firewall are the security boundary. Auto-update and non-essential traffic are disabled. |
| `CLAUDE.md` | `/etc/harness/claude.d/00-base.md` | Guidance for every variant: where the workspace is, the firewall, no sudo. |
| `variants/<name>.md` | `/etc/harness/claude.d/50-<name>.md` | Extra guidance for a variant's toolchain. |

At startup the entrypoint joins `/etc/harness/claude.d/*.md` into the managed `/etc/claude-code/CLAUDE.md`.

## Authentication

No credentials are stored in the image. `harnessw` passes `CLAUDE_CODE_OAUTH_TOKEN` or `ANTHROPIC_API_KEY` from the host environment into the container.
