#!/usr/bin/env bash
# Run inside the java sandbox by sandbox/test.sh.
set -euo pipefail
java -version
mvn -v
gradle --version --quiet >/dev/null
test -w /cache
curl -sS --max-time 10 -o /dev/null https://repo.maven.apache.org/maven2/
# ./gradlew's download of a Gradle distribution, following its redirects.
curl -fsIL --max-time 30 -o /dev/null https://services.gradle.org/distributions/gradle-9.9.4-bin.zip

# Dependency resolution through the egress proxy, with an empty local repo.
tmp="$(mktemp -d)"
mvn -B -q -Dmaven.repo.local="$tmp/m2" dependency:get -Dartifact=org.slf4j:slf4j-api:2.0.17
test -f "$tmp/m2/org/slf4j/slf4j-api/2.0.17/slf4j-api-2.0.17.jar"

mkdir "$tmp/gradle"
cat > "$tmp/gradle/build.gradle" <<'EOF'
plugins { id 'java' }
repositories { mavenCentral() }
dependencies { implementation 'org.slf4j:slf4j-api:2.0.17' }
tasks.register('resolve') { doLast { println configurations.runtimeClasspath.files*.name } }
EOF
touch "$tmp/gradle/settings.gradle"
out="$(cd "$tmp/gradle" && gradle -q --no-daemon --no-configuration-cache -g "$tmp/gradle-home" resolve)"
grep -q slf4j-api-2.0.17.jar <<<"$out"
rm -rf "$tmp"
