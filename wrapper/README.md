# wrapper

`harnessw` is committed to each target repository, like `mvnw`. It runs Claude in the sandbox image pinned in `.harness/wrapper.properties`, so everyone gets exactly the same sandbox.

```
target-repo/
├── harnessw
├── .harness/
│   ├── wrapper.properties    # the pin; optional cpus= and memory= limits
│   └── allowed-domains.txt   # extra domains the sandbox may reach
└── .github/workflows/
    └── harness-verify.yml    # runs ./harnessw verify in CI
```

## Commands

| Command | What it does |
|---------|--------------|
| `./harnessw [args]` | Runs `claude [args]` in the sandbox. Use `./harnessw -- [args]` if an argument clashes with a command below. |
| `./harnessw verify` | Runs the checks on your working tree in a fresh sandbox. The exit status is the verdict. |
| `./harnessw doctor` | Starts the sandbox without Claude, to check it works. |
| `./harnessw version` | Shows the pinned variant, version and image. |
| `./harnessw pin [VERSION] [--variant N]` | Pins another version (newer or older; default `latest`) or variant. |
| `./harnessw prune` | Deletes local copies of sandbox versions other than the pinned one. |
| `./harnessw uninstall` | Removes `harnessw`, `.harness/` and this repository's Claude sessions. Commit the result. |

Set `CLAUDE_CODE_OAUTH_TOKEN` to use your Claude subscription (create it with `claude setup-token`), or `ANTHROPIC_API_KEY` for pay-as-you-go API usage. If both are set, Claude Code uses the API key.

## What a session gets

- The repository at `/workspace`. `.harness/`, `.git/hooks` and `.git/config` are read-only, so the agent can't change the pin or checks, or plant git hooks that would run on your machine. Submodules' hooks and config are protected too, and so is a hooks folder inside the repository set with `core.hooksPath` (such as `.githooks` or Husky's `.husky`).
- A cache volume for dependencies, and a volume per repository for Claude's sessions, so `./harnessw --resume <id>` works across runs.
- Your git name and email, so commits are attributed to you.
- The harness's Claude hooks: protected files can't be edited, edited files are linted, and Claude can't finish until the `verify` checks pass (see [config](../config/README.md#hooks)). `HARNESS_ALLOW_BUILD_CHANGES=1 ./harnessw` allows build-file edits for that session.

## verify

`./harnessw verify` is the check to trust, locally and in CI. It copies your working tree as it would be committed (uncommitted and new files included; anything `.gitignore` excludes, and submodule contents, left out) and runs the checks in a fresh container from the pinned image, with no agent and no API key. So you can verify before you commit; in CI it checks the checked-out commit. The environment is fixed: `TZ=UTC`, `LANG=C.UTF-8`, `SOURCE_DATE_EPOCH` set to the last commit's time.

It prints one line per check and fails if any fails:

| Check | Fails when |
|-------|------------|
| `secrets` | the change adds something that looks like a key, token or password |
| `protected-files` | the change touches build files, dependency locks or CI. Review them, then run `./harnessw verify --allow-build-changes` |
| `pinned-dependencies` (java) | the Gradle/Maven wrapper has no checksum, Gradle dependencies have no `gradle/verification-metadata.xml` or lock files, or Maven uses SNAPSHOTs or version ranges |
| `tests-not-weakened` (java) | the change removes `@Test`s or adds `@Disabled` / `@Ignore` |
| `static-analysis` (java) | PMD finds problems (bug-prone code, security, performance, complexity) in the Java files the change touches, or the change adds PMD suppressions (`NOPMD`, `@SuppressWarnings("PMD...")`) |
| `build` | the build or tests fail. For java: `mvn verify` or `gradle check` (or `./mvnw` / `./gradlew`), no test retries, run twice: then again from clean with the network off, so a build that needs the network fails. A repository's `.harness/verify` replaces this (run directly if executable, else with `bash`); `base` has no default build |

A repository can add to these, but not weaken them: its own PMD rules in `.harness/pmd/*.xml` are applied on top of the harness's, and its own checks in `.harness/checks/*.sh` (exit non-zero to fail; run with `bash`) run after the built-in ones, reported as `repo: <name>`. Changes to these files count as build changes.

"The change" is the working tree compared with where your branch left `origin/main` (or `main`); use `--base REF` for another branch. On `main` itself there's no change, so only `pinned-dependencies` and `build` have anything to check.

## CI

The installer adds `.github/workflows/harness-verify.yml` (unless the repository already has it), which runs `./harnessw verify` on every pull request and push to `main`. To enforce it, in the repository's GitHub settings: **Rules → Rulesets** (or **Branches → Branch protection rules**) for `main` → **Require status checks to pass** → add **`verify`**.

A pull request that changes build files, dependency pins, CI or `.harness/` fails until a reviewer has looked at those changes and added the **`build-changes-reviewed`** label (create it once in the repository's labels). Adding the label re-runs the check.

## Testing

`test.sh` tests the installer and `harnessw` end to end against the images built by `sandbox/test.sh`, using a throwaway local registry. Set `REGISTRY_IMAGE=mirror.gcr.io/library/registry:2` if Docker Hub rate-limits you.
