#!/usr/bin/env bash
# Pins a Java project's build tool and dependencies where they aren't pinned
# yet, so ./harnessw verify's pinned-dependencies check passes. Run in the
# sandbox by the installer (and ./harnessw pin). Leaves existing pins alone.
set -euo pipefail
cd /workspace

# pin_wrapper FILE: add distributionSha256Sum for the wrapper's distributionUrl.
pin_wrapper() {
  local url sum
  if [ ! -f "$1" ] || grep -q '^distributionSha256Sum=' "$1"; then return 0; fi
  url="$(sed -n 's/^distributionUrl=//p' "$1" | sed 's/\\:/:/g')"
  # Gradle publishes the checksum next to the distribution; otherwise hash it.
  sum="$(curl -fsSL "$url.sha256" 2>/dev/null || curl -fsSL "$url" | sha256sum | cut -d ' ' -f 1)"
  echo "distributionSha256Sum=$sum" >> "$1"
  echo "pinned $(basename "$url") in $1"
}
pin_wrapper gradle/wrapper/gradle-wrapper.properties
pin_wrapper .mvn/wrapper/maven-wrapper.properties

# Gradle: record every dependency's checksum in gradle/verification-metadata.xml.
if ls settings.gradle* build.gradle* >/dev/null 2>&1 && [ ! -f gradle/verification-metadata.xml ] \
    && [ -z "$(find . -name gradle.lockfile -not -path '*/build/*' -print -quit)" ]; then
  gradle=(gradle)
  if [ -f gradlew ]; then gradle=(sh ./gradlew); fi
  "${gradle[@]}" --no-daemon --console=plain -q --write-verification-metadata sha256 check
  echo "pinned Gradle dependencies in gradle/verification-metadata.xml"
fi
