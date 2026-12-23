# software-factory

software-factory lets an AI coding agent, [Claude Code](https://code.claude.com), work on a code repository safely and to a consistent standard.

- **Safely**, because Claude runs in a **sandbox**: an isolated container on your machine that can only see the repository it's working on and reach a short list of websites. It has no access to your other files, your passwords or the rest of the internet.
- **To a consistent standard**, because the sandbox comes with a fixed **development process** (plan, build, review, ship) and automatic **checks** (tests, code analysis, secret detection and more) that Claude has to pass. People make the decisions: what to build, which plans to approve, what to ship.

To install and use it, see [USAGE.md](USAGE.md). The rest of this repository's documentation explains how it works.

## Principles

Keep it small and obvious. A developer should be able to read any file here and understand what it does and why, without help. Every line has to justify its place: if it can't, delete it.

## How it fits together

- **The sandbox** is a container image: a packaged, self-contained Linux system with Claude Code, the tools for one kind of project (for example Java), a firewall and the checks. Every developer runs exactly the same image.
- **The wrapper**, `harnessw`, is a small script you commit to your repository, like Maven's `mvnw`. It records which version of the sandbox the repository uses (it "pins" it), and running it starts Claude in that sandbox with the repository inside.
- **The installer** adds the wrapper to a repository with one command.
- **The development process** runs inside the sandbox, as commands you type to Claude: `/plan`, `/build`, `/review` and `/ship`. Requirements, plans, reviews and the project's design decisions are kept as files in the repository, under `docs/`.

## Quick start

You need [Docker Desktop](https://www.docker.com/products/docker-desktop/) (it runs the sandbox) and a Claude subscription (or an Anthropic API key). From the repository you want to work on:

```sh
# Add the wrapper, and commit it
curl -fsSL https://raw.githubusercontent.com/bridgeside-dev/software-factory/main/installer/install.sh | sh -s -- --variant java
git add harnessw .harness && git commit -m "Add software-factory sandbox"

# Log Claude in: create a token for your subscription with `claude setup-token`
export CLAUDE_CODE_OAUTH_TOKEN=...

# Start Claude in the sandbox
./harnessw
```

Then write a requirement, `docs/requirements/REQ-001.md`, describing what you want and how you'll know it's done, and in the session run `/plan REQ-001`, `/build REQ-001`, `/review REQ-001` and `/ship REQ-001`. [The development process](config/README.md#the-development-process) explains each step and what you decide along the way.

## Layout

| Folder | Contents |
|--------|----------|
| `.github/` | The automated test and release workflows (GitHub Actions) for this repository |
| `config/` | How Claude is set up in the sandbox: its instructions, commands, agents and hooks, and the development process |
| `installer/` | `install.sh`, which adds the wrapper to a repository |
| `sandbox/` | The container images: the `base` image, the language variants (`java`) and the firewall |
| `wrapper/` | `harnessw`, the script committed to each repository |

## Releases

A release is a numbered version of the sandbox images, such as `1.2.0` ([semantic versioning](https://semver.org): the first number changes for breaking changes, the second for new features, the third for fixes). Pushing to `main` only runs the tests; nothing is released until a version is tagged:

```sh
git tag v1.2.0 && git push origin v1.2.0
```

The release workflow then runs the tests, builds every image for both kinds of processor (Intel/AMD `amd64` and Apple Silicon/ARM `arm64`), and publishes them to GitHub's container registry as `ghcr.io/bridgeside-dev/software-factory/<image>:1.2.0` (and `:latest`). Each image is **signed**: a record, created by GitHub, that proves it was built by this repository's release workflow, which the installer checks before using it. Repositories move to a new release with `./harnessw pin 1.2.0`.

Everything the images are built from is pinned to an exact version (base images by their digest, a fingerprint of their exact contents; Claude Code, Maven and Gradle by version and checksum; GitHub Actions by commit), so nothing changes unless someone deliberately updates it.
