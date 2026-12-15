# syntax=docker/dockerfile:1
#
# Language-agnostic sandbox: OS tools, egress firewall, bundled Claude config
# and a pinned Claude Code binary. Variants build FROM this image.
#
# Build context is the repository root:
#   docker build -f sandbox/base/Dockerfile -t software-factory/base:dev .

ARG OS_IMAGE=debian:trixie-slim
FROM ${OS_IMAGE}

ARG CLAUDE_CODE_VERSION=2.1.345
ARG HARNESS_VERSION=dev
ARG TARGETARCH

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates curl git jq less procps ripgrep unzip \
      iptables iproute2 util-linux tinyproxy-bin \
 && rm -rf /var/lib/apt/lists/* \
 && command -v setpriv

# Claude Code: download the pinned native binary and verify it against the
# checksum in Anthropic's release manifest.
RUN set -eu; \
    case "${TARGETARCH}" in \
      amd64) platform=linux-x64 ;; \
      arm64) platform=linux-arm64 ;; \
      *) echo "unsupported arch: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    base="https://downloads.claude.ai/claude-code-releases/${CLAUDE_CODE_VERSION}"; \
    checksum="$(curl -fsSL "${base}/manifest.json" | jq -er --arg p "${platform}" '.platforms[$p].checksum')"; \
    curl -fsSL -o /usr/local/bin/claude "${base}/${platform}/claude"; \
    echo "${checksum}  /usr/local/bin/claude" | sha256sum -c -; \
    chmod 0755 /usr/local/bin/claude; \
    /usr/local/bin/claude --version

# Unprivileged user the agent runs as (no sudo). /cache holds package-manager
# caches and is backed by a per-variant named volume; /home/agent/.claude holds
# Claude's state (sessions, .claude.json) and is backed by a per-repository
# named volume (see harnessw).
RUN useradd --create-home --uid 1000 --shell /bin/bash agent \
 && mkdir -p /workspace /cache /etc/claude-code \
             /etc/harness/allowed-domains.d /etc/harness/claude.d \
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
# Factory skills and subagents go in the managed (policy) directory, which
# Claude Code reads for every user; nothing needs copying into the home dir.
COPY config/skills/                             /etc/claude-code/.claude/skills/
COPY config/agents/                             /etc/claude-code/.claude/agents/
COPY --chmod=0755 config/hooks/                 /usr/local/lib/harness/hooks/
COPY sandbox/base/entrypoint.sh                  /usr/local/bin/harness-entrypoint
COPY sandbox/base/harness-claude.sh              /usr/local/bin/harness-claude
# The wrapper ships inside the image so installs/upgrades copy the exact
# wrapper that matches (and is verified by) the pinned digest.
COPY wrapper/harnessw                           /opt/harness/wrapper/harnessw
COPY wrapper/github/harness-issue.yml           /opt/harness/wrapper/github/harness-issue.yml

ENV HARNESS_VERSION=${HARNESS_VERSION} \
    HARNESS_VARIANT=base \
    CLAUDE_CONFIG_DIR=/home/agent/.claude \
    DISABLE_AUTOUPDATER=1

LABEL org.opencontainers.image.source="https://github.com/bridgeside-dev/software-factory" \
      org.opencontainers.image.description="software-factory sandbox for Claude Code" \
      org.opencontainers.image.version="${HARNESS_VERSION}" \
      dev.harness.variant="base" \
      dev.harness.claude-code-version="${CLAUDE_CODE_VERSION}"

WORKDIR /workspace
ENTRYPOINT ["/usr/local/bin/harness-entrypoint"]
CMD ["harness-claude"]
