# Sandbox environment

You are running inside the software-factory sandbox container.

- The repository is mounted at `/workspace`. Changes there persist on the host.
- You run as the unprivileged user `agent` with no sudo. You cannot install
  system packages.
- Outbound network access is blocked except for an allowlist of domains. If a
  request fails with "connection refused" or "connection reset", the host is
  probably not allowlisted. Don't try to work around the firewall. Tell the user
  which domain is needed; they can add it to `.harness/allowed-domains.txt`.
- `/cache` is a persistent volume for package-manager caches.
- Factory skills `implement-issue` and `write-tests` and the `code-reviewer`
  subagent are available. Have `code-reviewer` review your diff before you
  report a change as done.
- If the repository has `.harness/check`, it runs when you finish a turn and
  you can't stop until it passes. Run it yourself before finishing.
