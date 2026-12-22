# wrapper

`harnessw` is committed to each target repository, like `mvnw`. It runs Claude in the sandbox image pinned in `.harness/wrapper.properties`, so everyone gets exactly the same sandbox.

```
target-repo/
├── harnessw
├── .harness/
│   ├── wrapper.properties    # the pin; optional cpus= and memory= limits
│   └── allowed-domains.txt   # extra domains the sandbox may reach
└── docs/                     # requirements, plans, reviews and the knowledge base (see config/)
```

## Commands

| Command | What it does |
|---------|--------------|
| `./harnessw [args]` | Runs `claude [args]` in the sandbox. Use `./harnessw -- [args]` if an argument clashes with a command below. |
| `./harnessw doctor` | Starts the sandbox without Claude, to check it works. |
| `./harnessw version` | Shows the pinned variant, version and image. |
| `./harnessw pin [VERSION] [--variant N]` | Pins another version (newer or older; default `latest`) or variant. |
| `./harnessw prune` | Deletes local copies of sandbox versions other than the pinned one. |
| `./harnessw uninstall` | Removes `harnessw`, `.harness/` and this repository's Claude sessions. Commit the result. |

Set `CLAUDE_CODE_OAUTH_TOKEN` to use your Claude subscription (create it with `claude setup-token`), or `ANTHROPIC_API_KEY` for pay-as-you-go API usage. If both are set, Claude Code uses the API key.

The work itself happens inside the session, with `/plan`, `/build`, `/review` and `/ship` (see [config](../config/README.md#the-development-process)).

## What a session gets

- The repository at `/workspace`. `.harness/`, `.git/hooks` and `.git/config` are read-only, so the agent can't change the pin or checks, or plant git hooks that would run on your machine. Submodules' hooks and config are protected too, and so is a hooks folder inside the repository set with `core.hooksPath` (such as `.githooks` or Husky's `.husky`).
- A cache volume for dependencies, and a volume per repository for Claude's sessions, so `./harnessw --resume <id>` works across runs.
- Your git name and email, so commits are attributed to you.
- The harness's hooks and commands (see [config](../config/README.md)). Start with `HARNESS_ALLOW_PROTECTED_CHANGES=1 ./harnessw` to let that session change protected files (build files, CI, `.harness/`, `docs/requirements/`).

## Testing

`test.sh` tests the installer and `harnessw` end to end against the images built by `sandbox/test.sh`, using a throwaway local registry. Set `REGISTRY_IMAGE=mirror.gcr.io/library/registry:2` if Docker Hub rate-limits you.
