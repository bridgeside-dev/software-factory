# software-factory

Run Claude Code inside a locked-down Docker sandbox, pinned per repository.

- **Sandbox image.** The image contains Claude Code, a bundled Claude configuration and an egress firewall that only allows listed domains. A language-agnostic `base` image is extended by language **variants** (currently `java`).
- **Wrapper.** `harnessw`, similar to `mvnw`, is committed to each target repository. It pins the sandbox image by digest and runs Claude with the repository mounted at `/workspace`.
- **Installer.** A `curl | sh` script adds the wrapper to a repository.

## Quick start

From the root of the repository you want to work on (requires Docker Desktop):

```sh
curl -fsSL https://raw.githubusercontent.com/bridgeside-dev/software-factory/main/installer/install.sh | sh
git add harnessw .harness && git commit -m "Add software-factory sandbox"

export ANTHROPIC_API_KEY=sk-ant-...
./harnessw                    # interactive Claude session in the sandbox
./harnessw doctor             # check the setup is healthy
./harnessw verify             # run the deterministic checks on HEAD (exit status = verdict)
./harnessw version            # show the pinned sandbox and Claude Code versions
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
2. The workflow builds `base` and then every variant (from that base's digest) for `linux/amd64` and `linux/arm64`, each platform natively on its own runner, then merges the two into one multi-arch image pushed to `ghcr.io/bridgeside-dev/software-factory/<variant>` tagged `1.2.0`, `sha-<commit>` and `latest`. Each multi-arch image digest gets a keyless (Sigstore) SLSA build provenance attestation, pushed to the registry alongside it.
3. The installer and `./harnessw pin` verify that attestation before pinning a digest, using a logged-in `gh` or else `cosign`, and `./harnessw doctor` re-checks it. With neither available they warn instead, unless `HARNESS_REQUIRE_SIGNATURE=1`.
4. Repositories stay on their pinned digest until someone runs `./harnessw pin` and commits the change.

### Dependency updates

Build inputs are pinned: base images by digest, Claude Code, Maven and Gradle by version and checksum, GitHub Actions by commit SHA. Each week, `.github/workflows/update-pins.yml` runs `.github/scripts/update-pins.sh` and opens (or updates) one PR from the `update-pins` branch with any newer pins, then starts CI on it. Dependabot (`.github/dependabot.yml`) opens PRs for GitHub Actions. Merging an update doesn't publish anything; the next release tag does.
