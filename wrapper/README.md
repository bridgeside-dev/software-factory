# wrapper

`harnessw` is committed to each target repository, like `mvnw`. It runs Claude in the sandbox image pinned in `.harness/wrapper.properties`, so everyone gets exactly the same sandbox.

```
target-repo/
├── harnessw
└── .harness/
    ├── wrapper.properties    # the pin; optional cpus= and memory= limits
    └── allowed-domains.txt   # extra domains the sandbox may reach
```

## Commands

| Command | What it does |
|---------|--------------|
| `./harnessw [args]` | Runs `claude [args]` in the sandbox. Use `./harnessw -- [args]` if an argument clashes with a command below. |
| `./harnessw verify` | Runs the checks on the committed `HEAD` in a fresh sandbox. The exit status is the verdict. |
| `./harnessw doctor` | Starts the sandbox without Claude, to check it works. |
| `./harnessw version` | Shows the pinned variant, version and image. |
| `./harnessw pin [VERSION] [--variant N]` | Pins another version (newer or older; default `latest`) or variant. |
| `./harnessw prune` | Deletes local copies of sandbox versions other than the pinned one. |
| `./harnessw uninstall` | Removes `harnessw`, `.harness/` and this repository's Claude sessions. Commit the result. |

Set `CLAUDE_CODE_OAUTH_TOKEN` to use your Claude subscription (create it with `claude setup-token`), or `ANTHROPIC_API_KEY` for pay-as-you-go API usage. If both are set, Claude Code uses the API key.

## What a session gets

- The repository at `/workspace`. `.harness/`, `.git/hooks` and `.git/config` are read-only, so the agent can't change the pin or checks, or plant git hooks that would run on your machine. Submodules' hooks and config are protected too.
- A cache volume for dependencies, and a volume per repository for Claude's sessions, so `./harnessw --resume <id>` works across runs.
- Your git name and email, so commits are attributed to you.

## verify

`./harnessw verify` is the check to trust, locally and in CI. It copies the committed `HEAD` (no uncommitted, untracked or ignored files, no submodule contents) and runs the checks in a fresh container from the pinned image, with no agent and no API key. The environment is fixed: `TZ=UTC`, `LANG=C.UTF-8`, `SOURCE_DATE_EPOCH` set to the commit time.

The checks are `.harness/verify` if the repository has one (run directly if executable, otherwise with `bash`). Otherwise the variant's defaults: for `java`, `mvn verify` or `gradle check` (or `./mvnw` / `./gradlew`), with no test retries. `base` has no defaults.

## Testing

`test.sh` tests the installer and `harnessw` end to end against the images built by `sandbox/test.sh`, using a throwaway local registry. Set `REGISTRY_IMAGE=mirror.gcr.io/library/registry:2` if Docker Hub rate-limits you.
