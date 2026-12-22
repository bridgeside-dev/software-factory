#!/usr/bin/env bash
# Mutation testing with PIT (https://pitest.org): PIT makes small deliberate
# bugs ("mutants": a flipped comparison, a removed call, a changed return
# value) in the production classes the change touches, and runs the tests
# against each one. A mutant that makes a test fail is "killed"; one that
# doesn't "survives", meaning the tests wouldn't catch that bug.
#
# Fails if the tests kill fewer than 80% of the mutants, listing the
# survivors. Not 100%: some mutants don't change what the code does, so no
# test can kill them.
#
# PIT runs from the image (/opt/pitest), on the root project's classes and
# test classpath as compiled by Maven or Gradle, so the project's build files
# don't need to mention it. Its report goes to a temporary directory.
set -euo pipefail
threshold=80

# The production classes the change touches, and the classes nested in them.
classes=()
while IFS= read -r file; do
  if [ -f "$file" ]; then
    class="${file#src/main/java/}"; class="${class%.java}"; class="${class//\//.}"
    classes+=("$class" "$class\$*")
  fi
done < <(grep -E '^src/main/java/.+\.java$' "${HARNESS_CHANGES:-/harness}/changed-files" \
  | grep -vE '(package|module)-info\.java$')
if [ "${#classes[@]}" = 0 ]; then exit 0; fi

tmp="$(mktemp -d)"
if [ -f pom.xml ]; then
  mvn=(mvn)
  if [ -f mvnw ]; then mvn=(sh ./mvnw); fi
  "${mvn[@]}" -B -ntp -q test-compile org.apache.maven.plugins:maven-dependency-plugin:3.11.0:build-classpath \
    -Dmdep.outputFile="$tmp/dependencies"
  classpath="target/classes:target/test-classes:$(cat "$tmp/dependencies")"
elif ls settings.gradle* build.gradle* >/dev/null 2>&1; then
  gradle=(gradle)
  if [ -f gradlew ]; then gradle=(sh ./gradlew); fi
  classpath="$("${gradle[@]}" --no-daemon --console=plain -q \
    --init-script /etc/harness/gradle/test-classpath.gradle harnessTestClasspath | tail -n 1)"
else
  exit 0   # PIT needs Maven or Gradle for the classpath; the build check reports the missing build
fi
tr ':' '\n' <<<"$classpath" > "$tmp/classpath"

# PIT runs JUnit 5 and later tests through the JUnit Platform launcher, which
# Maven projects rarely depend on (Surefire brings its own): add the version
# that matches the project's JUnit.
junit="$(sed -n 's|.*/junit-platform-engine-\([^/]*\)\.jar$|\1|p' "$tmp/classpath" | head -n 1)"
if [ -n "$junit" ] && ! grep -q '/junit-platform-launcher-[^/]*\.jar$' "$tmp/classpath"; then
  (cd "$tmp" && mvn -B -ntp -q --strict-checksums org.apache.maven.plugins:maven-dependency-plugin:3.11.0:copy \
    -Dartifact="org.junit.platform:junit-platform-launcher:$junit" -DoutputDirectory="$tmp")
  echo "$tmp/junit-platform-launcher-$junit.jar" >> "$tmp/classpath"
fi

# Every test may kill a mutant, so all are candidates (--targetTests).
if ! java -cp '/opt/pitest/*' org.pitest.mutationtest.commandline.MutationCoverageReport \
    --classPathFile "$tmp/classpath" --sourceDirs src/main/java \
    --targetClasses "$(IFS=,; echo "${classes[*]}")" --targetTests '*' \
    --reportDir "$tmp/report" --outputFormats XML --timestampedReports=false \
    --failWhenNoMutations=false > "$tmp/pit.log" 2>&1; then
  tail -n 40 "$tmp/pit.log"
  exit 1
fi
report="$tmp/report/mutations.xml"
if [ ! -f "$report" ]; then exit 0; fi   # nothing to mutate (an interface, say)

# The report has a line per mutant, with detected='true' if it was killed.
total="$(grep -c '<mutation ' "$report" || true)"
killed="$(grep -c "<mutation detected='true'" "$report" || true)"
if [ $((killed * 100)) -lt $((threshold * total)) ]; then
  echo "the tests kill $killed of the $total mutants ($((killed * 100 / total))%) in the classes the change touches; at least $threshold% must be."
  echo "Add tests that fail with these mutants (SURVIVED: the tests passed; NO_COVERAGE: no test runs that line):"
  grep "<mutation detected='false'" "$report" \
    | sed -E "s|.*status='([A-Z_]+)'.*<mutatedClass>([^<]*)</mutatedClass>.*<lineNumber>([0-9]+)</lineNumber>.*<description>([^<]*)</description>.*|\2 line \3: \4 (\1)|" \
    | sed -e 's/&quot;/"/g' -e "s/&apos;/'/g" -e 's/&lt;/</g' -e 's/&gt;/>/g' -e 's/&amp;/\&/g'
  exit 1
fi
