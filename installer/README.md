# installer

`install.sh` installs the sandbox wrapper into a git repository. Run it from anywhere inside the target repository:

```sh
curl -fsSL https://raw.githubusercontent.com/bridgeside-dev/software-factory/main/installer/install.sh | sh

# choose a variant / version explicitly
curl -fsSL https://raw.githubusercontent.com/bridgeside-dev/software-factory/main/installer/install.sh \
  | sh -s -- --variant java --version 1.2.0
```

| Option | Env var | Default |
|--------|---------|---------|
| `--variant NAME` | `HARNESS_VARIANT` | `base`. Use `java` for Java repositories. |
| `--version V` | `HARNESS_VERSION` | `latest` |
| `--image PREFIX` | `HARNESS_IMAGE` | `ghcr.io/bridgeside-dev/software-factory` |
| | `HARNESS_REQUIRE_SIGNATURE` | unset. Set to `1` to fail when provenance can't be verified. |

## What it does

1. Checks for git and a running Docker daemon.
2. Resolves `<image>/<variant>:<version>` to its multi-arch digest.
3. Verifies the digest's build provenance (see below).
4. Pulls the image by digest and checks its variant label.
5. Copies `harnessw` out of that image without running it.
6. Writes `harnessw`, `.harness/wrapper.properties` (keeping any `cpus=` and `memory=` limits already set) and, if missing, `.harness/allowed-domains.txt`.

It only writes inside the target repository. All the logic is inside `main()`, so a partially downloaded script won't run. `./harnessw pin` uses this same script.

## Signature verification

Before pinning, the installer checks that the digest was built by this repository's publish workflow from a release tag (`vMAJOR.MINOR.PATCH`). Only images from `ghcr.io/bridgeside-dev/software-factory` are checked. It uses `gh` if it's installed and logged in, otherwise `cosign`:

- **gh** (if installed and logged in):
  ```sh
  gh attestation verify oci://<image>/<variant>@<digest> --repo <owner/repo> \
    --cert-identity-regex '^https://github\.com/<owner/repo>/\.github/workflows/publish-sandbox\.yml@refs/tags/v[0-9]+\.[0-9]+\.[0-9]+$'
  ```
- **cosign** 2.5 or later. No login is needed.
  ```sh
  cosign verify-attestation --new-bundle-format=true --type slsaprovenance1 \
    --certificate-oidc-issuer https://token.actions.githubusercontent.com \
    --certificate-identity-regexp '^https://github\.com/<owner/repo>/\.github/workflows/publish-sandbox\.yml@refs/tags/v[0-9]+\.[0-9]+\.[0-9]+$' \
    <image>/<variant>@<digest>
  ```

If verification fails, the installer stops and nothing is written. If neither verifier is available, it prints a warning and pins the digest anyway. Set `HARNESS_REQUIRE_SIGNATURE=1` to make that an error.
