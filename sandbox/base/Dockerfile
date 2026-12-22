# syntax=docker/dockerfile:1
#
# Language-agnostic sandbox: OS tools, egress firewall, bundled Claude config
# and a pinned Claude Code binary. Variants build FROM this image.
#
# Build context is the repository root:
#   docker build -f sandbox/base/Dockerfile -t software-factory/base:dev .

# Pinned by digest.
ARG OS_IMAGE=debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0
FROM ${OS_IMAGE}

ARG CLAUDE_CODE_VERSION=2.1.345
ARG HARNESS_VERSION=dev

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates curl git jq procps ripgrep unzip \
      iptables iproute2 util-linux tinyproxy-bin \
 && rm -rf /var/lib/apt/lists/* \
 && command -v setpriv

# Claude Code: download the pinned native binary and verify it against the
# checksum in Anthropic's release manifest.
RUN set -eu; \
    case "$(uname -m)" in \
      x86_64) platform=linux-x64 ;; \
      aarch64) platform=linux-arm64 ;; \
      *) echo "unsupported architecture: $(uname -m)" >&2; exit 1 ;; \
    esac; \
    base="https://downloads.claude.ai/claude-code-releases/${CLAUDE_CODE_VERSION}"; \
    checksum="$(curl -fsSL "${base}/manifest.json" | jq -er --arg p "${platform}" '.platforms[$p].checksum')"; \
    curl -fsSL -o /usr/local/bin/claude "${base}/${platform}/claude"; \
    echo "${checksum}  /usr/local/bin/claude" | sha256sum -c -; \
    chmod 0755 /usr/local/bin/claude; \
    /usr/local/bin/claude --version

# gitleaks, for the secrets check: pinned version, checksum verified.
ARG GITLEAKS_VERSION=8.30.1
ARG GITLEAKS_SHA256_X64=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb
ARG GITLEAKS_SHA256_ARM64=e4a487ee7ccd7d3a7f7ec08657610aa3606637dab924210b3aee62570fb4b080
RUN set -eu; \
    case "$(uname -m)" in \
      x86_64) arch=x64; sum="${GITLEAKS_SHA256_X64}" ;; \
      aarch64) arch=arm64; sum="${GITLEAKS_SHA256_ARM64}" ;; \
    esac; \
    curl -fsSL -o /tmp/gitleaks.tar.gz \
      "https://github.com/gitleaks/gitleaks/releases/download/v${GITLEAKS_VERSION}/gitleaks_${GITLEAKS_VERSION}_linux_${arch}.tar.gz"; \
    echo "${sum}  /tmp/gitleaks.tar.gz" | sha256sum -c -; \
    tar -xzf /tmp/gitleaks.tar.gz -C /usr/local/bin gitleaks; \
    rm /tmp/gitleaks.tar.gz; \
    gitleaks version

# Unprivileged user the agent runs as (no sudo). /cache holds package-manager
# caches and is backed by a per-variant named volume; /home/agent/.claude holds
# Claude's state (sessions, .claude.json) and is backed by a per-repository
# named volume (see harnessw).
RUN useradd --create-home --uid 1000 --shell /bin/bash agent \
 && mkdir -p /workspace /cache /etc/claude-code \
             /etc/harness/allowed-domains.d /etc/harness/claude.d /etc/harness/protected-files.d \
 && mkdir -p /home/agent/.claude \
 && chown agent:agent /workspace /cache /home/agent/.claude \
 && git config --system --add safe.directory '*'

# Unprivileged user the egress proxy runs as; the only uid allowed out.
RUN useradd --system --no-create-home --shell /usr/sbin/nologin harness-proxy \
 && mkdir -p /etc/harness/proxy /var/log/harness

COPY sandbox/base/firewall/init-firewall.sh      /usr/local/lib/harness/init-firewall.sh
COPY sandbox/base/firewall/tinyproxy.conf        /etc/harness/proxy/tinyproxy.conf
COPY sandbox/base/firewall/allowed-domains.txt   /etc/harness/allowed-domains.d/00-base.txt
COPY config/managed-settings.json             /etc/claude-code/managed-settings.json
COPY config/CLAUDE.md                           /etc/harness/claude.d/00-base.md
COPY sandbox/base/entrypoint.sh                  /usr/local/bin/harness-entrypoint
COPY sandbox/base/harness-claude.sh              /usr/local/bin/harness-claude
COPY sandbox/base/harness-verify.sh              /usr/local/bin/harness-verify
COPY sandbox/base/harness-review.sh              /usr/local/bin/harness-review
COPY sandbox/base/harness-build.sh               /usr/local/bin/harness-build
COPY sandbox/base/harness-ship.sh                /usr/local/bin/harness-ship
COPY sandbox/base/approved-ref.sh                /usr/local/lib/harness/approved-ref
COPY sandbox/base/approved-plan.sh               /usr/local/lib/harness/approved-plan
COPY sandbox/base/approved-knowledge.sh          /usr/local/lib/harness/approved-knowledge
# The commands (/plan, /build, /review, /ship, /verify) and the build's
# subagents, managed so every repository gets them.
COPY config/skills/                              /etc/claude-code/.claude/skills/
COPY config/agents/                              /etc/claude-code/.claude/agents/
COPY config/knowledge/                           /etc/harness/knowledge/core/
COPY sandbox/base/diff-lines.sh                  /usr/local/lib/harness/diff-lines
COPY sandbox/base/prepare-changes.sh             /usr/local/lib/harness/prepare-changes
COPY sandbox/base/is-protected.sh                /usr/local/lib/harness/is-protected
COPY sandbox/base/hooks/                         /usr/local/lib/harness/hooks/
COPY sandbox/base/checks/                        /usr/local/lib/harness/checks/
COPY sandbox/base/protected-files.txt            /etc/harness/protected-files.d/00-base.txt
# The wrapper ships inside the image so installs and pins copy the exact
# wrapper that matches (and is verified by) the pinned digest.
COPY wrapper/harnessw                           /opt/harness/wrapper/harnessw

ENV CLAUDE_CONFIG_DIR=/home/agent/.claude

# source links the GHCR package to this repository; version is what the
# installer records in the pin. Variants inherit both.
LABEL org.opencontainers.image.source="https://github.com/bridgeside-dev/software-factory" \
      org.opencontainers.image.version="${HARNESS_VERSION}"

WORKDIR /workspace
ENTRYPOINT ["/usr/local/bin/harness-entrypoint"]
CMD ["harness-claude"]
