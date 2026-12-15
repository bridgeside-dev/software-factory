#!/bin/sh
# Install (or upgrade) the software-factory sandbox wrapper in a git repository.
#
#   curl -fsSL https://raw.githubusercontent.com/bridgeside-dev/software-factory/main/installer/install.sh | sh
#   curl -fsSL .../install.sh | sh -s -- --variant java --version 2026.12.15-42
#
# Options (or environment variables):
#   --variant NAME   (HARNESS_VARIANT)  sandbox variant; detected from the repo if unset
#   --version V      (HARNESS_VERSION)  image version tag; default "latest"
#   --image PREFIX   (HARNESS_IMAGE)    image prefix; default ghcr.io/bridgeside-dev/software-factory
#   --with-github-workflow (HARNESS_GITHUB_WORKFLOW=1)
#                    also install .github/workflows/harness-issue.yml (issue -> PR)
#
# The resolved digest's build provenance is verified with `gh attestation
# verify` before it is pinned. Without an authenticated gh this only warns,
# unless HARNESS_REQUIRE_SIGNATURE=1. HARNESS_SIGNER_REPO (owner/repo) overrides
# the repository whose publish-sandbox.yml must have signed the image.
#
# Everything is inside main(), which runs only once the whole script has been
# downloaded, so a truncated download cannot run partially.
set -eu

say() { printf '%s\n' "$*" >&2; }
die() { printf 'install: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
Usage: install.sh [--variant NAME] [--version V] [--image PREFIX] [--with-github-workflow]
  --variant NAME   sandbox variant (default: detected from the repository)
  --version V      image version tag (default: latest)
  --image PREFIX   image prefix (default: ghcr.io/bridgeside-dev/software-factory)
  --with-github-workflow
                   also install .github/workflows/harness-issue.yml, which turns
                   issues labelled `harness` into pull requests
EOF
}

detect_variant() {
  root="$1"
  if [ -f "$root/.harness/wrapper.properties" ]; then
    v="$(sed -n 's/^variant=//p' "$root/.harness/wrapper.properties" | tail -n 1 | tr -d '[:space:]')"
    if [ -n "$v" ]; then echo "$v"; return; fi
  fi
  for f in pom.xml build.gradle build.gradle.kts settings.gradle settings.gradle.kts mvnw gradlew; do
    if [ -e "$root/$f" ]; then echo java; return; fi
  done
  echo base
}

# Resolve a tag to the digest of its (multi-arch) index.
resolve_digest() {
  docker buildx imagetools inspect "$1" --format '{{.Manifest.Digest}}' 2>/dev/null && return
  # Fallback without buildx: pull the tag and read the recorded repo digest.
  docker pull -q "$1" >/dev/null 2>&1 || return 1
  docker image inspect --format '{{range .RepoDigests}}{{println .}}{{end}}' "$1" \
    | sed -n "s|^${1%:*}@||p" | head -n 1
}

# Repository whose .github/workflows/publish-sandbox.yml must have signed the
# image: HARNESS_SIGNER_REPO, or owner/repo taken from a ghcr.io image prefix.
signer_repo() {
  if [ -n "${HARNESS_SIGNER_REPO:-}" ]; then printf '%s\n' "$HARNESS_SIGNER_REPO"; return; fi
  case "$1" in
    ghcr.io/*/*) printf '%s\n' "$1" | cut -d/ -f2-3 ;;
    *) return 1 ;;
  esac
}

# verify_provenance IMAGE_PREFIX REF: check the build provenance attestation
# that publish-sandbox.yml pushed for REF (image@digest). Sets SIG_MSG.
# Uses the gh CLI when it is installed and logged in, otherwise cosign (>= 2.5,
# needs no login). HARNESS_VERIFIER=gh|cosign forces one of them.
# Returns 0 verified, 1 verification failed, 2 could not verify (no usable
# verifier, or no known signer for this image).
# Keep in sync with the copy in wrapper/harnessw.
verify_provenance() {
  if ! sig_repo="$(signer_repo "$1")"; then
    SIG_MSG="no known signer for $1 (set HARNESS_SIGNER_REPO=owner/repo)"; return 2
  fi
  sig_workflow="$sig_repo/.github/workflows/publish-sandbox.yml"
  verifier="${HARNESS_VERIFIER:-}"
  if [ -z "$verifier" ]; then
    if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
      verifier=gh
    elif command -v cosign >/dev/null 2>&1; then
      verifier=cosign
    else
      SIG_MSG="cannot verify image provenance: install cosign (>= 2.5) or log in to the gh CLI"; return 2
    fi
  fi
  case "$verifier" in
    gh)
      command -v gh >/dev/null 2>&1 || { SIG_MSG="gh CLI not installed; cannot verify image provenance"; return 2; }
      gh auth status >/dev/null 2>&1 \
        || { SIG_MSG="gh is not logged in (gh auth login or GH_TOKEN); cannot verify image provenance"; return 2; }
      if sig_out="$(gh attestation verify "oci://$2" --repo "$sig_repo" \
          --signer-workflow "$sig_workflow" --source-ref refs/heads/main 2>&1)"; then
        SIG_MSG="provenance verified with gh: built by $sig_repo publish-sandbox.yml on main"; return 0
      fi ;;
    cosign)
      command -v cosign >/dev/null 2>&1 || { SIG_MSG="cosign not installed; cannot verify image provenance"; return 2; }
      cosign_version="$(cosign version 2>/dev/null | sed -n 's/^GitVersion:[[:space:]]*v\{0,1\}//p')"
      cosign_major="$(printf '%s' "$cosign_version" | cut -d. -f1)"
      cosign_minor="$(printf '%s' "$cosign_version" | cut -d. -f2)"
      case "$cosign_major.$cosign_minor" in
        *[!0-9.]*|.*|*.) SIG_MSG="could not determine the cosign version; cannot verify image provenance"; return 2 ;;
      esac
      if [ "$cosign_major" -lt 2 ] || { [ "$cosign_major" -eq 2 ] && [ "$cosign_minor" -lt 5 ]; }; then
        SIG_MSG="cosign $cosign_version is too old to verify GitHub attestations (need >= 2.5)"; return 2
      fi
      if sig_out="$(cosign verify-attestation --new-bundle-format=true --type slsaprovenance1 \
          --certificate-oidc-issuer https://token.actions.githubusercontent.com \
          --certificate-identity "https://github.com/$sig_workflow@refs/heads/main" \
          "$2" 2>&1 >/dev/null)"; then
        SIG_MSG="provenance verified with cosign: built by $sig_repo publish-sandbox.yml on main"; return 0
      fi ;;
    *)
      SIG_MSG="unknown HARNESS_VERIFIER '$verifier' (use gh or cosign)"; return 2 ;;
  esac
  SIG_MSG="provenance verification ($verifier) failed for $2:
$(printf '%s\n' "$sig_out" | sed 's/^/    /')"
  return 1
}

# Verify REF before pinning it: fail on a bad signature; warn when it can't be
# checked, or fail if HARNESS_REQUIRE_SIGNATURE=1.
check_signature() {
  say "Verifying provenance of $2 ..."
  if verify_provenance "$1" "$2"; then rc=0; else rc=$?; fi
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
  variant="${HARNESS_VARIANT:-}"
  version="${HARNESS_VERSION:-latest}"
  workflow="${HARNESS_GITHUB_WORKFLOW:-0}"

  while [ $# -gt 0 ]; do
    case "$1" in
      --variant) [ $# -ge 2 ] || die "--variant needs a value"; variant="$2"; shift 2 ;;
      --version) [ $# -ge 2 ] || die "--version needs a value"; version="$2"; shift 2 ;;
      --image)   [ $# -ge 2 ] || die "--image needs a value"; image="$2"; shift 2 ;;
      --with-github-workflow) workflow=1; shift ;;
      -h|--help) usage; return 0 ;;
      *) die "unknown option: $1" ;;
    esac
  done

  command -v git >/dev/null 2>&1 || die "git is required"
  root="$(git rev-parse --show-toplevel 2>/dev/null)" || die "run this from inside a git repository"
  command -v docker >/dev/null 2>&1 || die "docker is required (Docker Desktop on macOS)"
  docker info >/dev/null 2>&1 || die "cannot reach the docker daemon; is Docker Desktop running?"

  [ -n "$variant" ] || variant="$(detect_variant "$root")"
  printf '%s' "$variant" | grep -Eq '^[a-z0-9][a-z0-9-]*$' || die "invalid variant: $variant"

  tag_ref="$image/$variant:$version"
  say "Resolving $tag_ref ..."
  digest="$(resolve_digest "$tag_ref")" || die "could not find $tag_ref (unknown variant or version?)"
  printf '%s' "$digest" | grep -Eq '^sha256:[0-9a-f]{64}$' || die "unexpected digest for $tag_ref: '$digest'"
  ref="$image/$variant@$digest"
  check_signature "$image" "$ref"

  say "Pulling $ref ..."
  docker pull -q "$ref" >/dev/null || die "failed to pull $ref"
  label="$(docker image inspect --format '{{index .Config.Labels "dev.harness.variant"}}' "$ref")"
  [ "$label" = "$variant" ] || die "image $ref is variant '$label', expected '$variant'"
  resolved_version="$(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.version"}}' "$ref")"

  # Copy the wrapper (and the workflow template) out of the pinned image
  # without running it.
  tmp="$(mktemp)"
  wf_tmp="$(mktemp)"
  cid="$(docker create "$ref")"
  if ! docker cp "$cid:/opt/harness/wrapper/harnessw" "$tmp" >/dev/null; then
    docker rm "$cid" >/dev/null
    rm -f "$tmp" "$wf_tmp"
    die "could not extract harnessw from $ref"
  fi
  if [ "$workflow" = 1 ] \
      && ! docker cp "$cid:/opt/harness/wrapper/github/harness-issue.yml" "$wf_tmp" >/dev/null; then
    docker rm "$cid" >/dev/null
    rm -f "$tmp" "$wf_tmp"
    die "$ref has no GitHub workflow template; use a newer --version"
  fi
  docker rm "$cid" >/dev/null
  head -n 1 "$tmp" | grep -q '^#!/bin/sh' || { rm -f "$tmp" "$wf_tmp"; die "extracted harnessw looks wrong"; }

  mkdir -p "$root/.harness"
  cat > "$root/.harness/wrapper.properties" <<EOF
# Pins the software-factory sandbox used by ./harnessw.
# Update with: ./harnessw upgrade [--version V] [--variant NAME]
image=$image
variant=$variant
version=$resolved_version
digest=$digest
EOF
  if [ ! -f "$root/.harness/allowed-domains.txt" ]; then
    cat > "$root/.harness/allowed-domains.txt" <<'EOF'
# Extra domains this repository's sandbox may reach (one per line, no wildcards).
# Applied when the sandbox starts. Example:
# github.com
EOF
  fi
  if [ ! -e "$root/.harness/check" ]; then
    cat > "$root/.harness/check" <<'EOF'
# Quality gate. Claude can't finish a turn until this passes.
# Run from the repository root with bash (or directly, if executable).
# With only comments, no check runs. Example:
# ./mvnw -q verify
EOF
  fi
  mv "$tmp" "$root/harnessw"
  chmod 0755 "$root/harnessw"
  if [ "$workflow" = 1 ]; then
    mkdir -p "$root/.github/workflows"
    mv "$wf_tmp" "$root/.github/workflows/harness-issue.yml"
    chmod 0644 "$root/.github/workflows/harness-issue.yml"
  else
    rm -f "$wf_tmp"
  fi

  say ""
  say "Installed harnessw: variant=$variant version=$resolved_version"
  say "  digest $digest"
  say ""
  if [ "$workflow" = 1 ]; then
    say "Installed .github/workflows/harness-issue.yml (issue labelled 'harness' -> PR)."
    say "  It needs an ANTHROPIC_API_KEY repository secret, a 'harness' label, and"
    say "  Settings > Actions > General > 'Allow GitHub Actions to create ... pull requests'."
    say ""
  fi
  say "Next steps:"
  if [ "$workflow" = 1 ]; then
    say "  git add harnessw .harness .github/workflows/harness-issue.yml && git commit -m 'Add software-factory sandbox'"
  else
    say "  git add harnessw .harness && git commit -m 'Add software-factory sandbox'"
  fi
  say "  export ANTHROPIC_API_KEY=...   # then:"
  say "  ./harnessw"
}

main "$@"
