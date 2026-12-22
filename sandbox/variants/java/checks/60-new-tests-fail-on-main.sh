#!/usr/bin/env bash
# Fails if a test the change adds passes without the change's code: such a
# test can't be testing the change. When the change adds JUnit tests (@Test
# methods in Java or Kotlin under src/test/) and changes code under src/main/,
# it takes main's code (where the branch left main), puts the change's test
# files on top, builds that in a temporary copy, and runs the tests. Every
# added test must fail there; one that doesn't compile or run counts as
# failing, since it can't pass without the new code. Tests the change only
# modifies aren't checked, and neither is a change to tests alone, which may
# test behaviour that already exists.
set -euo pipefail
changes="${HARNESS_CHANGES:-/harness}"
grep -qE '(^|/)src/main/' "$changes/changed-files" || exit 0

# The added tests, as <class>#<method>: the first method declared after an
# added @Test, named by its file.
added="$(/usr/local/lib/harness/diff-lines + | awk -F'\t' '
  $1 !~ /(^|\/)src\/test\/.*\.(java|kt)$/ { next }
  { line = substr($0, length($1) + 2) }
  line ~ /@Test([^A-Za-z]|$)/ { pending[$1] = 1 }
  pending[$1] && match(line, /(void|fun)[ \t]+(`[^`]+`|[A-Za-z_$][A-Za-z0-9_$]*)/) {
    name = substr(line, RSTART, RLENGTH); sub(/^(void|fun)[ \t]+/, "", name); gsub(/`/, "", name)
    class = $1; sub(/.*\//, "", class); sub(/\.[a-z]+$/, "", class)
    print class "#" name; pending[$1] = 0
  }' | sort -u)"
[ -n "$added" ] || exit 0

# main's code with the change's test files (added, changed or deleted) on top,
# in a copy, so the working tree isn't touched.
base="$(git merge-base "$(/usr/local/lib/harness/approved-ref)" HEAD)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
git archive "$base" | tar -x -C "$tmp"
grep -E '(^|/)src/test/' "$changes/changed-files" | while read -r file; do
  rm -rf "${tmp:?}/$file"
  if [ -e "$file" ]; then mkdir -p "$tmp/$(dirname "$file")" && cp -p "$file" "$tmp/$file"; fi
done

# The same build as the build check. It fails when tests fail, as they should
# here, so its status is ignored: the test reports say what passed.
(cd "$tmp" && bash /usr/local/lib/harness/checks/90-build.sh) >/dev/null 2>&1 || true

# The tests that passed, from the JUnit XML reports Maven and Gradle write
# (TEST-*.xml): a <testcase> without a <failure>, <error> or <skipped>.
passed="$(find "$tmp" -name 'TEST-*.xml' -exec awk '
  function attr(n) { return match($0, " " n "=\"[^\"]*\"") ? substr($0, RSTART + length(n) + 3, RLENGTH - length(n) - 4) : "" }
  /<testcase / {
    class = attr("classname"); sub(/.*\./, "", class); sub(/\$.*/, "", class)   # e2e.GreeterTest$Nested -> GreeterTest
    name = attr("name"); sub(/[(\[].*/, "", name)                              # greets() -> greets
    ok = 1; open = 1
  }
  /<(failure|error|skipped)[ >\/]/ { ok = 0 }
  open && /<testcase [^>]*\/>|<\/testcase>/ { if (ok) print class "#" name; open = 0 }
' {} + | sort -u)"

if passing="$(comm -12 <(printf '%s\n' "$added") <(printf '%s\n' "$passed") | grep .)"; then
  echo "these new tests pass without the change's code, so they don't test it:"
  printf '%s\n' "$passing" | sed 's/^/  /'
  echo "make each one fail without the change; a test of behaviour that already exists belongs in a change of its own"
  exit 1
fi
