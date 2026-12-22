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
refute touch /workspace/.githooks/e2e-planted 2>/dev/null   # core.hooksPath folder
git status --short >/dev/null
# The Claude hooks in the managed settings (exit 2 = blocked, shown to Claude).
hooks=/usr/local/lib/harness/hooks
exits() { local want="$1"; shift; set +e; "$@" >/dev/null 2>&1; local got=$?; set -e; [ "$got" = "$want" ] || { echo "FAIL (in sandbox): $* exited $got, expected $want" >&2; exit 1; }; }
exits 2 "$hooks/protect-files.sh" <<<'{"tool_input":{"file_path":"/workspace/.github/workflows/ci.yml"}}'
exits 0 "$hooks/protect-files.sh" <<<'{"tool_input":{"file_path":"/workspace/src/Hello.java"}}'
exits 2 "$hooks/protect-files.sh" <<<'{"tool_input":{"file_path":"/workspace/docs/requirements/REQ-001.md"}}'
printf 'class Bad { boolean same(String a, String b) { return a == b; } }\n' > /tmp/Bad.java
if [ -x /usr/local/lib/harness/lint-file ]; then lint_exit=2; else lint_exit=0; fi
exits "$lint_exit" "$hooks/lint-edit.sh" <<<'{"tool_input":{"file_path":"/tmp/Bad.java"}}'
exits 2 "$hooks/verify-before-stop.sh" <<<'{}'   # nothing to build yet, so finishing is blocked
EOF

# in_sandbox CMD: run CMD in the session sandbox harnessw starts (via the shim),
# the way /verify and /review run harness-verify and harness-review.
in_sandbox() { PATH="$work/shim:$PATH" TEST_CMD="$1" ./harnessw; }

# In the sandbox: the first edit of a file the knowledge topic covers is held
# back once (exit 2); making it again goes ahead.
read -r -d '' TOPIC_HOOK_CHECK <<'EOF' || true
hook=/usr/local/lib/harness/hooks/read-topic.sh
edit='{"tool_input":{"file_path":"/workspace/src/A.java"}}'
set +e
"$hook" <<<"$edit" 2>/dev/null; first=$?
"$hook" <<<"$edit" 2>/dev/null; second=$?
[ "$first" = 2 ] && [ "$second" = 0 ]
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
  echo target/ > .gitignore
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

# write_greeter BODY: src/main/java/e2e/Greeter.java, whose greet(name) runs BODY.
write_greeter() {
  mkdir -p src/main/java/e2e
  cat > src/main/java/e2e/Greeter.java <<JAVA
package e2e;

public final class Greeter {
  private Greeter() {}

  public static String greet(String name) {
    $1
  }
}
JAVA
}

# write_greeter_test CLASS METHOD ASSERTION: a JUnit test class with one test.
write_greeter_test() {
  cat > "src/test/java/e2e/$1.java" <<JAVA
package e2e;

import org.junit.jupiter.api.Assertions;
import org.junit.jupiter.api.Test;

class $1 {
  @Test
  void $2() {
    $3
  }
}
JAVA
}

# write_age ADULT CHILD: a production class, Age.isAdult (18 and over), and a
# test that it's true for ADULT and false for CHILD. Only 18 and 17 test the
# boundary: other ages leave the mutant that changes >= to > alive.
write_age() {
  mkdir -p src/main/java/e2e src/test/java/e2e
  cat > src/main/java/e2e/Age.java <<'JAVA'
package e2e;

public final class Age {
  private Age() {}

  public static boolean isAdult(int years) {
    return years >= 18;
  }
}
JAVA
  cat > src/test/java/e2e/AgeTest.java <<JAVA
package e2e;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import org.junit.jupiter.api.Test;

class AgeTest {
  @Test
  void adultFromEighteen() {
    assertTrue(Age.isAdult($1));
    assertFalse(Age.isAdult($2));
  }
}
JAVA
}

# Mutation testing fails a test that misses the boundary, naming the
# surviving mutant, and passes once the test checks it.
test_mutation_testing() {
  local out
  git checkout -q -b mutation
  write_age 30 5
  commit_all "weak test"
  out="$(in_sandbox harness-verify 2>&1)" && { echo "$out"; fail "verify passed with a weak test"; }
  grep -q 'e2e.Age line 7: changed conditional boundary' <<<"$out" \
    || { echo "$out"; fail "mutation testing didn't report the surviving mutant"; }
  write_age 18 17
  commit_all "boundary tested"
  in_sandbox harness-verify || fail "verify failed with a test that kills every mutant"
  git checkout -q main
}

# expect_failed CHECK...: verify must fail, reporting each CHECK as FAILED.
expect_failed() {
  local out
  if out="$(in_sandbox harness-verify 2>&1)"; then echo "$out"; fail "verify passed; expected $* to fail"; fi
  for check in "$@"; do
    grep -q "^FAILED  $check" <<<"$out" || { echo "$out"; fail "verify didn't report $check as FAILED"; }
  done
}

test_verify() {
  local v="$1"
  if [ "$v" = java ]; then
    write_maven_project
    commit_all "maven project"
    in_sandbox harness-verify || fail "$v: verify failed on a clean Maven project"

    # A change that removes a test, adds a secret and edits the build fails all three checks.
    git checkout -q -b weaken
    sed -i.bak 's/@Test//' src/test/java/e2e/E2eTest.java && rm src/test/java/e2e/E2eTest.java.bak
    printf 'token = ghp_%s\n' 0123456789abcdefABCDEF0123456789abcd > config.txt
    sed -i.bak 's|<version>1</version>|<version>2</version>|' pom.xml && rm pom.xml.bak
    commit_all "weaken"
    expect_failed tests-not-weakened secrets protected-files
    # A session started with HARNESS_ALLOW_PROTECTED_CHANGES=1 allows them (the other checks still fail).
    out="$(HARNESS_ALLOW_PROTECTED_CHANGES=1 in_sandbox harness-verify 2>&1)" || true
    grep -q '^ok      protected-files' <<<"$out" || { echo "$out"; fail "HARNESS_ALLOW_PROTECTED_CHANGES=1 didn't allow the pom.xml change"; }
    git checkout -q main

    # PMD findings, and suppressing them, fail static analysis; a repository's own
    # check (.harness/checks/) runs too.
    git checkout -q -b lint
    mkdir -p src/main/java/e2e
    cat > src/main/java/e2e/Bad.java <<'JAVA'
package e2e;

public class Bad {
  public boolean same(String a, String b) {
    try { Integer.parseInt(a); } catch (NumberFormatException e) { }
    return a == b; // NOPMD
  }
}
JAVA
    mkdir -p .harness/checks
    printf '%s\n' '! grep -rn TODO src' > .harness/checks/no-todo.sh
    echo '// TODO' >> src/main/java/e2e/Bad.java
    commit_all "lint"
    expect_failed static-analysis "repo: no-todo"
    # review runs the council on the change; with a fake key the
    # reviewers can't log in, so it reports that it couldn't complete (exit 2).
    set +e
    in_sandbox harness-review >/dev/null 2>&1
    status=$?
    set -e
    [ "$status" = 2 ] || fail "$v: review with a bad key exited $status, expected 2"
    git checkout -q main

    test_mutation_testing

    # A test that uses the network passes online but fails the offline second build.
    git checkout -q -b network
    sed -i.bak 's|assertEquals("UTC", java.util.TimeZone.getDefault().getID());|new java.net.URL("https://api.anthropic.com").openConnection().connect();|' \
      src/test/java/e2e/E2eTest.java && rm src/test/java/e2e/E2eTest.java.bak
    sed -i.bak 's|void runsInUtc() {|void runsInUtc() throws Exception {|' src/test/java/e2e/E2eTest.java && rm src/test/java/e2e/E2eTest.java.bak
    commit_all "network test"
    expect_failed build
    git checkout -q main

    # New tests must fail on main's code: a change to Greeter whose new test
    # fails without it passes, and a new test that passes without it is reported.
    write_greeter 'return "Hi, " + name;'
    commit_all "greeter"
    git checkout -q -b gate
    write_greeter 'return "Hello, " + name + "!";'
    write_greeter_test GreeterTest greetsWithHello 'Assertions.assertEquals("Hello, Ada!", Greeter.greet("Ada"));'
    commit_all "greet with hello"
    in_sandbox harness-verify || fail "$v: verify failed with a new test that fails on main"
    write_greeter_test GreeterNameTest greetsByName 'Assertions.assertTrue(Greeter.greet("Ada").contains("Ada"));'
    commit_all "a test that passes on main"
    if out="$(in_sandbox harness-verify 2>&1)"; then echo "$out"; fail "$v: verify passed with a new test that passes on main"; fi
    grep -q 'GreeterNameTest#greetsByName' <<<"$out" || { echo "$out"; fail "$v: the test that passes on main wasn't reported"; }
    refute grep -q greetsWithHello <<<"$out"
    git checkout -q main
  else
    commit_all "initial"
    expect_failed build   # base has no default build
  fi
  # .harness/verify overrides the default build and runs in the fixed environment.
  # shellcheck disable=SC2016 # expanded in the sandbox
  echo 'test "$TZ" = UTC && test "$LANG" = C.UTF-8 && test -n "$SOURCE_DATE_EPOCH"' > .harness/verify
  commit_all "harness verify"
  in_sandbox harness-verify || fail "$v: verify failed with a passing .harness/verify"
  # Uncommitted changes count; files .gitignore excludes don't.
  echo 'exit 1' > .harness/verify
  refute in_sandbox harness-verify
  git checkout -q -- .harness/verify
  printf 'ignored.txt\n' >> .gitignore && printf 'token = ghp_%s\n' 0123456789abcdefABCDEF0123456789abcd > ignored.txt
  commit_all "ignore"
  git checkout -q -b ignored && printf 'token = ghp_%s\n' fedcba9876543210FEDCBA9876543210dcba > ignored.txt
  in_sandbox harness-verify || fail "$v: verify included a git-ignored file"
  git checkout -q main
  test_ship
}

ship() { in_sandbox "PATH=/workspace/.fake:\$PATH FAKE_VERDICT=$1 harness-ship REQ-001"; }

# /build starts only with an approved plan, and /ship merges req/<ID> into
# main only when the plan is approved (on main),
# everything is committed, and the checks and a fresh review pass. A stand-in
# for claude gives the review's verdict.
test_ship() {
  mkdir -p docs/requirements docs/plans .fake
  printf '# REQ-001: test\n\n## Acceptance criteria\n- AC-1: it works\n' > docs/requirements/REQ-001.md
  cat > .fake/claude <<'FAKE'
#!/bin/sh
case "$(cat)" in
  *"judge of /review's council"*) echo "VERDICT: $FAKE_VERDICT" ;;
  *) echo "No findings." ;;
esac
FAKE
  chmod +x .fake/claude
  echo .fake/ >> .gitignore
  # A knowledge topic covering src/, with a check that fails on FORBIDDEN.
  mkdir -p docs/knowledge/style/checks
  printf -- '---\ndescription: test topic\napplies-to: src/*\n---\n# style\n' > docs/knowledge/style/README.md
  echo '! grep -rq FORBIDDEN src 2>/dev/null' > docs/knowledge/style/checks/no-forbidden.sh
  commit_all "requirement and knowledge"
  # /build won't start without an approved plan; then it switches to req/REQ-001.
  refute in_sandbox "harness-build REQ-001"
  echo '# Plan: test REQ-001-AC-1' > docs/plans/REQ-001.md && commit_all "approve plan"   # merged into main
  in_sandbox "harness-build REQ-001" >/dev/null || fail "build didn't start with an approved plan"
  [ "$(git branch --show-current)" = req/REQ-001 ] || fail "build didn't switch to req/REQ-001"
  # On req/REQ-001 each acceptance criterion needs a reference outside docs/
  # (the plan's doesn't count); an uncommitted one counts.
  expect_failed acceptance-criteria
  echo 'REQ-001-AC-1' > covers-ac-1.txt
  in_sandbox harness-verify >/dev/null || fail "verify failed with AC-1 referenced"
  in_sandbox "$TOPIC_HOOK_CHECK" || fail "the knowledge topic wasn't disclosed once on the first edit"
  # Topic checks come from main, so weakening one on the branch doesn't help,
  # and /ship refuses a build branch that changes docs/knowledge/.
  mkdir -p src && echo FORBIDDEN > src/x.txt && echo true > docs/knowledge/style/checks/no-forbidden.sh
  commit_all "break the topic"
  expect_failed "topic: style/no-forbidden"
  refute ship pass
  rm src/x.txt && git checkout -q main -- docs/knowledge && commit_all "undo"
  echo change > change.txt
  commit_all "change"
  echo dirty > dirty.txt && refute ship pass && rm dirty.txt   # uncommitted changes
  refute ship fail                                  # the review finds something blocking
  ship pass || fail "ship didn't merge an approved, passing change"
  [ "$(git branch --show-current)" = main ] || fail "ship didn't leave main checked out"
  grep -q 'Ship REQ-001' <<<"$(git log --oneline -1)" || fail "ship didn't merge req/REQ-001 into main"
}

test_variant() {
  local v="$1" repo="$work/sf-e2e-$1" out digest
  echo "--- e2e: $v"
  mkdir "$repo" && cd "$repo" && git init -q -b main
  git config user.name e2e && git config user.email e2e@example.com

  sh "$SRC/installer/install.sh" --image "$PREFIX" --variant "$v" --version "$TAG"
  test -x harnessw || fail "$v: harnessw not installed"
  test ! -e docs || fail "$v: the installer wrote docs/ into the repository"
  grep -qx "variant=$v" .harness/wrapper.properties || fail "$v: variant not pinned"
  digest="$(sed -n 's/^digest=//p' .harness/wrapper.properties)"

  out="$(./harnessw version)"
  grep -q "$v .*@$digest" <<<"$out" || fail "$v: version printed '$out'"

  out="$(./harnessw doctor 2>&1)" || { echo "$out"; fail "$v: doctor failed"; }
  grep -q 'harnessw: ok' <<<"$out" || { echo "$out"; fail "$v: doctor didn't report ok"; }

  out="$(./harnessw -- --version 2>&1)" || { echo "$out"; fail "$v: launch failed"; }
  grep -q '(Claude Code)' <<<"$out" || { echo "$out"; fail "$v: launch didn't run Claude Code"; }
  # A subscription token works instead of an API key.
  ANTHROPIC_API_KEY='' CLAUDE_CODE_OAUTH_TOKEN=e2e-dummy ./harnessw -- --version >/dev/null \
    || fail "$v: launch with CLAUDE_CODE_OAUTH_TOKEN failed"

  mkdir .githooks && git config core.hooksPath .githooks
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

# Installing into an unpinned Gradle project pins it, so verify passes.
test_gradle_setup() {
  local repo="$work/sf-e2e-gradle"
  echo "--- e2e: java setup on a Gradle project"
  mkdir -p "$repo/src/test/java/e2e" && cd "$repo" && git init -q -b main
  echo 'rootProject.name = "hello"' > settings.gradle.kts
  cat > build.gradle.kts <<'GRADLE'
plugins { java }
repositories { mavenCentral() }
dependencies {
  testImplementation(platform("org.junit:junit-bom:6.1.3"))
  testImplementation("org.junit.jupiter:junit-jupiter")
  testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}
tasks.test { useJUnitPlatform() }
GRADLE
  cat > src/test/java/e2e/HelloTest.java <<'JAVA'
package e2e;
class HelloTest { @org.junit.jupiter.api.Test void runs() {} }
JAVA
  sh "$SRC/installer/install.sh" --image "$PREFIX" --variant java --version "$TAG"
  test -f gradle/verification-metadata.xml || fail "install didn't pin the Gradle dependencies"
  HARNESS_ALLOW_PROTECTED_CHANGES=1 in_sandbox harness-verify || fail "verify failed on a Gradle project the installer pinned"
  printf '.gradle/\nbuild/\n' > .gitignore
  commit_all "gradle project"
  test_mutation_testing
  cd "$SRC"
  echo "--- ok: java setup on a Gradle project"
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
test_gradle_setup
echo "All end-to-end tests passed."
