#!/usr/bin/env bash
# Build the base image and every variant locally, then smoke-test each one:
# firewall applied and verified, agent is unprivileged, toolchain works.
# Images are tagged software-factory/<variant>:$TAG (default: test).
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

variants=()
while IFS= read -r v; do variants+=("$v"); done < <(ls sandbox/variants)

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
  printf '# test\n*.githubusercontent.com\n' > "$ws/.harness/allowed-domains.txt"
  # shellcheck disable=SC2016 # the script is expanded inside the sandbox
  run -v "$ws:/workspace:ro" "$image" bash -euc '
    # set -e ignores negated commands ("! cmd"), so use refute for expected failures.
    refute() { if "$@"; then echo "FAIL: succeeded: $*" >&2; exit 1; fi; }
    test "$(id -un)" = agent
    claude --version
    refute iptables -F OUTPUT 2>/dev/null            # agent cannot change the firewall
    grep -q "^CapEff:[[:space:]]*0*$" /proc/self/status
    test -f /etc/claude-code/CLAUDE.md
    c() { curl -sS --max-time 10 -o /dev/null "$@" 2>/dev/null; }
    # allowed through the proxy, blocked ones are refused and logged
    c https://api.anthropic.com
    c https://raw.githubusercontent.com         # *.githubusercontent.com
    refute c https://githubusercontent.com           # wildcard excludes the apex
    refute c https://example.com
    # plain HTTP gets a 403 response from the proxy (curl treats any response as success)
    test "$(curl -sS --max-time 10 -o /dev/null -w "%{http_code}" http://example.com)" = 403
    grep -q "refused on filtered domain \"example.com\"" /var/log/harness/proxy.log
    # no direct egress or DNS for the agent
    refute c --noproxy "*" https://api.anthropic.com
    refute c --noproxy "*" https://1.1.1.1
    refute getent hosts example.com >/dev/null
    # claude reaches the API through the proxy (a bad key gets a 401, not a network error)
    out="$(ANTHROPIC_API_KEY=sk-ant-invalid timeout 60 claude -p hi 2>&1 || true)"
    printf "%s\n" "$out" | grep -qiE "invalid.*api.key|401|authentication" || { printf "%s\n" "$out"; exit 1; }
    # the agent cannot stop or reconfigure the proxy
    pid="$(pgrep -u harness-proxy tinyproxy)"
    refute kill "$pid" 2>/dev/null
    test -d "/proc/$pid"
    refute test -w /etc/harness/proxy/tinyproxy.conf
    refute test -w /run/harness/proxy-filter
    refute test -w /var/log/harness/proxy.log
  '
  rm -rf "$ws"

  # The review council, with a stand-in for claude: every reviewer's findings
  # reach the judge, and the judge's verdict sets the exit status.
  local fake changes
  fake="$(mktemp -d)"
  changes="$(mktemp -d)"
  echo "+change" > "$changes/changes.diff"
  echo "Hello.java" > "$changes/changed-files"
  cat > "$fake/claude" <<'FAKE'
#!/bin/sh
input="$(cat)"
case "$input" in
  *"judge of /review's council"*)
    reviewers="$(printf '%s\n' "$input" | grep -c '^## Reviewer:')"
    if [ "$reviewers" = "$(ls /etc/claude-code/.claude/agents/*-reviewer.md | wc -l)" ]; then echo "VERDICT: $FAKE_VERDICT"; fi ;;
  *) echo "- [advisory] Hello.java:1 — stand-in finding. Evidence: none." ;;
esac
FAKE
  chmod +x "$fake/claude"
  # mktemp -d makes them private to this user; the sandbox's agent must read them.
  chmod -R a+rX "$fake" "$changes"
  for verdict in pass:0 fail:1; do
    set +e
    # shellcheck disable=SC2016 # $PATH is expanded in the sandbox
    run -v "$fake:/fake:ro" -v "$changes:/harness:ro" -e HARNESS_CHANGES=/harness -e "FAKE_VERDICT=${verdict%:*}" "$image" \
      bash -c 'PATH=/fake:$PATH harness-review' >/dev/null
    status=$?
    set -e
    [ "$status" = "${verdict#*:}" ] || { echo "FAIL: review with a ${verdict%:*} verdict exited $status" >&2; return 1; }
  done
  rm -rf "$fake" "$changes"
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
