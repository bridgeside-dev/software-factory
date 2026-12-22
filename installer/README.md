# installer

`install.sh` adds `harnessw` to a git repository. Run it from inside the repository:

```sh
curl -fsSL https://raw.githubusercontent.com/bridgeside-dev/software-factory/main/installer/install.sh | sh -s -- --variant java
```

Options: `--variant NAME` (default `base`), `--version V` (default `latest`), `--image PREFIX` (default `ghcr.io/bridgeside-dev/software-factory`).

It looks up the image's digest, checks the image was built and signed by this repository's release workflow, pulls it, copies `harnessw` out of it, writes the pin to `.harness/wrapper.properties`, adds a CI workflow that runs `./harnessw verify` (`.github/workflows/harness-verify.yml`, if missing), and lets the variant pin the project's build tool and dependencies where they aren't yet (for java: wrapper checksums and Gradle's `gradle/verification-metadata.xml`). `./harnessw pin` runs the same script.

The signature is checked with `gh` (if you're logged in) or `cosign` 2.5+. If you have neither, it warns and pins anyway; set `HARNESS_REQUIRE_SIGNATURE=1` to make that an error. A failed check always stops it.
