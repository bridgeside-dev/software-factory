#!/bin/sh
# Install the software-factory sandbox wrapper in a git repository, or change its pinned version.
#
#   curl -fsSL https://raw.githubusercontent.com/bridgeside-dev/software-factory/main/installer/install.sh | sh
#   curl -fsSL .../install.sh | sh -s -- --variant java --version 1.2.0
#
# Options (or environment variables):
#   --variant NAME   (HARNESS_VARIANT)  sandbox variant; default "base" (use "java" for Java repos)
#   --version V      (HARNESS_VERSION)  image version tag; default "latest"
#   --image PREFIX   (HARNESS_IMAGE)    image prefix; default ghcr.io/bridgeside-dev/software-factory
#
# Before pinning, the image's build provenance is verified with a logged-in gh
# CLI or with cosign. If neither is available it only warns, unless
# HARNESS_REQUIRE_SIGNATURE=1.
#
# Everything is inside main(), which runs only once the whole script has been
# downloaded, so a truncated download cannot run partially.
set -eu

say() { printf '%s\n' "$*" >&2; }
die() { printf 'install: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
Usage: install.sh [--variant NAME] [--version V] [--image PREFIX]
  --variant NAME   sandbox variant (default: base; use java for Java repos)
  --version V      image version tag (default: latest)
  --image PREFIX   image prefix (default: ghcr.io/bridgeside-dev/software-factory)
EOF
}

OFFICIAL_IMAGE=ghcr.io/bridgeside-dev/software-factory
SIGNER_REPO=bridgeside-dev/software-factory
# Releases are built by publish-sandbox.yml from vX.Y.Z tags. This is the
# identity in their signing certificate.
SIGNER_IDENTITY='^https://github\.com/bridgeside-dev/software-factory/\.github/workflows/publish-sandbox\.yml@refs/tags/v[0-9]+\.[0-9]+\.[0-9]+$'

# verify_provenance REF: check the build provenance attestation of REF
# (image@digest) with gh (if logged in) or cosign. Sets SIG_MSG.
# Returns 0 verified, 1 verification failed, 2 no verifier available.
verify_provenance() {
  if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
    verifier=gh
    if sig_out="$(gh attestation verify "oci://$1" --repo "$SIGNER_REPO" \
        --cert-identity-regex "$SIGNER_IDENTITY" 2>&1)"; then
      SIG_MSG="provenance verified with gh"; return 0
    fi
  elif command -v cosign >/dev/null 2>&1; then
    verifier=cosign
    cosign_version="$(cosign version 2>/dev/null | sed -n 's/^GitVersion:[[:space:]]*v\{0,1\}//p')"
    cosign_major="$(printf '%s' "$cosign_version" | cut -d. -f1)"
    cosign_minor="$(printf '%s' "$cosign_version" | cut -d. -f2)"
    case "$cosign_major.$cosign_minor" in
      *[!0-9.]*|.*|*.) SIG_MSG="could not determine the cosign version"; return 2 ;;
    esac
    if [ "$cosign_major" -lt 2 ] || { [ "$cosign_major" -eq 2 ] && [ "$cosign_minor" -lt 5 ]; }; then
      SIG_MSG="cosign $cosign_version is too old to verify GitHub attestations (need >= 2.5)"; return 2
    fi
    if sig_out="$(cosign verify-attestation --new-bundle-format=true --type slsaprovenance1 \
        --certificate-oidc-issuer https://token.actions.githubusercontent.com \
        --certificate-identity-regexp "$SIGNER_IDENTITY" "$1" 2>&1 >/dev/null)"; then
      SIG_MSG="provenance verified with cosign"; return 0
    fi
  else
    SIG_MSG="cannot verify image provenance: install cosign (>= 2.5) or log in to the gh CLI"; return 2
  fi
  SIG_MSG="provenance verification ($verifier) failed for $1:
$(printf '%s\n' "$sig_out" | sed 's/^/    /')"
  return 1
}

# check_signature IMAGE_PREFIX REF: verify REF before pinning it. Fails on a
# bad signature; warns when it can't be checked (fails if
# HARNESS_REQUIRE_SIGNATURE=1). Only the official images are signed.
check_signature() {
  if [ "$1" != "$OFFICIAL_IMAGE" ]; then
    rc=2
    SIG_MSG="cannot verify $1: only images from $OFFICIAL_IMAGE are signed"
  else
    say "Verifying provenance of $2 ..."
    if verify_provenance "$2"; then rc=0; else rc=$?; fi
  fi
  case "$rc" in
    0) say "  $SIG_MSG" ;;
    1) die "$SIG_MSG" ;;
    *)
      [ "${HARNESS_REQUIRE_SIGNATURE:-0}" != 1 ] || die "$SIG_MSG (HARNESS_REQUIRE_SIGNATURE=1)"
      say "WARNING: $SIG_MSG"
      say "WARNING: pinning $2 WITHOUT signature verification" ;;
  esac
}

main() {
  image="${HARNESS_IMAGE:-ghcr.io/bridgeside-dev/software-factory}"
  variant="${HARNESS_VARIANT:-base}"
  version="${HARNESS_VERSION:-latest}"

  while [ $# -gt 0 ]; do
    case "$1" in
      --variant) [ $# -ge 2 ] || die "--variant needs a value"; variant="$2"; shift 2 ;;
      --version) [ $# -ge 2 ] || die "--version needs a value"; version="$2"; shift 2 ;;
      --image)   [ $# -ge 2 ] || die "--image needs a value"; image="$2"; shift 2 ;;
      -h|--help) usage; return 0 ;;
      *) die "unknown option: $1" ;;
    esac
  done

  command -v git >/dev/null 2>&1 || die "git is required"
  root="$(git rev-parse --show-toplevel 2>/dev/null)" || die "run this from inside a git repository"
  command -v docker >/dev/null 2>&1 || die "docker is required (Docker Desktop on macOS)"
  docker info >/dev/null 2>&1 || die "cannot reach the docker daemon; is Docker Desktop running?"

  printf '%s' "$variant" | grep -Eq '^[a-z0-9][a-z0-9-]*$' || die "invalid variant: $variant"

  tag_ref="$image/$variant:$version"
  say "Resolving $tag_ref ..."
  digest="$(docker buildx imagetools inspect "$tag_ref" --format '{{.Manifest.Digest}}' 2>/dev/null)" || die "could not find $tag_ref (unknown variant or version?)"
  printf '%s' "$digest" | grep -Eq '^sha256:[0-9a-f]{64}$' || die "unexpected digest for $tag_ref: '$digest'"
  ref="$image/$variant@$digest"
  check_signature "$image" "$ref"

  say "Pulling $ref ..."
  docker pull -q "$ref" >/dev/null || die "failed to pull $ref"
  label="$(docker image inspect --format '{{index .Config.Labels "dev.harness.variant"}}' "$ref")"
  [ "$label" = "$variant" ] || die "image $ref is variant '$label', expected '$variant'"
  resolved_version="$(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.version"}}' "$ref")"

  # Copy the wrapper out of the pinned image without running it.
  tmp="$(mktemp)"
  cid="$(docker create "$ref")"
  if ! docker cp "$cid:/opt/harness/wrapper/harnessw" "$tmp" >/dev/null; then
    docker rm "$cid" >/dev/null
    rm -f "$tmp"
    die "could not extract harnessw from $ref"
  fi
  docker rm "$cid" >/dev/null
  head -n 1 "$tmp" | grep -q '^#!/bin/sh' || { rm -f "$tmp"; die "extracted harnessw looks wrong"; }

  mkdir -p "$root/.harness"
  # Keep the repository's resource limits; otherwise write commented-out examples.
  cpus_line="# cpus=4"
  memory_line="# memory=8g"
  if [ -f "$root/.harness/wrapper.properties" ]; then
    cpus="$(sed -n 's/^cpus=//p' "$root/.harness/wrapper.properties" | tail -n 1 | tr -d '[:space:]')"
    memory="$(sed -n 's/^memory=//p' "$root/.harness/wrapper.properties" | tail -n 1 | tr -d '[:space:]')"
    [ -z "$cpus" ] || cpus_line="cpus=$cpus"
    [ -z "$memory" ] || memory_line="memory=$memory"
  fi
  cat > "$root/.harness/wrapper.properties" <<EOF
# Pins the software-factory sandbox used by ./harnessw.
# Change with: ./harnessw pin [VERSION] [--variant NAME]
image=$image
variant=$variant
version=$resolved_version
digest=$digest
# Sandbox resource limits (docker --cpus / --memory); unset means no limit.
# HARNESS_CPUS / HARNESS_MEMORY override them.
$cpus_line
$memory_line
EOF
  if [ ! -f "$root/.harness/allowed-domains.txt" ]; then
    cat > "$root/.harness/allowed-domains.txt" <<'EOF'
# Extra domains this repository's sandbox may reach (one per line, no wildcards).
# Applied when the sandbox starts. Example:
# github.com
EOF
  fi
  mv "$tmp" "$root/harnessw"
  chmod 0755 "$root/harnessw"

  say ""
  say "Installed harnessw: variant=$variant version=$resolved_version"
  say "  digest $digest"
  say ""
  say "Next steps:"
  say "  git add harnessw .harness && git commit -m 'Add software-factory sandbox'"
  say "  export ANTHROPIC_API_KEY=...   # then:"
  say "  ./harnessw"
}

main "$@"
