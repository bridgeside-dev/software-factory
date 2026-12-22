# software-factory

Run Claude Code in a locked-down Docker sandbox, pinned per repository.

## Principles

Keep it small and obvious. A developer should be able to read any file here and understand what it does and why, without help. Every line has to justify its place: if it can't, delete it.

## Quick start

From the repository you want to work on (needs Docker Desktop):

```sh
curl -fsSL https://raw.githubusercontent.com/bridgeside-dev/software-factory/main/installer/install.sh | sh -s -- --variant java
git add harnessw .harness requirements && git commit -m "Add software-factory sandbox"

export CLAUDE_CODE_OAUTH_TOKEN=...   # from `claude setup-token` (Claude subscription), or set ANTHROPIC_API_KEY
./harnessw            # Claude in the sandbox
```

In the session, `/verify` runs the deterministic checks and `/review` has a council of reviewers check the change against `requirements/`. Claude can't finish a turn until the checks pass (see [config](config/README.md)).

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
