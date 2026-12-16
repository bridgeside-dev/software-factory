#!/usr/bin/env bash
# Fails if the change adds anything that looks like a secret (a key, token or
# password), using gitleaks on the added lines.
set -euo pipefail
/usr/local/lib/harness/diff-lines + \
  | gitleaks stdin --no-banner --no-color --redact --verbose --log-level error
