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

OFFICIAL_IMAGE=ghcr.io/bridgeside-dev/software-factory
SIGNER_REPO=bridgeside-dev/software-factory
# Releases are built by publish-sandbox.yml from vX.Y.Z tags. This is the
# identity in their signing certificate.
SIGNER_IDENTITY='^https://github\.com/bridgeside-dev/software-factory/\.github/workflows/publish-sandbox\.yml@refs/tags/v[0-9]+\.[0-9]+\.[0-9]+$'

say() { printf '%s\n' "$*" >&2; }
die() { printf 'install: %s\n' "$*" >&2; exit 1; }

# verify REF: check the build provenance of REF (image@digest). Returns 0 if
# verified, 1 if verification failed, 2 if there's no tool to check it with.
verify() {
  if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
    gh attestation verify "oci://$1" --repo "$SIGNER_REPO" --cert-identity-regex "$SIGNER_IDENTITY" >&2 || return 1
  elif command -v cosign >/dev/null 2>&1; then
    cosign verify-attestation --new-bundle-format=true --type slsaprovenance1 \
      --certificate-oidc-issuer https://token.actions.githubusercontent.com \
      --certificate-identity-regexp "$SIGNER_IDENTITY" "$1" >/dev/null || return 1
  else
    return 2
  fi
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

  say "Resolving $image/$variant:$version ..."
  digest="$(docker buildx imagetools inspect "$image/$variant:$version" --format '{{.Manifest.Digest}}')" \
    || die "could not find $image/$variant:$version"
  ref="$image/$variant@$digest"

  # Only the official images are signed.
  if [ "$image" = "$OFFICIAL_IMAGE" ]; then
    say "Verifying provenance of $ref ..."
    if verify "$ref"; then result=0; else result=$?; fi
  else
    result=2
  fi
  case "$result" in
    0) say "  verified" ;;
    1) die "provenance verification FAILED for $ref" ;;
    *)
      [ "${HARNESS_REQUIRE_SIGNATURE:-0}" != 1 ] || die "cannot verify $ref (HARNESS_REQUIRE_SIGNATURE=1); install cosign or log in to gh"
      say "WARNING: pinning $ref without verifying it (install cosign or log in to gh)" ;;
  esac

  say "Pulling $ref ..."
  docker pull -q "$ref" >/dev/null || die "failed to pull $ref"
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

  if [ ! -f "$root/.harness/allowed-domains.txt" ]; then
    cat > "$root/.harness/allowed-domains.txt" <<'EOF'
# Extra domains this repository's sandbox may reach, one per line.
# *.example.com matches subdomains of example.com. Example:
# github.com
EOF
  fi

  say ""
  say "Installed harnessw: $variant $resolved_version"
  say "Next: git add harnessw .harness && git commit -m 'Add software-factory sandbox'"
  say "Then: export CLAUDE_CODE_OAUTH_TOKEN=... (from: claude setup-token) && ./harnessw"
}

main "$@"
