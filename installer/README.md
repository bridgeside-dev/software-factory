# installer

`install.sh` adds software-factory to a git repository: it puts the wrapper script (`harnessw`) and its settings into the repository. Run it from inside the repository; it's downloaded and run in one step:

```sh
curl -fsSL https://raw.githubusercontent.com/bridgeside-dev/software-factory/main/installer/install.sh | sh -s -- --variant java
```

Options: `--variant NAME` (the kind of project; default `base`, which has no language tools), `--version V` (default `latest`), `--image PREFIX` (where the images are published; default `ghcr.io/bridgeside-dev/software-factory`).

## What it does

1. Looks up the exact image for that variant and version, by its **digest** (a fingerprint of its exact contents).
2. Checks the image's **signature** (below), to make sure it's genuine.
3. Downloads the image, and copies `harnessw` out of it, so the wrapper always matches the sandbox.
4. Writes the pin to `.harness/wrapper.properties`.
5. Creates `docs/requirements/` and `docs/knowledge/`, with a short guide in each, if they're missing.
6. Pins the project's own build tool and dependencies where they aren't yet, so the checks pass (for java: adds the Gradle/Maven wrapper's checksum and Gradle's `gradle/verification-metadata.xml`).

It only writes inside the repository. `./harnessw pin` runs this same script to switch versions.

## The signature check

When a release is published, GitHub records who built each image and how, and signs that record (a "provenance attestation"). The installer checks it, which proves the image was built by this repository's release workflow from a release tag, and not by anyone else.

It uses whichever of these tools you have: the GitHub CLI `gh` (if you're logged in), or [`cosign`](https://docs.sigstore.dev) version 2.5 or later (`brew install cosign`). If you have neither, it warns and installs anyway; set `HARNESS_REQUIRE_SIGNATURE=1` to make that an error. If the check fails, it always stops.
