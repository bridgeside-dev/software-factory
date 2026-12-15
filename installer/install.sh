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
