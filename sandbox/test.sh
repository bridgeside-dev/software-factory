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
  run "$image" bash -euc '
    test "$(id -un)" = agent
    test "$HARNESS_VARIANT" = "'"$variant"'"
    claude --version
    ! iptables -F OUTPUT 2>/dev/null            # agent cannot change the firewall
    grep -q "^CapEff:[[:space:]]*0*$" /proc/self/status
    ! curl -sS --max-time 5 -o /dev/null https://example.com 2>/dev/null
    curl -sS --max-time 10 -o /dev/null https://api.anthropic.com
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
  '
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
