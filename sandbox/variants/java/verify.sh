#!/usr/bin/env bash
# Default deterministic checks for the java variant (run by harness-verify):
# Maven `verify` or Gradle `check`, in batch mode, with no test retries and no
# build cache. Uses the repository's ./mvnw or ./gradlew if present.
set -euo pipefail

# Check the file's mode bits: `test -x` can report non-executable files as
# executable on some bind mounts (e.g. Docker Desktop).
has_exec_bit() { [ -f "$1" ] && [ -n "$(find "$1" -maxdepth 0 -perm -u+x)" ]; }

export JAVA_TOOL_OPTIONS="${JAVA_TOOL_OPTIONS:-} -Duser.timezone=UTC -Dfile.encoding=UTF-8"

if [ -f pom.xml ]; then
  mvn=mvn
  if has_exec_bit ./mvnw; then mvn=./mvnw; fi
  set -x
  exec "$mvn" -B -ntp --strict-checksums \
    -Dsurefire.rerunFailingTestsCount=0 -Dfailsafe.rerunFailingTestsCount=0 \
    verify
fi

for f in settings.gradle.kts settings.gradle build.gradle.kts build.gradle; do
  if [ -f "$f" ]; then
    gradle=gradle
    if has_exec_bit ./gradlew; then gradle=./gradlew; fi
    set -x
    exec "$gradle" --no-daemon --no-build-cache --console=plain check
  fi
done

echo "java verify: no pom.xml or Gradle build at the repository root; add .harness/verify" >&2
exit 2
