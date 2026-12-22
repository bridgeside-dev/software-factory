# wrapper

`harnessw` (the harness wrapper) is a small script that's committed to each repository that uses software-factory. It works like Maven's `mvnw` or Gradle's `gradlew`: the repository records which version of the tool it uses, and the script makes sure everyone runs exactly that version.

Here the "tool" is the sandbox: the container image Claude runs in (see [sandbox](../sandbox/README.md)). `.harness/wrapper.properties` pins it by its **digest**, a fingerprint of the image's exact contents, so it can't change underneath you even if a newer image is published under the same name. Running `./harnessw` starts Claude Code in that image, with the repository inside it.

```
your-repository/
├── .harness/
│   ├── allowed-domains.txt   # extra websites the sandbox may reach (one per line)
│   └── wrapper.properties    # the pin; optional cpus= and memory= limits for the sandbox
├── docs/                     # requirements, plans, reviews and the knowledge base (see config/)
└── harnessw
```

## Commands

| Command | What it does |
|---------|--------------|
| `./harnessw [args]` | Starts Claude Code in the sandbox. Any arguments go to `claude`; use `./harnessw -- [args]` if one clashes with a command below. |
| `./harnessw doctor` | Starts the sandbox without Claude, to check it works (Docker is running, the image is there, the firewall comes up). |
| `./harnessw pin [VERSION] [--variant N]` | Switches the repository to another version of the sandbox (newer or older; default `latest`), or another variant such as `java`. Commit the change. |
| `./harnessw prune` | Deletes copies of other sandbox versions from your machine, to free disk space. |
| `./harnessw uninstall` | Removes `harnessw`, `.harness/` and this repository's saved Claude sessions. Commit the result. |
| `./harnessw version` | Shows the pinned variant, version and image. |

Claude needs to be logged in. Set `CLAUDE_CODE_OAUTH_TOKEN` to use your Claude subscription (create the token with `claude setup-token`), or `ANTHROPIC_API_KEY` for pay-as-you-go API usage. If both are set, Claude Code uses the API key.

The work itself happens inside the session, with the commands `/plan`, `/build`, `/review` and `/ship` (see [the development process](../config/README.md#the-development-process)).

## What a session gets

- **The repository**, at `/workspace` inside the sandbox. Some parts are read-only there, so Claude can't change them:
  - `.harness/`: the pin, the allowed websites and the repository's own checks.
  - `.git/hooks` and `.git/config`: git hooks are scripts git runs on your machine at moments like committing, so an agent that could write them could make your machine run its code. The same goes for submodules, and for a hooks folder kept in the repository with `core.hooksPath` (such as `.githooks` or Husky's `.husky`).
- **Two Docker volumes** (storage that survives after the container stops): one caches downloaded dependencies, and one per repository keeps Claude's conversations, so `./harnessw --resume <id>` picks up where you left off.
- **Your git name and email**, so commits Claude makes are attributed to you.
- **The harness's commands, agents and hooks** (see [config](../config/README.md)). Some files are protected: Claude can't change build files, CI, `.harness/` or `docs/requirements/`. To let a session change them, start it with `HARNESS_ALLOW_PROTECTED_CHANGES=1 ./harnessw`.

## Testing

`test.sh` tests the installer and `harnessw` from start to finish, against the images built by `sandbox/test.sh`, using a temporary local image registry. Set `REGISTRY_IMAGE=mirror.gcr.io/library/registry:2` if Docker Hub limits your downloads.
