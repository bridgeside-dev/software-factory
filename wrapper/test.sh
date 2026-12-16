#!/usr/bin/env bash
# End-to-end test of installer/install.sh and harnessw, using the images built
# by sandbox/test.sh (software-factory/<variant>:$TAG). Pushes them to a
# throwaway local registry, then for each variant installs the wrapper into a
# fresh git repository and tests version, doctor, launching Claude, the
# sandbox's firewall and read-only mounts, file ownership (Linux), pin and verify.
#
# Environment: TAG (default: test); REGISTRY_IMAGE (default: registry:2; use
# mirror.gcr.io/library/registry:2 if Docker Hub rate-limits you).
set -euo pipefail

cd "$(dirname "$0")/.."
SRC="$PWD"
TAG="${TAG:-test}"
REGISTRY_IMAGE="${REGISTRY_IMAGE:-registry:2}"
REGISTRY=sf-e2e-test
PREFIX=localhost:5064/software-factory
export ANTHROPIC_API_KEY=sk-ant-e2e-dummy

variants=(base)
while IFS= read -r v; do variants+=("$v"); done < <(ls sandbox/variants)

fail() { echo "FAIL: $*" >&2; exit 1; }
refute() { if "$@"; then fail "succeeded but should have failed: $*"; fi; }

work="$(cd "$(mktemp -d)" && pwd -P)"
existing_caches="$(docker volume ls -q --filter name=harness-cache-)"
cleanup() {
  set +e
  docker rm -f "$REGISTRY" >/dev/null 2>&1
  docker image ls --format '{{.Repository}}:{{.Tag}}' "localhost:5064/*/*" | xargs -r docker image rm >/dev/null 2>&1
  docker volume ls -q --filter name=harness-claude-sf-e2e- | xargs -r docker volume rm >/dev/null 2>&1
  # Only remove the cache volumes this run created.
  for vol in $(docker volume ls -q --filter name=harness-cache-); do
    grep -qx "$vol" <<<"$existing_caches" || docker volume rm "$vol" >/dev/null 2>&1
  done
  rm -rf "$work"
}
trap cleanup EXIT

# harnessw has no shell command, so this docker shim (first on PATH) replaces
# the container command after the pinned image with `bash -c "$TEST_CMD"`:
# the test commands then run in exactly the sandbox harnessw starts.
real_docker="$(command -v docker)"
mkdir "$work/shim"
cat > "$work/shim/docker" <<EOF
#!/usr/bin/env bash
if [ "\$1" = run ] && [ -n "\${TEST_CMD:-}" ]; then
  args=()
  for a in "\$@"; do
    args+=("\$a")
    case "\$a" in *@sha256:*) exec "$real_docker" "\${args[@]}" bash -c "\$TEST_CMD" ;; esac
  done
fi
exec "$real_docker" "\$@"
EOF
chmod +x "$work/shim/docker"

# Run in the sandbox, as the agent.
read -r -d '' SANDBOX_CHECKS <<'EOF' || true
set -euo pipefail
refute() { if "$@"; then echo "FAIL (in sandbox): succeeded: $*" >&2; exit 1; fi; }
test "$(id -un)" = agent
curl -sS --max-time 10 -o /dev/null https://api.anthropic.com
refute curl -sS --max-time 10 -o /dev/null https://example.com 2>/dev/null
echo e2e > /workspace/e2e-owned.txt
refute touch /workspace/.git/hooks/e2e-planted 2>/dev/null
refute git config core.hooksPath /tmp 2>/dev/null
refute touch /workspace/.harness/e2e-planted 2>/dev/null
git status --short >/dev/null
EOF

commit_all() { git add -A && git -c user.name=e2e -c user.email=e2e@example.com commit -q -m "$1"; }

# A Maven project with one JUnit test, which checks verify's timezone.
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

test_verify() {
  local v="$1"
  if [ "$v" = java ]; then
    write_maven_project
    commit_all "maven project"
    ./harnessw verify || fail "$v: verify failed on a passing Maven project"
    sed -i.bak 's/"UTC"/"not-UTC"/' src/test/java/e2e/E2eTest.java && rm src/test/java/e2e/E2eTest.java.bak
    commit_all "failing test"
    refute ./harnessw verify
    git -c user.name=e2e -c user.email=e2e@example.com revert --no-edit HEAD >/dev/null
  else
    commit_all "initial"
    refute ./harnessw verify   # base has no default checks
  fi
  # .harness/verify overrides the defaults and runs in the normalised environment.
  # shellcheck disable=SC2016 # expanded in the sandbox
  echo 'test "$TZ" = UTC && test "$LANG" = C.UTF-8 && test -n "$SOURCE_DATE_EPOCH"' > .harness/verify
  commit_all "harness verify"
  ./harnessw verify || fail "$v: verify failed with a passing .harness/verify"
  # Only HEAD is verified: uncommitted changes don't count.
  echo 'exit 1' > .harness/verify
  ./harnessw verify || fail "$v: verify used uncommitted changes"
  git checkout -q -- .harness/verify
}

test_variant() {
  local v="$1" repo="$work/sf-e2e-$1" out digest
  echo "--- e2e: $v"
  mkdir "$repo" && cd "$repo" && git init -q

  sh "$SRC/installer/install.sh" --image "$PREFIX" --variant "$v" --version "$TAG"
  test -x harnessw || fail "$v: harnessw not installed"
  grep -qx "variant=$v" .harness/wrapper.properties || fail "$v: variant not pinned"
  digest="$(sed -n 's/^digest=//p' .harness/wrapper.properties)"

  out="$(./harnessw version)"
  grep -q "$v .*@$digest" <<<"$out" || fail "$v: version printed '$out'"

  out="$(./harnessw doctor 2>&1)" || { echo "$out"; fail "$v: doctor failed"; }
  grep -q 'firewall: enabled' <<<"$out" || { echo "$out"; fail "$v: doctor didn't start the firewall"; }

  out="$(./harnessw -- --version 2>&1)" || { echo "$out"; fail "$v: launch failed"; }
  grep -q '(Claude Code)' <<<"$out" || { echo "$out"; fail "$v: launch didn't run Claude Code"; }
  # A subscription token works instead of an API key.
  ANTHROPIC_API_KEY='' CLAUDE_CODE_OAUTH_TOKEN=e2e-dummy ./harnessw -- --version >/dev/null \
    || fail "$v: launch with CLAUDE_CODE_OAUTH_TOKEN failed"

  PATH="$work/shim:$PATH" TEST_CMD="$SANDBOX_CHECKS" ./harnessw || fail "$v: in-sandbox checks failed"
  test -f e2e-owned.txt || fail "$v: file written in the sandbox is missing"
  test ! -e .git/hooks/e2e-planted || fail "$v: sandbox wrote to .git/hooks"
  if [ "$(uname -s)" = Linux ]; then
    [ "$(stat -c '%u:%g' e2e-owned.txt)" = "$(id -u):$(id -g)" ] || fail "$v: e2e-owned.txt isn't owned by you"
  fi

  # pin rewrites the pin and keeps other settings.
  echo cpus=2 >> .harness/wrapper.properties
  sed -i.bak 's/^version=.*/version=stale/' .harness/wrapper.properties && rm .harness/wrapper.properties.bak
  HARNESS_INSTALL_URL="file://$SRC/installer/install.sh" ./harnessw pin "$TAG" || fail "$v: pin failed"
  refute grep -qx version=stale .harness/wrapper.properties
  grep -qx cpus=2 .harness/wrapper.properties || fail "$v: pin dropped cpus="

  test_verify "$v"

  # prune keeps the pinned image; uninstall removes the files and the session volume.
  ./harnessw prune
  docker image inspect "$PREFIX/$v@$digest" >/dev/null || fail "$v: prune removed the pinned image"
  ./harnessw uninstall
  test ! -e harnessw || fail "$v: uninstall left harnessw behind"
  test ! -e .harness || fail "$v: uninstall left .harness/ behind"
  [ -z "$(docker volume ls -q --filter name="harness-claude-sf-e2e-$v")" ] || fail "$v: uninstall left the session volume"
  cd "$SRC"
  echo "--- ok: $v"
}

echo "--- starting a local registry"
docker rm -f "$REGISTRY" >/dev/null 2>&1 || true
docker run -d --name "$REGISTRY" -p 127.0.0.1:5064:5000 "$REGISTRY_IMAGE" >/dev/null
for _ in $(seq 30); do
  docker exec "$REGISTRY" wget -q -O /dev/null http://localhost:5000/v2/ 2>/dev/null && break
  sleep 1
done
for v in "${variants[@]}"; do
  docker tag "software-factory/$v:$TAG" "$PREFIX/$v:$TAG"
  docker push -q "$PREFIX/$v:$TAG" >/dev/null
done

for v in "${variants[@]}"; do test_variant "$v"; done
echo "All end-to-end tests passed."
