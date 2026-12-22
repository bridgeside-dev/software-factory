# sandbox

The container images Claude runs in: a language-agnostic `base` image, and variants built on it.

```
sandbox/
├── base/
│   ├── Dockerfile
│   ├── entrypoint.sh          # firewall, user setup, drop privileges, run the command
│   ├── harness-claude.sh      # runs claude; prints ./harnessw --resume instead of claude --resume
│   ├── harness-verify.sh      # runs the checks (/verify)
│   ├── harness-review.sh      # runs the review council (/review)
│   ├── checks/                # the checks every variant gets (secrets, protected files, build)
│   └── firewall/
│       ├── init-firewall.sh   # egress proxy + iptables
│       ├── tinyproxy.conf
│       └── allowed-domains.txt
├── variants/java/             # Temurin JDK 21, Maven, Gradle
└── test.sh                    # build and smoke-test every image
```

## What a container does when it starts

It starts as root, then:

1. On Linux, gives the `agent` user your uid/gid, so files it writes are owned by you.
2. Starts the egress proxy and firewall (below). If they can't be set up, the container stops.
3. Marks Claude's first-run, folder-trust and API-key prompts as done.
4. Drops to the `agent` user for good: no sudo, no capabilities, so it can't change the firewall.

## Firewall

All outbound traffic goes through a proxy ([tinyproxy](https://tinyproxy.github.io/)) that only allows listed domains. It checks the hostname of each request; HTTPS isn't decrypted. iptables makes sure nothing can bypass it: only the proxy's own user may look up names or connect out, on ports 80 and 443.

Allowed domains come from `base/firewall/allowed-domains.txt` (just `api.anthropic.com`), the variant's `allowed-domains.txt`, and the repository's `.harness/allowed-domains.txt`. An entry is a domain, or `*.domain` for its subdomains.

Every request is logged to `/var/log/harness/proxy.log` inside the container. Refused ones say `Proxying refused on filtered domain "..."`.

## Adding a variant

Create `variants/<name>/` with a `Dockerfile` (`ARG BASE_IMAGE` / `FROM ${BASE_IMAGE}`) that installs pinned tools and points their caches at `/cache`, and an `allowed-domains.txt`. Optionally add `build.sh` (the default build check), `setup.sh` (run by the installer to pin the project's dependencies), `checks/*.sh` (extra checks; java's include PMD with the rules in `pmd.xml`), `protected-files.txt` (build files a change shouldn't touch unreviewed) and `smoke-test.sh`. Put Claude's guidance for it in `config/variants/<name>.md`. Tests and releases pick up new variants automatically.

## Testing

```sh
sandbox/test.sh && wrapper/test.sh
```

If Docker Hub rate-limits you, build from Google's mirror, which serves the same digests: set `OS_IMAGE=mirror.gcr.io/library/debian:trixie-slim@sha256:...` and `JDK_IMAGE=mirror.gcr.io/library/eclipse-temurin:21-jdk@sha256:...` (digests from the Dockerfiles).
