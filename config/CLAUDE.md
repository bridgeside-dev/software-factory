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
