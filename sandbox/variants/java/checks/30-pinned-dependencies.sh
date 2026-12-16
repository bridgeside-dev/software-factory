#!/usr/bin/env bash
# Fails if the build tool or the dependencies aren't pinned, so the same
# commit could build with different code on another day.
set -euo pipefail
failed=0
problem() { echo "$*"; failed=1; }

if [ -f gradlew ] && ! grep -q '^distributionSha256Sum=' gradle/wrapper/gradle-wrapper.properties 2>/dev/null; then
  problem "gradle/wrapper/gradle-wrapper.properties needs distributionSha256Sum (the Gradle distribution's checksum)"
fi
if [ -f mvnw ] && ! grep -q '^distributionSha256Sum=' .mvn/wrapper/maven-wrapper.properties 2>/dev/null; then
  problem ".mvn/wrapper/maven-wrapper.properties needs distributionSha256Sum (the Maven distribution's checksum)"
fi

# Gradle: dependency checksums (verification metadata) or lock files.
if ls settings.gradle* build.gradle* >/dev/null 2>&1 && [ ! -f gradle/verification-metadata.xml ] \
    && [ -z "$(find . -name gradle.lockfile -not -path '*/build/*' -print -quit)" ]; then
  problem "Gradle dependencies aren't pinned: add gradle/verification-metadata.xml (./gradlew --write-verification-metadata sha256 check) or dependency lock files"
fi

# Maven: no SNAPSHOT or version-range dependencies, checked by the enforcer plugin.
if [ -f pom.xml ] && ! out="$(mvn -B -ntp -q org.apache.maven.plugins:maven-enforcer-plugin:3.7.0:enforce \
    -Drules=requireReleaseDeps,banDynamicVersions 2>&1)"; then
  problem "Maven dependencies aren't pinned (no SNAPSHOTs or version ranges):"
  problem "$out"
fi
exit "$failed"
