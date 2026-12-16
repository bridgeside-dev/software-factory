#!/usr/bin/env bash
# The java variant's default build check: Maven `verify` or Gradle `check`
# (with ./mvnw or ./gradlew if present), with no test retries. It runs twice:
#   1. with network access, so the build can download what it needs;
#   2. from clean, offline and with no proxy, so nothing can reach the network.
# The second run proves the build and tests don't depend on the network, and
# that they pass twice.
set -euo pipefail

has_exec_bit() { [ -f "$1" ] && [ -n "$(find "$1" -maxdepth 0 -perm -u+x)" ]; }

if [ -f pom.xml ]; then
  mvn=mvn
  if has_exec_bit ./mvnw; then mvn=./mvnw; fi
  build() {
    "$mvn" -B -ntp --strict-checksums \
      -Dsurefire.rerunFailingTestsCount=0 -Dfailsafe.rerunFailingTestsCount=0 "$@" verify
  }
  offline=-o
elif ls settings.gradle* build.gradle* >/dev/null 2>&1; then
  gradle=gradle
  if has_exec_bit ./gradlew; then gradle=./gradlew; fi
  build() { "$gradle" --no-daemon --no-build-cache --console=plain "$@" check; }
  offline=--offline
else
  echo "no pom.xml or Gradle build at the repository root; add .harness/verify"
  exit 1
fi

# Both runs include `clean`, so the first downloads everything the second needs.
export JAVA_TOOL_OPTIONS="${JAVA_TOOL_OPTIONS:-} -Duser.timezone=UTC -Dfile.encoding=UTF-8"
build clean

echo "--- again: from clean, offline"
unset HTTP_PROXY HTTPS_PROXY http_proxy https_proxy
export JAVA_TOOL_OPTIONS="-Duser.timezone=UTC -Dfile.encoding=UTF-8"   # drops the JVM proxy settings
build "$offline" clean
