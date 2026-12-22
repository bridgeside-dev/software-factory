# software-factory

Run Claude Code in a locked-down Docker sandbox, pinned per repository.

## Principles

Keep it small and obvious. A developer should be able to read any file here and understand what it does and why, without help. Every line has to justify its place: if it can't, delete it.

## Quick start

From the repository you want to work on (needs Docker Desktop):

```sh
curl -fsSL https://raw.githubusercontent.com/bridgeside-dev/software-factory/main/installer/install.sh | sh -s -- --variant java
git add harnessw .harness docs && git commit -m "Add software-factory sandbox"

export CLAUDE_CODE_OAUTH_TOKEN=...   # from `claude setup-token` (Claude subscription), or set ANTHROPIC_API_KEY
./harnessw            # Claude in the sandbox
```

Write a requirement in `docs/requirements/REQ-001.md`, then in the session: `/plan REQ-001`, merge the plan into `main` to approve it, `/build REQ-001`, `/review REQ-001`, `/ship REQ-001`. Claude can't finish a turn until the deterministic checks pass (see [the development process](config/README.md#the-development-process)).

## Layout

| Folder | Contents |
|--------|----------|
| `sandbox/` | The images: `base`, variants (`java`), the firewall |
| `config/` | The Claude Code configuration baked into the images |
| `wrapper/` | `harnessw`, committed to each target repository |
| `installer/` | `install.sh`, the `curl \| sh` installer |
| `.github/` | CI and the release workflow |

## Releases

Pushes to `main` only run CI. To release, tag a commit on `main`: `git tag v1.2.0 && git push origin v1.2.0`. The release workflow tests, builds every image for amd64 and arm64, publishes them as `ghcr.io/bridgeside-dev/software-factory/<image>:1.2.0` and `:latest`, and signs them. Repositories move to it with `./harnessw pin 1.2.0`.

Everything the images are built from is pinned (base images by digest; Claude Code, Maven and Gradle by version and checksum; GitHub Actions by commit), so updates are deliberate edits.
