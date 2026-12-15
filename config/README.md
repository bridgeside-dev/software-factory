# config

The Claude Code configuration bundled into the sandbox images.

| File | Installed at | Purpose |
|------|--------------|---------|
| `managed-settings.json` | `/etc/claude-code/managed-settings.json` | Managed (policy) settings. Permission prompts are skipped because the container and firewall are the security boundary. Auto-update and non-essential traffic are disabled. Project `.mcp.json` servers are approved. Registers the `.harness/check` Stop hook. |
| `CLAUDE.md` | `/etc/harness/claude.d/00-base.md` | Guidance for every variant: where the workspace is, the firewall, no sudo. |
| `variants/<name>.md` | `/etc/harness/claude.d/50-<name>.md` | Extra guidance for a variant's toolchain. |
| `skills/<name>/SKILL.md` | `/etc/claude-code/.claude/skills/` | Factory skills: `implement-issue` (understand, plan, implement, test, review, summarise) and `write-tests`. |
| `agents/<name>.md` | `/etc/claude-code/.claude/agents/` | Factory subagents: `code-reviewer`, which reviews the diff before work is reported as done. |
| `hooks/stop-check.sh` | `/usr/local/lib/harness/hooks/` | The Stop hook that runs `.harness/check`. |

At startup the entrypoint joins `/etc/harness/claude.d/*.md` into the managed `/etc/claude-code/CLAUDE.md`.

Skills and subagents live in the managed settings directory (`/etc/claude-code/` on Linux), which Claude Code reads for every user. They aren't copied into `~/.claude`, so they work whatever is mounted there. Keep them language-agnostic; toolchain guidance belongs in `variants/<name>.md`.

## Repository-level configuration

Claude runs in `/workspace`, so a target repository can use standard Claude Code project configuration:

| In the repository | Effect |
|-------------------|--------|
| `CLAUDE.md`, `.claude/CLAUDE.md` | Project instructions, loaded in addition to the managed `CLAUDE.md`. |
| `.claude/settings.json` | Project settings: permission rules, hooks, `env`, and so on. |
| `.claude/skills/<name>/SKILL.md` | Project skills. |
| `.claude/agents/<name>.md` | Project subagents. |
| `.mcp.json` | Project MCP servers. These are approved automatically (`enableAllProjectMcpServers`). |

Precedence:

- **Settings.** Managed settings win over project, local and user settings for any key they set, so a repository can't change the permission mode or remove the Stop hook. List settings such as `permissions.allow` and `hooks` are merged, so project hooks run alongside the managed one.
- **Skills.** On a name clash the managed skill wins over personal and project skills. To customise a factory skill, give yours a different name, such as `implement-issue-acme`.
- **Subagents.** On a name clash the managed subagent wins over project and user subagents. Again, use a different name.

MCP servers run inside the sandbox and are subject to the egress firewall. A remote (`http`/`sse`) server's host, or any host a local `stdio` server calls, must be listed in `.harness/allowed-domains.txt`. Local servers must be launchable with tools that are already in the image.

## Quality gate: `.harness/check`

When Claude tries to finish a turn, the Stop hook looks for `.harness/check` at the repository root:

- **Absent, or only comments and blank lines:** nothing happens.
- **Executable:** it's run directly, so it can be a script in any language with a shebang.
- **Not executable:** it's run with `bash`, so a single command line such as `./mvnw -q verify` works.

The check runs from the repository root. If it exits non-zero, Claude is blocked from stopping and sees the last 80 lines of output, so it can fix the problem. After 3 consecutive failures in a session, Claude is allowed to stop and a warning is shown. The check is killed after 900 seconds. Override these limits with `HARNESS_CHECK_MAX_ATTEMPTS` and `HARNESS_CHECK_TIMEOUT`.

Keep the check fast and deterministic: lint, compile, unit tests. It runs every time Claude finishes a turn, including in interactive sessions.

## Authentication

No credentials are stored in the image. `harnessw` passes `ANTHROPIC_API_KEY` from the host environment into the container.
