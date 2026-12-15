#!/usr/bin/env bash
# End-to-end test of installer/install.sh and harnessw, using the images built
# by sandbox/test.sh (software-factory/<variant>:$TAG). Pushes them to a
# throwaway local registry, installs the wrapper into a fresh git repository
# per variant, and exercises version, doctor, a pinned launch, the firewall,
# the read-only git hooks/config mounts, file ownership (Linux hosts) and pin.
#
#   wrapper/test.sh                 # base + all variants
#   wrapper/test.sh java            # base + the java variant only
#
# Environment:
#   TAG             image tag built by sandbox/test.sh (default: test)
#   REGISTRY_PORT   host port for the local registry (default: 5064)
#   REGISTRY_IMAGE  registry image (default: registry:2), e.g.
#                   mirror.gcr.io/library/registry:2 if Docker Hub rate-limits you
set -euo pipefail

cd "$(dirname "$0")/.."
SRC="$PWD"
TAG="${TAG:-test}"
PORT="${REGISTRY_PORT:-5064}"
REGISTRY_IMAGE="${REGISTRY_IMAGE:-registry:2}"
REGISTRY_NAME=sf-e2e-test
LOCAL_PREFIX=software-factory
PREFIX="localhost:$PORT/software-factory"
DUMMY_KEY=sk-ant-e2e-dummy

if [ $# -gt 0 ]; then
  variants=(base "$@")
else
  variants=(base)
  while IFS= read -r v; do variants+=("$v"); done \
    < <(find sandbox/variants -mindepth 1 -maxdepth 1 -type d -exec basename {} \; | sort)
fi

fail() { echo "FAIL: $*" >&2; exit 1; }
refute() { if "$@"; then fail "succeeded but should have failed: $*"; fi; }

work="$(mktemp -d)"
work="$(cd "$work" && pwd -P)"
existing_caches="$(docker volume ls -q --filter name=harness-cache- || true)"
pushed_refs=()

cleanup() {
  set +e
  docker rm -f "$REGISTRY_NAME" >/dev/null 2>&1
  for ref in ${pushed_refs[@]+"${pushed_refs[@]}"}; do
    docker image rm "$ref" >/dev/null 2>&1
  done
  # Session volumes of the test repositories, and cache volumes this run created.
  for vol in $(docker volume ls -q --filter name=harness-claude-sf-e2e-); do
    docker volume rm "$vol" >/dev/null 2>&1
  done
  for vol in $(docker volume ls -q --filter name=harness-cache-); do
    grep -qx "$vol" <<<"$existing_caches" || docker volume rm "$vol" >/dev/null 2>&1
  done
  rm -rf "$work"
}
trap cleanup EXIT

# A docker shim, first on PATH: with TEST_CMD set, `docker run` runs
# `bash -c "$TEST_CMD"` in place of the container command that follows the
# pinned image ref, so commands run in exactly the sandbox harnessw launches.
real_docker="$(command -v docker)"
mkdir "$work/shim"
cat > "$work/shim/docker" <<EOF
#!/usr/bin/env bash
if [ "\${1:-}" = run ] && [ -n "\${TEST_CMD:-}" ]; then
  args=()
  for a in "\$@"; do
    args+=("\$a")
    case "\$a" in *@sha256:*) exec "$real_docker" "\${args[@]}" bash -c "\$TEST_CMD" ;; esac
  done
  echo "docker shim: no pinned image ref in: \$*" >&2
  exit 99
fi
exec "$real_docker" "\$@"
EOF
chmod +x "$work/shim/docker"

echo "--- starting local registry on localhost:$PORT"
docker rm -f "$REGISTRY_NAME" >/dev/null 2>&1 || true
docker run -d --name "$REGISTRY_NAME" -p "127.0.0.1:$PORT:5000" "$REGISTRY_IMAGE" >/dev/null
for _ in $(seq 30); do
  docker exec "$REGISTRY_NAME" wget -q -O /dev/null http://localhost:5000/v2/ 2>/dev/null && break
  sleep 1
done

for v in "${variants[@]}"; do
  echo "--- pushing $v"
  docker tag "$LOCAL_PREFIX/$v:$TAG" "$PREFIX/$v:$TAG"
  pushed_refs+=("$PREFIX/$v:$TAG")
  docker push -q "$PREFIX/$v:$TAG" >/dev/null
done

# Runs inside the sandbox, as the agent, via the docker shim.
read -r -d '' SANDBOX_CHECKS <<'EOF' || true
set -euo pipefail
refute() { if "$@"; then echo "FAIL (in sandbox): succeeded: $*" >&2; exit 1; fi; }
c() { curl -sS --max-time 10 -o /dev/null "$@" 2>/dev/null; }
test "$(id -un)" = agent
test "$(pwd)" = /workspace
# Firewall: allowed host through the proxy, others refused.
c https://api.anthropic.com
refute c https://example.com
refute c --noproxy "*" https://api.anthropic.com
# Files written to the workspace land in the host repository.
echo e2e > /workspace/e2e-owned.txt
# .git/hooks and .git/config are mounted read-only.
refute touch /workspace/.git/hooks/e2e-planted 2>/dev/null
refute git config core.hooksPath /tmp 2>/dev/null
git status --short >/dev/null
# .harness/ (pin, allowlist, verification config) is mounted read-only.
refute touch /workspace/.harness/e2e-planted 2>/dev/null
EOF

# Commit everything in the current repository (verify checks HEAD).
commit_all() {
  git add -A
  git -c user.name=e2e -c user.email=e2e@example.com commit -q -m "$1"
}

# A minimal Maven project with one JUnit test.
write_maven_project() {
  mkdir -p src/test/java/e2e
  cat > pom.xml <<'POM'
<project xmlns="http://maven.apache.org/POM/4.0.0">
  <modelVersion>4.0.0</modelVersion>
  <groupId>e2e</groupId>
  <artifactId>e2e</artifactId>
  <version>1</version>
  <properties>
    <maven.compiler.release>21</maven.compiler.release>
    <project.build.sourceEncoding>UTF-8</project.build.sourceEncoding>
  </properties>
  <dependencies>
    <dependency>
      <groupId>org.junit.jupiter</groupId>
      <artifactId>junit-jupiter</artifactId>
      <version>6.1.3</version>
      <scope>test</scope>
    </dependency>
  </dependencies>
  <build>
    <plugins>
      <plugin>
        <groupId>org.apache.maven.plugins</groupId>
        <artifactId>maven-surefire-plugin</artifactId>
        <version>3.7.0</version>
      </plugin>
    </plugins>
  </build>
</project>
POM
  cat > src/test/java/e2e/E2eTest.java <<'JAVA'
package e2e;

import static org.junit.jupiter.api.Assertions.assertEquals;

import org.junit.jupiter.api.Test;

class E2eTest {
  @Test
  void runsInUtc() {
    assertEquals("UTC", java.util.TimeZone.getDefault().getID());
  }
}
JAVA
}

# ./harnessw verify checks the committed HEAD in a fresh sandbox.
verify_tests() {
  local v="$1"
  if [ "$v" = java ]; then
    write_maven_project
    commit_all "maven project"
    ./harnessw verify || fail "$v: verify failed on a passing Maven project"
    # A committed failing test fails verification.
    sed -i.bak 's/"UTC"/"not-UTC"/' src/test/java/e2e/E2eTest.java && rm -f src/test/java/e2e/E2eTest.java.bak
    commit_all "failing test"
    refute ./harnessw verify
    echo "verify: failing test detected"
    git -c user.name=e2e -c user.email=e2e@example.com revert --no-edit HEAD >/dev/null
  else
    commit_all "initial"
    # No default checks for this variant and no .harness/verify: not verified.
    refute ./harnessw verify
    echo "verify: unconfigured variant rejected"
  fi
  # A repository's .harness/verify overrides the defaults, in a normalised environment.
  # shellcheck disable=SC2016 # expanded inside the sandbox, not here
  printf '%s\n' 'test "$TZ" = UTC && test "$LANG" = C.UTF-8 && test -n "$SOURCE_DATE_EPOCH"' > .harness/verify
  commit_all "harness verify"
  ./harnessw verify || fail "$v: verify failed with a passing .harness/verify"
  # Only HEAD is verified: an uncommitted change doesn't affect the result.
  echo 'exit 1' > .harness/verify
  ./harnessw verify || fail "$v: verify used uncommitted changes"
  git checkout -q -- .harness/verify
  echo "verify: ok"
}

e2e() {
  local v="$1" repo out digest claude_version expected_owner
  echo "--- e2e: $v"
  repo="$work/sf-e2e-$v"
  mkdir "$repo"
  git -C "$repo" init -q

  # Install.
  (cd "$repo" && HARNESS_IMAGE="$PREFIX" sh "$SRC/installer/install.sh" --variant "$v" --version "$TAG")
  test -x "$repo/harnessw" || fail "$v: harnessw not installed"
  [ "$(head -n 1 "$repo/harnessw")" = '#!/bin/sh' ] || fail "$v: harnessw looks wrong"
  props="$repo/.harness/wrapper.properties"
  grep -qx "image=$PREFIX" "$props" || fail "$v: image not pinned"
  grep -qx "variant=$v" "$props" || fail "$v: variant not pinned"
  digest="$(sed -n 's/^digest=//p' "$props")"
  grep -Eqx 'sha256:[0-9a-f]{64}' <<<"$digest" || fail "$v: bad digest '$digest'"
  test -f "$repo/.harness/allowed-domains.txt" || fail "$v: allowed-domains.txt missing"
  pushed_refs+=("$PREFIX/$v@$digest")
  claude_version="$(docker image inspect --format '{{index .Config.Labels "dev.harness.claude-code-version"}}' \
    "$PREFIX/$v@$digest")"

  cd "$repo"

  # version
  out="$(./harnessw version)"
  printf '%s\n' "$out"
  grep -qx "variant: *$v" <<<"$out" || fail "$v: version shows wrong variant"
  grep -qx "claude code: *$claude_version" <<<"$out" || fail "$v: version shows wrong claude code version"
  grep -qx "image: *$PREFIX/$v@$digest" <<<"$out" || fail "$v: version shows wrong image"

  # doctor (the signature check only warns: a local registry has no known signer)
  out="$(ANTHROPIC_API_KEY="$DUMMY_KEY" ./harnessw doctor)" || { printf '%s\n' "$out"; fail "$v: doctor failed"; }
  printf '%s\n' "$out"
  grep -q '^  \[ok\] *sandbox starts, firewall enabled' <<<"$out" || fail "$v: doctor did not report the firewall"
  grep -q '^  \[warn\] signature:' <<<"$out" || fail "$v: doctor did not warn about the signature"

  # A pinned launch runs Claude Code in the sandbox.
  out="$(ANTHROPIC_API_KEY="$DUMMY_KEY" ./harnessw -- --version 2>&1)" || { printf '%s\n' "$out"; fail "$v: launch failed"; }
  grep -q "^$claude_version (Claude Code)" <<<"$out" || { printf '%s\n' "$out"; fail "$v: launch did not print Claude Code $claude_version"; }
  echo "launch: $(tail -n 1 <<<"$out")"

  # Firewall, read-only git mounts and workspace writes, in the sandbox harnessw launches.
  PATH="$work/shim:$PATH" TEST_CMD="$SANDBOX_CHECKS" ANTHROPIC_API_KEY="$DUMMY_KEY" ./harnessw \
    || fail "$v: in-sandbox checks failed"
  test -f e2e-owned.txt || fail "$v: file written in the sandbox is missing on the host"
  test ! -e .git/hooks/e2e-planted || fail "$v: sandbox wrote to .git/hooks"
  test -z "$(git config core.hooksPath || true)" || fail "$v: sandbox changed .git/config"
  if [ "$(uname -s)" = Linux ]; then
    expected_owner="$(id -u):$(id -g)"
    [ "$(stat -c '%u:%g' e2e-owned.txt)" = "$expected_owner" ] \
      || fail "$v: e2e-owned.txt is owned by $(stat -c '%u:%g' e2e-owned.txt), expected $expected_owner"
    echo "ownership: e2e-owned.txt is owned by $expected_owner"
  else
    echo "ownership: skipped (not a Linux host)"
  fi

  # pin re-runs the (local) installer and rewrites the pin.
  sed -i.bak 's/^version=.*/version=stale/' "$props" && rm -f "$props.bak"
  HARNESS_INSTALL_URL="file://$SRC/installer/install.sh" ./harnessw pin "$TAG" \
    || fail "$v: pin failed"
  ! grep -qx 'version=stale' "$props" || fail "$v: pin did not rewrite wrapper.properties"
  grep -qx "digest=$digest" "$props" || fail "$v: pin changed the digest"
  grep -qx "variant=$v" "$props" || fail "$v: pin changed the variant"

  verify_tests "$v"

  cd "$SRC"
  echo "--- ok: $v"
}

for v in "${variants[@]}"; do
  e2e "$v"
done

echo "All end-to-end tests passed."
