#!/usr/bin/env bash
# Update the pinned build inputs of the sandbox images in place:
#   sandbox/base/Dockerfile          OS_IMAGE digest, CLAUDE_CODE_VERSION
#   sandbox/variants/java/Dockerfile JDK_IMAGE digest, MAVEN_VERSION/SHA512,
#                                    GRADLE_VERSION/SHA256
# Image digests are refreshed for the same tag. Prints one Markdown list item
# per changed value and nothing when everything is current.
# Needs curl, jq and docker buildx.
#   .github/scripts/update-pins.sh
set -euo pipefail

cd "$(dirname "$0")/../.."
BASE=sandbox/base/Dockerfile
JAVA=sandbox/variants/java/Dockerfile

die() { echo "update-pins: $*" >&2; exit 1; }
fetch() { curl -fsSL --retry 3 "$1"; }

# Current value of `ARG <name>=<value>` in a Dockerfile.
get_arg() {
  local value
  value="$(sed -n "s/^ARG $2=//p" "$1")"
  [ -n "$value" ] || die "ARG $2 not found in $1"
  printf '%s\n' "$value"
}

# Set `ARG <name>=<value>` in a Dockerfile. The new value must match a regex,
# so nothing unexpected from upstream lands in the file (or the PR body).
set_arg() {
  local file="$1" name="$2" value="$3" pattern="$4" old tmp
  [[ "$value" =~ ^${pattern}$ ]] || die "unexpected $name from upstream: '$value'"
  old="$(get_arg "$file" "$name")"
  [ "$old" = "$value" ] && return 0
  tmp="$(mktemp)"
  awk -v name="$name" -v value="$value" \
    'index($0, "ARG " name "=") == 1 { $0 = "ARG " name "=" value } { print }' \
    "$file" > "$tmp"
  cat "$tmp" > "$file"
  rm -f "$tmp"
  echo "- \`$name\`: \`$old\` → \`$value\`"
}

# Refresh the digest of an `ARG <name>=<image>:<tag>@sha256:...`, keeping the tag.
update_image() {
  local file="$1" name="$2" ref digest
  ref="$(get_arg "$file" "$name")"
  ref="${ref%@*}"
  digest="$(docker buildx imagetools inspect "$ref" --format '{{.Manifest.Digest}}')"
  set_arg "$file" "$name" "$ref@$digest" '[a-z0-9./_-]+:[A-Za-z0-9._-]+@sha256:[0-9a-f]{64}'
}

update_image "$BASE" OS_IMAGE
update_image "$JAVA" JDK_IMAGE

# Claude Code: the current stable release.
set_arg "$BASE" CLAUDE_CODE_VERSION \
  "$(fetch https://downloads.claude.ai/claude-code-releases/stable)" '[0-9]+\.[0-9]+\.[0-9]+'

# Maven: the latest 3.9.x on the Apache CDN, with its published sha512.
maven="$(fetch https://dlcdn.apache.org/maven/maven-3/ \
  | grep -oE 'href="3\.9\.[0-9]+/"' | grep -oE '3\.9\.[0-9]+' | sort -V | tail -n 1)"
[ -n "$maven" ] || die "no Maven 3.9.x release found"
maven_sha="$(fetch "https://dlcdn.apache.org/maven/maven-3/$maven/binaries/apache-maven-$maven-bin.tar.gz.sha512" \
  | awk '{ print $1 }')"
set_arg "$JAVA" MAVEN_VERSION "$maven" '3\.9\.[0-9]+'
set_arg "$JAVA" MAVEN_SHA512 "$maven_sha" '[0-9a-f]{128}'

# Gradle: the current release, with the sha256 from its checksum URL.
gradle_json="$(fetch https://services.gradle.org/versions/current)"
gradle="$(jq -er .version <<<"$gradle_json")"
gradle_sum_url="$(jq -er .checksumUrl <<<"$gradle_json")"
[[ "$gradle_sum_url" == https://services.gradle.org/* ]] || die "unexpected Gradle checksum URL: $gradle_sum_url"
gradle_sha="$(fetch "$gradle_sum_url" | awk '{ print $1 }')"
set_arg "$JAVA" GRADLE_VERSION "$gradle" '[0-9]+\.[0-9]+(\.[0-9]+)?'
set_arg "$JAVA" GRADLE_SHA256 "$gradle_sha" '[0-9a-f]{64}'
