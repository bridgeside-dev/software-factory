# sandbox

The container images Claude runs in.

```
sandbox/
├── base/                     # language-agnostic image every variant builds on
│   ├── Dockerfile
│   ├── entrypoint.sh         # firewall → user setup → drop privileges → exec
│   ├── harness-claude.sh     # runs claude; swaps its resume hint for ./harnessw --resume
│   └── firewall/
│       ├── init-firewall.sh  # default-deny egress, allowlist by domain
│       └── allowed-domains.txt
├── variants/
│   └── java/                 # Temurin JDK 21, Maven, Gradle
│       ├── Dockerfile
│       ├── allowed-domains.txt
│       └── smoke-test.sh
└── test.sh                   # build + smoke-test everything locally / in CI
```

## Base image

- Debian (trixie-slim), git, curl, jq, ripgrep and Claude Code. The Claude Code binary is pinned by `CLAUDE_CODE_VERSION` and checked against the sha256 in Anthropic's release manifest.
- The Claude configuration from [`config/`](../config) is copied in: managed settings, factory skills and subagents under `/etc/claude-code/`, and the Stop hook under `/usr/local/lib/harness/hooks/`. The wrapper from [`wrapper/`](../wrapper) is copied in too.
- Runs as the non-root user `agent`, with no sudo.

## Startup sequence (`entrypoint.sh`)

The container starts as root, then:

1. On Linux hosts, remaps `agent` to the host user's uid/gid.
2. Prepares the `/cache` volume.
3. Applies the firewall. If the firewall can't be applied or fails verification, the container exits.
4. Merges settings into Claude's persisted `.claude.json` so first-run, trust and API-key prompts are skipped. Claude's state lives in `CLAUDE_CONFIG_DIR=/home/agent/.claude`, which is backed by a per-repository volume.
5. Drops to `agent` with `setpriv`, keeping no capabilities and setting `no_new_privs`. The agent can't change the firewall afterwards.

## Firewall

Outbound traffic is denied by default. These are allowed:

- loopback
- DNS to the configured resolvers
- HTTP(S) to the IPs of domains listed in:
  - `base/firewall/allowed-domains.txt`, which applies to every variant and lists only `api.anthropic.com`
  - `variants/<name>/allowed-domains.txt`
  - `.harness/allowed-domains.txt` in the target repository

Domains are resolved once at startup, and wildcards aren't supported. The container needs `--cap-add=NET_ADMIN --cap-add=NET_RAW`, which `harnessw` passes.

## Adding a variant

Create `variants/<name>/` with:

- a `Dockerfile` that starts `ARG BASE_IMAGE` / `FROM ${BASE_IMAGE}`, installs pinned tools, symlinks cache directories into `/cache`, and sets `HARNESS_VARIANT=<name>` and `LABEL dev.harness.variant=<name>`
- `allowed-domains.txt`, copied to `/etc/harness/allowed-domains.d/`
- optionally, `smoke-test.sh`

Add the variant's Claude guidance at `config/variants/<name>.md`. CI discovers the new variant folder automatically.

## Local testing

```sh
sandbox/test.sh           # base + all variants
sandbox/test.sh java      # base + java
# If Docker Hub rate-limits you:
OS_IMAGE=mirror.gcr.io/library/debian:trixie-slim \
JDK_IMAGE=mirror.gcr.io/library/eclipse-temurin:21.0.13.1_2-jdk sandbox/test.sh
```
