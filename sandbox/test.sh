#!/usr/bin/env bash
# Build the base image and every variant locally, then smoke-test each one:
# firewall applied and verified, agent is unprivileged, toolchain works.
#
#   sandbox/test.sh                 # build + test all variants
#   sandbox/test.sh java            # build base + the java variant only
#
# Set OS_IMAGE / JDK_IMAGE to use a registry mirror if Docker Hub rate-limits
# you, e.g. OS_IMAGE=mirror.gcr.io/library/debian:trixie-slim
set -euo pipefail

cd "$(dirname "$0")/.."
TAG="${TAG:-test}"
PREFIX=software-factory

build_args=()
[ -n "${OS_IMAGE:-}" ] && build_args+=(--build-arg "OS_IMAGE=$OS_IMAGE")
[ -n "${JDK_IMAGE:-}" ] && build_args+=(--build-arg "JDK_IMAGE=$JDK_IMAGE")

if [ $# -gt 0 ]; then
  variants=("$@")
else
  variants=()
  while IFS= read -r v; do variants+=("$v"); done \
    < <(find sandbox/variants -mindepth 1 -maxdepth 1 -type d -exec basename {} \; | sort)
fi

run() {
  docker run --rm --cap-add=NET_ADMIN --cap-add=NET_RAW --security-opt=no-new-privileges "$@"
}

smoke_test() {
  local image="$1" variant="$2"
  echo "--- smoke test: $variant"
  # A repository allowlist with a wildcard entry.
  local ws
  ws="$(mktemp -d)"
  mkdir "$ws/.harness"
  printf '# test\n*.github.com\n' > "$ws/.harness/allowed-domains.txt"
  run -v "$ws:/workspace:ro" "$image" bash -euc '
    test "$(id -un)" = agent
    test "$HARNESS_VARIANT" = "'"$variant"'"
    claude --version
    ! iptables -F OUTPUT 2>/dev/null            # agent cannot change the firewall
    grep -q "^CapEff:[[:space:]]*0*$" /proc/self/status
    test -f /etc/claude-code/CLAUDE.md
    jq -e .hooks.Stop /etc/claude-code/managed-settings.json >/dev/null
    test -f /etc/claude-code/.claude/skills/implement-issue/SKILL.md
    test -f /etc/claude-code/.claude/agents/code-reviewer.md
    # Stop hook: no-op without .harness/check, blocks when the check fails.
    hook=/usr/local/lib/harness/hooks/stop-check.sh
    repo="$(mktemp -d)"
    test -z "$(echo "{\"cwd\":\"$repo\"}" | "$hook")"
    mkdir "$repo/.harness" && echo "echo boom; false" > "$repo/.harness/check"
    echo "{\"cwd\":\"$repo\",\"session_id\":\"t\"}" | "$hook" | jq -e ".decision == \"block\"" >/dev/null
    echo true > "$repo/.harness/check"
    test -z "$(echo "{\"cwd\":\"$repo\",\"session_id\":\"t\"}" | "$hook")"
    c() { curl -sS --max-time 10 -o /dev/null "$@" 2>/dev/null; }
    # allowed through the proxy, blocked ones are refused and logged
    c https://api.anthropic.com
    c https://api.github.com                    # *.github.com
    ! c https://github.com                      # wildcard excludes the apex
    ! c https://example.com
    ! c http://example.com
    grep -q "refused on filtered domain \"example.com\"" /var/log/harness/proxy.log
    # no direct egress or DNS for the agent
    ! c --noproxy "*" https://api.anthropic.com
    ! c --noproxy "*" https://1.1.1.1
    ! getent hosts example.com >/dev/null
    # claude reaches the API through the proxy (a bad key gets a 401, not a network error)
    out="$(ANTHROPIC_API_KEY=sk-ant-invalid timeout 60 claude -p hi 2>&1 || true)"
    printf "%s\n" "$out" | grep -qiE "invalid.*api.key|401|authentication" || { printf "%s\n" "$out"; exit 1; }
    # the agent cannot stop or reconfigure the proxy
    pid="$(pgrep -u harness-proxy tinyproxy)"
    ! kill "$pid" 2>/dev/null
    test -d "/proc/$pid"
    ! test -w /etc/harness/proxy/tinyproxy.conf
    ! test -w /run/harness/proxy-filter
    ! test -w /var/log/harness/proxy.log
  '
  rm -rf "$ws"
  if [ -f "sandbox/variants/$variant/smoke-test.sh" ]; then
    run -v "$PWD/sandbox/variants/$variant/smoke-test.sh:/tmp/smoke-test.sh:ro" "$image" bash /tmp/smoke-test.sh
  fi
  # Without NET_ADMIN the firewall cannot be applied and the container must refuse to start.
  if docker run --rm "$image" true >/dev/null 2>&1; then
    echo "FAIL: container started without NET_ADMIN" >&2
    return 1
  fi
  echo "--- ok: $variant"
}

echo "--- building base"
docker build ${build_args[@]+"${build_args[@]}"} -f sandbox/base/Dockerfile -t "$PREFIX/base:$TAG" .
smoke_test "$PREFIX/base:$TAG" base

for v in "${variants[@]}"; do
  echo "--- building $v"
  docker build ${build_args[@]+"${build_args[@]}"} --build-arg "BASE_IMAGE=$PREFIX/base:$TAG" \
    -f "sandbox/variants/$v/Dockerfile" -t "$PREFIX/$v:$TAG" .
  smoke_test "$PREFIX/$v:$TAG" "$v"
done

echo "All images passed."
