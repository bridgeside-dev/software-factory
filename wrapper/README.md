# wrapper

`harnessw` is the script installed into, and committed to, each target repository. It works like `mvnw`: the repository pins which sandbox it uses, and everyone who runs it gets exactly that sandbox.

The installer creates these files in the target repository:

```
target-repo/
├── harnessw
└── .harness/
    ├── wrapper.properties     # image, variant, version, digest (the pin)
    └── allowed-domains.txt    # extra firewall domains for this repository
```

```properties
image=ghcr.io/bridgeside-dev/software-factory
variant=java
version=1.2.0
digest=sha256:…
# Optional resource limits (docker --cpus / --memory); unset means no limit.
cpus=4
memory=8g
```

`cpus` takes a number of CPUs (`4`, `2.5`) and `memory` a size (`512m`, `8g`); swap is capped at the same value as `memory`. The environment variables `HARNESS_CPUS` and `HARNESS_MEMORY` override them. `./harnessw pin` keeps these values.

## Usage

| Command | What it does |
|---------|--------------|
| `./harnessw [args]` | Runs `claude [args]` in the sandbox. Use `./harnessw -- [args]` if an argument clashes with a harnessw command. |
| `./harnessw version` | Shows the pinned variant, version, Claude Code version and image |
| `./harnessw verify` | Runs the deterministic checks on the committed `HEAD` in a fresh sandbox. The exit status is the verdict. See [Verification](#verification). |
| `./harnessw doctor` | Checks the setup: pin file, API key, Docker daemon, image digest and variant, image signature (provenance), resource limits, that the sandbox starts with its firewall verified, and whether a newer version is available. Exits non-zero if any check fails. |
| `./harnessw pin [VERSION] [--variant N]` | Re-runs the installer to pin `VERSION`, newer or older (default: `latest`), and optionally switch variant |

`ANTHROPIC_API_KEY` must be set in your environment.

## Digest verification

The image is always run as `image/variant@sha256:…`, never by tag. Docker checks pulled content against the digest. `harnessw` also confirms that the local image's recorded digest and its `dev.harness.variant` label match the pin.

The pinned digest's build provenance (a Sigstore-signed attestation from `publish-sandbox.yml`) is verified when the pin is written (install/pin), using a logged-in `gh` or else `cosign` 2.5 or later (see [installer](../installer/README.md#signature-verification)). `./harnessw doctor` checks it again and reports `ok` when it verifies, `warn` when neither verifier is available, and `FAIL` when verification fails. With `HARNESS_REQUIRE_SIGNATURE=1`, pin and doctor fail when the provenance can't be checked.

## Verification

`./harnessw verify` is the authoritative check of a change. Run it locally, and in CI as a required status check:

- **What it checks:** a clean copy of the committed `HEAD`. Uncommitted, untracked and ignored files are left out, and so are submodule contents.
- **Where:** a fresh container from the pinned digest, with no agent, no Claude state and no API key. The firewall and the CPU/memory limits still apply.
- **Environment:** normalised: `TZ=UTC`, `LANG=C.UTF-8`, `CI=true`, umask `022`, and `SOURCE_DATE_EPOCH` set to the commit time.
- **Which checks:** `.harness/verify` if the repository has one. Otherwise the variant's defaults: for `java`, `mvn verify` or `gradle check` (using `./mvnw` / `./gradlew` if present) in batch mode with no test retries. `base` has no defaults, so it needs `.harness/verify`.
- **`.harness/verify` format:** an executable file is run directly; otherwise it's run with `bash`.

## What it passes to `docker run`

- The repository root mounted at `/workspace`.
- `.harness/` mounted read-only on top, so the agent can't change the pin, the firewall allowlist or the verification checks.
- The repository's `.git/config` and `.git/hooks` (and those of any submodules under `.git/modules`) mounted read-only on top. Git hooks and config can run code on the host, so the agent can use git, including committing, but can't change either.
- A named volume, `harness-cache-<variant>`, mounted at `/cache` for dependency caches.
- A per-repository named volume, `harness-claude-<repo>-<hash>`, mounted at `/home/agent/.claude`. It holds Claude's sessions and history, so `./harnessw --resume <id>` and `./harnessw --continue` work across runs. When an interactive session ends, the resume command printed is the `harnessw` one. `./harnessw version` shows the volume name; delete it with `docker volume rm` to start fresh.
- `--cpus`, `--memory` and `--memory-swap`, if limits are set.
- `NET_ADMIN` and `NET_RAW`, used only by the entrypoint to set up the firewall. The agent process has no capabilities.
- `ANTHROPIC_API_KEY`, and your git name and email so commits are attributed to you.
- On Linux, your uid/gid so files written in the container are owned by you.

This file is copied into the image at build time (`/opt/harness/wrapper/harnessw`). The installer extracts it from the pinned image, so the wrapper version always matches the sandbox version.

## Testing

`test.sh` tests the installer and `harnessw` end to end, using the images built by [`sandbox/test.sh`](../sandbox/README.md#local-testing). It pushes them to a throwaway local registry, installs the wrapper into a temporary git repository per variant, and checks `version`, `doctor`, a pinned launch, the firewall, the read-only git mounts, `pin` and, on Linux hosts, that files written in the sandbox are owned by the host user. CI runs it after `sandbox/test.sh`.

```sh
sandbox/test.sh && wrapper/test.sh
TAG=mine wrapper/test.sh                     # test software-factory/*:mine (default: test)
REGISTRY_PORT=5065 wrapper/test.sh           # registry port (default: 5064)
REGISTRY_IMAGE=mirror.gcr.io/library/registry:2 wrapper/test.sh   # if Docker Hub rate-limits you
```
