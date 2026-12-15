# sandbox

The container images Claude runs in.

```
sandbox/
├── base/                     # language-agnostic image every variant builds on
│   ├── Dockerfile
│   ├── entrypoint.sh         # firewall → user setup → drop privileges → exec
│   ├── harness-claude.sh     # runs claude; swaps its resume hint for ./harnessw --resume
│   ├── harness-verify.sh     # entry point for ./harnessw verify
│   └── firewall/
│       ├── init-firewall.sh  # egress proxy + default-deny iptables, verification
│       ├── tinyproxy.conf    # proxy config (domain allowlist, logging)
│       └── allowed-domains.txt
├── variants/
│   └── java/                 # Temurin JDK 21, Maven, Gradle
│       ├── Dockerfile
│       ├── allowed-domains.txt
│       ├── maven-settings.xml  # points Maven at the proxy
│       └── smoke-test.sh
└── test.sh                   # build + smoke-test everything locally / in CI
```

## Base image

- Debian (trixie-slim, pinned by digest), git, curl, jq, ripgrep and Claude Code. The Claude Code binary is pinned by `CLAUDE_CODE_VERSION` and checked against the sha256 in Anthropic's release manifest.
- Base images (`OS_IMAGE`, `JDK_IMAGE`) are pinned as `tag@sha256:digest`; Maven and Gradle by version and checksum. [`.github/scripts/update-pins.sh`](../.github/scripts/update-pins.sh) refreshes all of these, and a weekly workflow opens a PR with the result.
- The Claude configuration from [`config/`](../config) and the wrapper from [`wrapper/`](../wrapper) are copied in.
- Runs as the non-root user `agent`, with no sudo.

## Startup sequence (`entrypoint.sh`)

The container starts as root, then:

1. On Linux hosts, remaps `agent` to the host user's uid/gid.
2. Prepares the `/cache` volume.
3. Starts the egress proxy and applies the firewall, and sets `HTTP(S)_PROXY`. If either can't be applied or fails verification, the container exits.
4. Merges settings into Claude's persisted `.claude.json` so first-run, trust and API-key prompts are skipped. Claude's state lives in `CLAUDE_CONFIG_DIR=/home/agent/.claude`, which is backed by a per-repository volume.
5. Drops to `agent` with `setpriv`, keeping no capabilities and setting `no_new_privs`. The agent can't change the firewall afterwards.

## Firewall and egress proxy

All outbound HTTP(S) goes through a domain-filtering proxy ([tinyproxy](https://tinyproxy.github.io/)) on `127.0.0.1:3128`, running as the unprivileged user `harness-proxy`. HTTPS is filtered on the `CONNECT` hostname, without TLS interception. Domains are matched on every request, so CDN IP changes don't matter.

iptables enforces it: only `harness-proxy` may use DNS or open outbound connections (TCP 80/443, IPv4 and IPv6). Everything else, including the agent, can only use loopback, so it can reach the internet only through the proxy. The agent can't stop, signal or reconfigure the proxy (different uid, root-owned config). The container needs `--cap-add=NET_ADMIN --cap-add=NET_RAW`, which `harnessw` passes.

Allowed domains come from:

- `base/firewall/allowed-domains.txt`, which applies to every variant and lists only `api.anthropic.com`
- `variants/<name>/allowed-domains.txt`
- `.harness/allowed-domains.txt` in the target repository

An entry is an exact domain (`repo.maven.apache.org`) or a wildcard (`*.github.com`, which matches subdomains but not `github.com` itself). Ports other than 443/80 are refused.

Clients find the proxy through `HTTP_PROXY`/`HTTPS_PROXY`/`NO_PROXY` (curl, git, Claude Code). The Java variant also sets `JAVA_TOOL_OPTIONS` (JVM proxy properties, used by Gradle and wrappers) and `MAVEN_ARGS=--global-settings /etc/harness/maven/settings.xml`, since Maven ignores both. `./mvnw` needs Maven 3.9+ to pick up `MAVEN_ARGS`.

At startup the entrypoint checks, as the agent, that `api.anthropic.com` is reachable through the proxy, and that `example.com` is blocked through the proxy and directly, and that an allowed host's IP can't be reached directly.

### Request log

Every proxied request is logged to `/var/log/harness/proxy.log`, which the agent can read but not write. Blocked requests look like:

```
NOTICE ... Proxying refused on filtered domain "example.com"
```

The log goes away with the container. To read it from the host while a session runs:

```sh
docker exec "$(docker ps -q --filter label=dev.harness.variant | head -n 1)" \
  grep refused /var/log/harness/proxy.log
```

## Adding a variant

Create `variants/<name>/` with:

- a `Dockerfile` that starts `ARG BASE_IMAGE` / `FROM ${BASE_IMAGE}`, installs pinned tools, symlinks cache directories into `/cache`, and sets `HARNESS_VARIANT=<name>` and `LABEL dev.harness.variant=<name>`
- `allowed-domains.txt`, copied to `/etc/harness/allowed-domains.d/`
- proxy settings for any tool that ignores `HTTP(S)_PROXY`
- optionally, `verify.sh`, the variant's default checks for `./harnessw verify`, copied to `/usr/local/lib/harness/verify-variant`
- optionally, `smoke-test.sh`

Add the variant's Claude guidance at `config/variants/<name>.md`. CI discovers the new variant folder automatically.

## Local testing

```sh
sandbox/test.sh           # base + all variants
sandbox/test.sh java      # base + java
TAG=mine sandbox/test.sh  # tag the images software-factory/*:mine (default: test)
# If Docker Hub rate-limits you (mirror.gcr.io serves the same digests):
OS_IMAGE=mirror.gcr.io/library/debian:trixie-slim@sha256:<digest> \
JDK_IMAGE=mirror.gcr.io/library/eclipse-temurin:21-jdk@sha256:<digest> sandbox/test.sh
```

Then `wrapper/test.sh` (same `TAG`) tests the installer and `harnessw` end to end against these images; see [wrapper](../wrapper/README.md#testing).
