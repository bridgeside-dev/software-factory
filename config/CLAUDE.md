# Sandbox environment

You are running inside the software-factory sandbox container.

- The repository is mounted at `/workspace`. Changes there persist on the host.
- You run as the unprivileged user `agent` with no sudo. You cannot install
  system packages.
- Outbound network access goes through a proxy (`HTTPS_PROXY`) that only
  allows listed domains. A request to any other host fails with HTTP 403 or
  "CONNECT tunnel failed, response 403"; refusals are logged in
  `/var/log/harness/proxy.log`. Don't try to work around the firewall. Tell the
  user which domain is needed; they can add it to `.harness/allowed-domains.txt`.
- `/cache` is a persistent volume for package-manager caches.
- Work is organised by requirement: `docs/requirements/<ID>.md` (the user's;
  you can't edit them), `docs/plans/<ID>.md` and `docs/reviews/<ID>.md`.
- Follow the knowledge base: core and the variant's
  (`/etc/harness/knowledge/<layer>/`) and the repository's (`docs/knowledge/`).
  Its topics are listed below; you'll be pointed to them the first time you
  edit a file they cover.
- Hooks enforce quality: build files, dependency pins, CI, `.harness/` and
  `docs/requirements/` can't be edited (ask the user); edited files are linted; and you can't
  finish until the checks pass. Run them yourself with /verify, and fix what
  they report.
