# installer

`install.sh` installs the sandbox wrapper into a git repository. Run it from anywhere inside the target repository:

```sh
curl -fsSL https://raw.githubusercontent.com/bridgeside-dev/software-factory/main/installer/install.sh | sh

# choose a variant / version explicitly
curl -fsSL https://raw.githubusercontent.com/bridgeside-dev/software-factory/main/installer/install.sh \
  | sh -s -- --variant java --version 2026.12.15-42
```

| Option | Env var | Default |
|--------|---------|---------|
| `--variant NAME` | `HARNESS_VARIANT` | The variant already pinned in the repository. Otherwise it's detected: `java` if there's a `pom.xml`, `build.gradle*` or `mvnw`/`gradlew`, and `base` if not. |
| `--version V` | `HARNESS_VERSION` | `latest` |
| `--image PREFIX` | `HARNESS_IMAGE` | `ghcr.io/bridgeside-dev/software-factory` |
| | `HARNESS_REQUIRE_SIGNATURE` | unset. Set to `1` to fail when provenance can't be verified. |
| | `HARNESS_SIGNER_REPO` | `owner/repo` from a `ghcr.io/owner/repo` prefix. The repository whose `publish-sandbox.yml` must have built the image. |
| | `HARNESS_VERIFIER` | Automatic: `gh` if logged in, else `cosign`. Set to `gh` or `cosign` to force one. |
| `--with-github-workflow` | `HARNESS_GITHUB_WORKFLOW=1` | off. Also installs `.github/workflows/harness-issue.yml`, which turns issues labelled `harness` into PRs. See [wrapper/](../wrapper/README.md#github-workflow). |

## What it does

1. Checks for git and a running Docker daemon.
2. Resolves `<image>/<variant>:<version>` to its multi-arch digest.
3. Verifies the digest's build provenance (see below).
4. Pulls the image by digest and checks its variant label.
5. Copies `harnessw` out of that image without running it, plus the workflow template if `--with-github-workflow` is set.
6. Writes `harnessw`, `.harness/wrapper.properties` and, if missing, `.harness/allowed-domains.txt` and a commented-out `.harness/check` (see [config](../config/README.md#quality-gate-harnesscheck)). With the flag, it also writes `.github/workflows/harness-issue.yml`. `./harnessw upgrade` updates that file if it is already there.

It only writes inside the target repository. All the logic is inside `main()`, so a partially downloaded script won't run. `./harnessw upgrade` uses this same script.

## Signature verification

Before pinning, the installer checks that the digest was built by this repository's publish workflow on `main`. It uses whichever verifier is available:

- **gh** (if installed and logged in):
  ```sh
  gh attestation verify oci://<image>/<variant>@<digest> --repo <owner/repo> \
    --signer-workflow <owner/repo>/.github/workflows/publish-sandbox.yml --source-ref refs/heads/main
  ```
- **cosign** 2.5 or later. No login is needed.
  ```sh
  cosign verify-attestation --new-bundle-format=true --type slsaprovenance1 \
    --certificate-oidc-issuer https://token.actions.githubusercontent.com \
    --certificate-identity https://github.com/<owner/repo>/.github/workflows/publish-sandbox.yml@refs/heads/main \
    <image>/<variant>@<digest>
  ```

Set `HARNESS_VERIFIER=gh` or `HARNESS_VERIFIER=cosign` to choose one explicitly.

If verification fails, the installer stops and nothing is written. If neither verifier is available, it prints a warning and pins the digest anyway. Set `HARNESS_REQUIRE_SIGNATURE=1` to make that an error.
