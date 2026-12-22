#!/bin/sh
# Install the software-factory sandbox wrapper (harnessw) in a git repository,
# or change the sandbox it's pinned to. Run from inside the repository:
#
#   curl -fsSL https://raw.githubusercontent.com/bridgeside-dev/software-factory/main/installer/install.sh | sh -s -- --variant java
#
# Options: --variant NAME (default: base), --version V (default: latest),
#          --image PREFIX (default: ghcr.io/bridgeside-dev/software-factory)
#
# Before pinning, the image's build provenance is verified with a logged-in gh
# CLI or with cosign (2.5 or later). If neither is available it only warns,
# unless HARNESS_REQUIRE_SIGNATURE=1.
#
# Everything is inside main(), which runs only once the whole script has been
# downloaded, so a truncated download can't run partially.
set -eu

# Don't let Docker add its own hints ("What's next: ...") to our output.
export DOCKER_CLI_HINTS=false

OFFICIAL_IMAGE=ghcr.io/bridgeside-dev/software-factory
SIGNER_REPO=bridgeside-dev/software-factory
# Releases are built by publish-sandbox.yml from vX.Y.Z tags. This is the
# identity in their signing certificate.
SIGNER_IDENTITY='^https://github\.com/bridgeside-dev/software-factory/\.github/workflows/publish-sandbox\.yml@refs/tags/v[0-9]+\.[0-9]+\.[0-9]+$'

say() { printf '%s\n' "$*" >&2; }
die() { printf 'install: %s\n' "$*" >&2; exit 1; }

# verify REF: check the build provenance of REF (image@digest). Returns 0 if
# verified, 1 if verification failed (its output is shown), 2 if there's no
# tool to check it with.
verify() {
  if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
    out="$(gh attestation verify "oci://$1" --repo "$SIGNER_REPO" --cert-identity-regex "$SIGNER_IDENTITY" 2>&1)"
  elif command -v cosign >/dev/null 2>&1; then
    out="$(cosign verify-attestation --new-bundle-format=true --type slsaprovenance1 \
      --certificate-oidc-issuer https://token.actions.githubusercontent.com \
      --certificate-identity-regexp "$SIGNER_IDENTITY" "$1" 2>&1)"
  else
    return 2
  fi || { printf '%s\n' "$out" >&2; return 1; }
}

main() {
  image="$OFFICIAL_IMAGE"
  variant=base
  version=latest
  while [ $# -gt 0 ]; do
    case "$1" in
      --variant) [ $# -ge 2 ] || die "--variant needs a value"; variant="$2"; shift 2 ;;
      --version) [ $# -ge 2 ] || die "--version needs a value"; version="$2"; shift 2 ;;
      --image)   [ $# -ge 2 ] || die "--image needs a value"; image="$2"; shift 2 ;;
      *) die "unknown option: $1" ;;
    esac
  done

  root="$(git rev-parse --show-toplevel 2>/dev/null)" || die "run this from inside a git repository"
  docker info >/dev/null 2>&1 || die "cannot reach Docker; is Docker Desktop running?"

  digest="$(docker buildx imagetools inspect "$image/$variant:$version" --format '{{.Manifest.Digest}}' 2>/dev/null)" \
    || die "could not find $image/$variant:$version"
  ref="$image/$variant@$digest"

  # Only the official images are signed.
  if [ "$image" = "$OFFICIAL_IMAGE" ]; then
    if verify "$ref"; then result=0; else result=$?; fi
  else
    result=2
  fi
  case "$result" in
    0) ;;
    1) die "the image's signature check FAILED; not pinning $ref" ;;
    *)
      [ "${HARNESS_REQUIRE_SIGNATURE:-0}" != 1 ] || die "can't check the image's signature (HARNESS_REQUIRE_SIGNATURE=1); install cosign or log in to gh"
      say "warning: the image's signature wasn't checked (install cosign or log in to gh to check it)" ;;
  esac

  docker pull -q "$ref" >/dev/null 2>&1 || die "failed to download $ref"
  resolved_version="$(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.version"}}' "$ref")"

  # Copy harnessw out of the pinned image without running it, so the wrapper
  # always matches the sandbox.
  cid="$(docker create "$ref")"
  docker cp "$cid:/opt/harness/wrapper/harnessw" "$root/harnessw" >/dev/null
  docker rm "$cid" >/dev/null
  chmod 0755 "$root/harnessw"

  # Write the pin. Any other settings already in the file (cpus=, memory=, ...)
  # are kept.
  mkdir -p "$root/.harness"
  props="$root/.harness/wrapper.properties"
  if [ ! -f "$props" ]; then
    cat > "$props" <<'EOF'
# Pins the sandbox used by ./harnessw. Change with: ./harnessw pin [VERSION]
# Optional resource limits (docker --cpus / --memory):
# cpus=4
# memory=8g
EOF
  fi
  grep -Ev '^(image|variant|version|digest)=' "$props" > "$props.tmp" || true
  printf 'image=%s\nvariant=%s\nversion=%s\ndigest=%s\n' "$image" "$variant" "$resolved_version" "$digest" >> "$props.tmp"
  mv "$props.tmp" "$props"

  # Let the variant pin the project's build tool and dependencies where they
  # aren't yet (for java: wrapper checksums, Gradle verification metadata), so
  # the checks (/verify) pass. It runs in the sandbox, like a session.
  linux=""
  if [ "$(uname -s)" = Linux ]; then linux="-e HARNESS_UID=$(id -u) -e HARNESS_GID=$(id -g)"; fi
  # shellcheck disable=SC2086 # $linux is word-split on purpose
  docker run --rm --cap-add=NET_ADMIN --cap-add=NET_RAW --security-opt=no-new-privileges $linux \
      -v "harness-cache-$variant:/cache" -v "$root:/workspace" -w /workspace "$ref" \
      bash -c 'if [ -x /usr/local/lib/harness/setup ]; then exec /usr/local/lib/harness/setup; fi' >&2 \
    || say "warning: couldn't pin the project's dependencies; /verify will say what's missing"

  if [ ! -d "$root/docs/requirements" ]; then
    mkdir -p "$root/docs/requirements"
    cat > "$root/docs/requirements/README.md" <<'EOF'
# Requirements

A requirement says what the code must do, and how you'll know it's done (its
acceptance criteria: things that must be true, written so they can be
tested). There's one file per requirement, named by its ID, e.g. REQ-001.md.
People write these; the agent can't change them.

    # REQ-001: <title>

    Why it's needed, and any context.

    ## Acceptance criteria
    - <something that must be true, and can be tested>

In a Claude session: /plan REQ-001 writes docs/plans/REQ-001.md on a branch,
and merging that plan into main approves it. /build REQ-001 implements the
approved plan, /review REQ-001 writes docs/reviews/REQ-001.md, and
/ship REQ-001 merges the work into main once the checks and a fresh review pass.
EOF
  fi

  if [ ! -d "$root/docs/knowledge" ]; then
    mkdir -p "$root/docs/knowledge"
    cat > "$root/docs/knowledge/README.md" <<'EOF'
# Knowledge base

Design decisions and patterns, by topic. Claude reads this index in every
session, and a topic's README.md the first time it edits a file the topic
covers. /plan proposes additions on its branch; merging the plan into main
approves them. Only the version on main is used to check work.

Each topic is a folder:

    <topic>/README.md        front matter, then a summary linking its decisions and patterns:
                               ---
                               description: <one line>
                               applies-to: <path patterns, e.g. src/main/java/**/db/**>
                               ---
    <topic>/decisions/*.md   one decision each: context, decision, why, how it's enforced
    <topic>/patterns/*.md    one pattern each: when to use it, with an example
    <topic>/checks/*.sh      optional: checks /verify runs (exit non-zero to fail)
    <topic>/pmd.xml          optional (java): extra PMD rules

## Topics

None yet.
EOF
  fi

  if [ ! -f "$root/.harness/allowed-domains.txt" ]; then
    cat > "$root/.harness/allowed-domains.txt" <<'EOF'
# Extra domains this repository's sandbox may reach, one per line.
# *.example.com matches subdomains of example.com. Example:
# github.com
EOF
  fi

  say "harnessw: pinned $variant $resolved_version (commit harnessw, .harness/ and docs/)"
}

main "$@"
