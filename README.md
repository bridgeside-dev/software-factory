# software-factory

Run Claude Code inside a locked-down Docker sandbox, pinned per repository.

- **Sandbox image.** The image contains Claude Code, a bundled Claude configuration and an egress firewall that only allows listed domains. A language-agnostic `base` image is extended by language **variants** (currently `java`).
- **Wrapper.** `harnessw`, similar to `mvnw`, is committed to each target repository. It pins the sandbox image by digest and runs Claude with the repository mounted at `/workspace`.
- **Installer.** A `curl | sh` script adds the wrapper to a repository.

## Principles

Keep it small and obvious. A developer should be able to read any file here and understand what it does and why, without help. Every line has to justify its place: if it can't, delete it.

## Quick start

From the root of the repository you want to work on (requires Docker Desktop):

```sh
curl -fsSL https://raw.githubusercontent.com/bridgeside-dev/software-factory/main/installer/install.sh | sh -s -- --variant java
git add harnessw .harness && git commit -m "Add software-factory sandbox"

export ANTHROPIC_API_KEY=sk-ant-...
./harnessw                    # interactive Claude session in the sandbox
./harnessw doctor             # check the sandbox starts
./harnessw verify             # run the deterministic checks on HEAD (exit status = verdict)
./harnessw version            # show the pinned sandbox
./harnessw pin 1.2.0          # pin a specific version (newer or older); no version = latest
```

## Repository layout

| Folder      | Contents |
|-------------|----------|
| `sandbox/`  | Container images: the base image, variants, firewall and entrypoint |
| `config/`   | The Claude Code configuration bundled into the images |
| `wrapper/`  | `harnessw`, the script installed into target repositories |
| `installer/`| `install.sh`, the `curl \| sh` installer |
| `.github/`  | CI (lint, build, smoke-test) and the image publishing pipeline |

## How a release works

Versions follow semver (`MAJOR.MINOR.PATCH`). Pushes to `main` and pull requests only build and test (`.github/workflows/ci.yml`); nothing is published.

1. Tag a commit on `main` and push the tag: `git tag v1.2.0 && git push origin v1.2.0`. This triggers `.github/workflows/publish-sandbox.yml`, which rejects tags that aren't `vMAJOR.MINOR.PATCH` or that point to a commit not on `main`.
2. The workflow runs the tests, then builds `base` and every variant on native amd64 and arm64 runners and combines them into multi-arch images: `ghcr.io/bridgeside-dev/software-factory/<image>:1.2.0` and `:latest`. Each gets a keyless (Sigstore) build provenance attestation, stored in the registry next to it.
3. The installer and `./harnessw pin` verify that attestation before pinning a digest, using a logged-in `gh` or else `cosign`. With neither available they warn instead, unless `HARNESS_REQUIRE_SIGNATURE=1`.
4. Repositories stay on their pinned digest until someone runs `./harnessw pin` and commits the change.

### Pinned build inputs

Build inputs are pinned: base images by digest, Claude Code, Maven and Gradle by version and checksum, GitHub Actions by commit SHA. Update them by editing the pins in the Dockerfiles and workflows.
