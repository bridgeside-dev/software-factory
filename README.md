# software-factory

Run Claude Code inside a locked-down Docker sandbox, pinned per repository.

- **Sandbox image.** The image contains Claude Code, a bundled Claude configuration (including shared factory skills, a code-review subagent and a `.harness/check` quality gate) and an egress firewall that only allows listed domains. A language-agnostic `base` image is extended by language **variants** (currently `java`).
- **Wrapper.** `harnessw`, similar to `mvnw`, is committed to each target repository. It pins the sandbox image by digest and runs Claude with the repository mounted at `/workspace`.
- **Installer.** A `curl | sh` script adds the wrapper to a repository.

## Quick start

From the root of the repository you want to work on (requires Docker Desktop):

```sh
curl -fsSL https://raw.githubusercontent.com/bridgeside-dev/software-factory/main/installer/install.sh | sh
git add harnessw .harness && git commit -m "Add software-factory sandbox"

export ANTHROPIC_API_KEY=sk-ant-...
./harnessw                    # interactive Claude session in the sandbox
./harnessw -p "fix the tests" # headless
./harnessw shell              # bash in the sandbox
./harnessw task --pr "..."    # headless: new branch, commit, push, open a PR (host-side)
./harnessw doctor             # check the setup is healthy
./harnessw version            # show the pinned sandbox and Claude Code versions
./harnessw upgrade            # pin the latest published version
```

Add `--with-github-workflow` to the installer (`... | sh -s -- --with-github-workflow`) to also install a GitHub Actions workflow. When an issue is labelled `harness`, the workflow runs Claude on it and opens a PR. Git credentials never enter the sandbox: the commit, the push and the PR are made on the host or runner. See [wrapper/](wrapper/README.md#headless-tasks-issue--pr).

## Repository layout

| Folder      | Contents |
|-------------|----------|
| `sandbox/`  | Container images: the base image, variants, firewall and entrypoint |
| `config/`   | The Claude Code configuration bundled into the images |
| `wrapper/`  | `harnessw`, the script installed into target repositories, and the issue -> PR workflow template |
| `installer/`| `install.sh`, the `curl \| sh` installer |
| `.github/`  | CI (lint, build, smoke-test) and the image publishing pipeline |

## How a release works

1. A push to `main` that touches `sandbox/`, `config/` or `wrapper/` triggers `.github/workflows/publish-sandbox.yml`.
2. The workflow builds `base` and then every variant for `linux/amd64` and `linux/arm64`, and pushes them to `ghcr.io/bridgeside-dev/software-factory/<variant>` tagged `<yyyy.mm.dd>-<run>`, `sha-<commit>` and `latest`. Each image gets a keyless (Sigstore) SLSA build provenance attestation, pushed to the registry alongside it.
3. The installer and `./harnessw upgrade` verify that attestation before pinning a digest, using a logged-in `gh` or else `cosign`, and `./harnessw doctor` re-checks it. With neither available they warn instead, unless `HARNESS_REQUIRE_SIGNATURE=1`.
4. Repositories stay on their pinned digest until someone runs `./harnessw upgrade` and commits the change.
