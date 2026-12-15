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
| `--with-github-workflow` | `HARNESS_GITHUB_WORKFLOW=1` | off. Also installs `.github/workflows/harness-issue.yml`, which turns issues labelled `harness` into PRs. See [wrapper/](../wrapper/README.md#github-workflow). |

## What it does

1. Checks for git and a running Docker daemon.
2. Resolves `<image>/<variant>:<version>` to its multi-arch digest.
3. Pulls the image by digest and checks its variant label.
4. Copies `harnessw` out of that image without running it, plus the workflow template if `--with-github-workflow` is set.
5. Writes `harnessw`, `.harness/wrapper.properties` and, if missing, `.harness/allowed-domains.txt`. With the flag, it also writes `.github/workflows/harness-issue.yml`. `./harnessw upgrade` updates that file if it is already there.

It only writes inside the target repository. All the logic is inside `main()`, so a partially downloaded script won't run. `./harnessw upgrade` uses this same script.
