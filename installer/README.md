# installer

`install.sh` adds `harnessw` to a git repository. Run it from inside the repository:

```sh
curl -fsSL https://raw.githubusercontent.com/bridgeside-dev/software-factory/main/installer/install.sh | sh -s -- --variant java
```

Options: `--variant NAME` (default `base`), `--version V` (default `latest`), `--image PREFIX` (default `ghcr.io/bridgeside-dev/software-factory`).

It looks up the image's digest, checks the image was built and signed by this repository's release workflow, pulls it, copies `harnessw` out of it, and writes the pin to `.harness/wrapper.properties`. `./harnessw pin` runs the same script.

The signature is checked with `gh` (if you're logged in) or `cosign` 2.5+. If you have neither, it warns and pins anyway; set `HARNESS_REQUIRE_SIGNATURE=1` to make that an error. A failed check always stops it.
