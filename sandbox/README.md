# sandbox

The sandbox is where Claude works: a [Docker](https://www.docker.com) container on your machine. A container is an isolated environment that runs a packaged Linux system, called an **image**, separately from the rest of your computer. Claude can only see what's put into the container (the repository it's working on) and can only reach the websites the firewall allows.

This folder builds the images. There's one `base` image with what every project needs (Claude Code, git, the firewall, the checks) and no programming language, and a **variant** for each kind of project, built on top of `base` and adding that language's tools. There's one variant so far, `java`.

```
sandbox/
├── base/
│   ├── approved-knowledge.sh   # the knowledge base as approved on main
│   ├── approved-plan.sh        # a requirement's plan as approved on main
│   ├── approved-ref.sh         # where approvals live: origin/main, else main
│   ├── checks/                 # the checks every variant gets (secrets, protected files, acceptance criteria, build)
│   ├── diff-lines.sh           # the lines a change adds or removes, for the checks
│   ├── Dockerfile              # the recipe the base image is built from
│   ├── entrypoint.sh           # what runs when a container starts (below)
│   ├── firewall/               # the firewall (below) and the websites every variant may reach
│   ├── harness-build.sh        # starts /build: checks the plan is approved, switches to the branch
│   ├── harness-claude.sh       # runs Claude; tells you how to resume with ./harnessw
│   ├── harness-review.sh       # runs the review council (/review)
│   ├── harness-ship.sh         # /ship: the final gate, and the merge into main
│   ├── harness-verify.sh       # runs the checks (/verify)
│   ├── hooks/                  # Claude Code hooks (see config/README.md)
│   ├── is-protected.sh         # whether a file is protected
│   ├── prepare-changes.sh      # what the working tree changes since main
│   └── protected-files.txt     # the files only people may change, in every variant
├── test.sh                     # builds and tests every image
└── variants/
    └── java/                   # JDK 21, Maven, Gradle, PMD and PIT; java's checks, build and setup
```

## What a container does when it starts

The container starts with full administrator ("root") rights, which it needs to set up the firewall, then gives them up for good:

1. On Linux, it gives the `agent` user (the account Claude runs as) your user ID, so files Claude writes into the repository are owned by you.
2. It starts the firewall (below). If the firewall can't be set up, the container stops rather than run without it.
3. It marks Claude Code's first-run questions (setup, trusting the folder, accepting the API key) as answered.
4. It switches to the `agent` user permanently: no administrator rights and no way to get them back, so Claude can't change the firewall.

## Firewall

Everything the sandbox sends to the internet goes through a **proxy**: a small program ([tinyproxy](https://tinyproxy.github.io/)) that passes requests on only if they're for a website on the allowed list, and refuses the rest. It looks only at which site a request is for; encrypted (HTTPS) traffic isn't opened. Underneath, the Linux firewall (iptables) makes sure nothing can go around the proxy: only the proxy itself may look up web addresses or connect out.

The allowed websites come from three lists: `base/firewall/allowed-domains.txt` (just `api.anthropic.com`, which Claude needs), the variant's own `allowed-domains.txt` (for java, the places Maven and Gradle download from), and the repository's `.harness/allowed-domains.txt`. An entry is a domain name, or `*.domain` for all of its subdomains.

Every request is logged in `/var/log/harness/proxy.log` inside the container. Refused ones say `Proxying refused on filtered domain "..."`.

## Adding a variant

Create `variants/<name>/` with:

- a `Dockerfile` that builds on `base` (`ARG BASE_IMAGE` / `FROM ${BASE_IMAGE}`), installs the language's tools at fixed versions, and keeps their download caches in `/cache` (a volume kept between sessions);
- an `allowed-domains.txt` with the websites those tools download from.

Optionally also add `build.sh` (how to build and test a project; used by `/verify`), `setup.sh` (run by the installer to pin a project's dependencies), `checks/*.sh` (extra checks; java's include PMD, with its rules in `pmd.xml`), `protected-files.txt` (the build files only people may change) and `smoke-test.sh` (a quick test of the image). Put Claude's guidance for the language in `config/variants/<name>/CLAUDE.md`, and the knowledge base's language layer in `config/variants/<name>/knowledge/` (see [config](../config/README.md#the-knowledge-base)). The tests and releases pick up new variants automatically.

## Testing

```sh
sandbox/test.sh && wrapper/test.sh
```

`sandbox/test.sh` builds every image and checks each one: the firewall blocks what it should, Claude runs without administrator rights, and the tools work. If Docker Hub limits your downloads, build from Google's copy of it, which has identical images: set `OS_IMAGE=mirror.gcr.io/library/debian:trixie-slim@sha256:...` and `JDK_IMAGE=mirror.gcr.io/library/eclipse-temurin:21-jdk@sha256:...` (the digests are in the Dockerfiles).
