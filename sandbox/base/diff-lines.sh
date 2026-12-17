#!/usr/bin/env bash
# diff-lines + | -: print "<file><TAB><line>" for every added (+) or removed
# (-) line in /harness/changes.diff. Used by the checks that look at changes.
set -euo pipefail
awk -v sign="$1" '
  /^--- /   { old = substr($0, 7); next }                     # --- a/<path>
  /^\+\+\+ / { new = substr($0, 7); file = ($0 == "+++ /dev/null") ? old : new; next }
  /^@@/     { next }
  substr($0, 1, 1) == sign { print file "\t" substr($0, 2) }
' "${HARNESS_CHANGES:-/harness}/changes.diff"
