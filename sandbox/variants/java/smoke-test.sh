#!/usr/bin/env bash
# Run inside the java sandbox by sandbox/test.sh.
set -euo pipefail
java -version
mvn -v
gradle --version --quiet >/dev/null
test -w "$HOME/.m2" && test -w "$HOME/.gradle"
curl -sS --max-time 10 -o /dev/null https://repo.maven.apache.org/maven2/
