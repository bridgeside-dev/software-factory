#!/usr/bin/env bash
# Default-deny egress firewall. Outbound traffic is only allowed to:
#   - loopback and established connections
#   - the DNS resolvers in /etc/resolv.conf
#   - HTTP(S) to IPs of domains listed in the allowlists:
#       /etc/harness/allowed-domains.d/*.txt     (baked into the image/variant)
#       /workspace/.harness/allowed-domains.txt  (per repository, optional)
#
# Domains are resolved once at startup. Wildcards are not supported.
set -euo pipefail

ALLOWLIST_DIR=/etc/harness/allowed-domains.d
REPO_ALLOWLIST=/workspace/.harness/allowed-domains.txt
IPSET=harness-allowed

log() { printf 'firewall: %s\n' "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }

iptables -S OUTPUT >/dev/null 2>&1 \
  || die "cannot manage iptables; start the container with --cap-add=NET_ADMIN --cap-add=NET_RAW"

read_domains() {
  local f
  for f in "$ALLOWLIST_DIR"/*.txt "$REPO_ALLOWLIST"; do
    [ -f "$f" ] || continue
    sed -e 's/#.*//' -e 's/[[:space:]]//g' "$f"
  done | grep -v '^$' | sort -u || true
}

# --- Build the allowlist (DNS still works at this point) --------------------
ipset destroy "$IPSET" 2>/dev/null || true
ipset create "$IPSET" hash:net

count=0
while read -r domain; do
  [[ "$domain" =~ ^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$ ]] \
    || die "invalid entry in allowlist: '$domain'"
  ips="$(getent ahostsv4 "$domain" | awk '{print $1}' | sort -u || true)"
  if [ -z "$ips" ]; then
    log "WARNING: could not resolve $domain; it will be unreachable"
    continue
  fi
  for ip in $ips; do ipset add -exist "$IPSET" "$ip"; done
  count=$((count + 1))
done < <(read_domains)

resolvers="$(awk '/^nameserver/ {print $2}' /etc/resolv.conf | grep -E '^[0-9.]+$' || true)"
[ -n "$resolvers" ] || die "no IPv4 nameserver found in /etc/resolv.conf"

# --- IPv4 rules (filter table only; Docker's nat rules are left alone) -----
iptables -P INPUT ACCEPT
iptables -P OUTPUT ACCEPT
iptables -F INPUT
iptables -F OUTPUT
iptables -F FORWARD

iptables -A INPUT  -i lo -j ACCEPT
iptables -A OUTPUT -o lo -j ACCEPT
iptables -A INPUT  -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
iptables -A OUTPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
for ns in $resolvers; do
  iptables -A OUTPUT -d "$ns" -p udp --dport 53 -j ACCEPT
  iptables -A OUTPUT -d "$ns" -p tcp --dport 53 -j ACCEPT
done
iptables -A OUTPUT -p tcp -m multiport --dports 80,443 -m set --match-set "$IPSET" dst -j ACCEPT
# Reject (rather than silently drop) so blocked requests fail fast.
iptables -A OUTPUT -p tcp -j REJECT --reject-with tcp-reset
iptables -A OUTPUT -j REJECT --reject-with icmp-admin-prohibited

iptables -P INPUT DROP
iptables -P FORWARD DROP
iptables -P OUTPUT DROP

# --- IPv6: block everything except loopback ---------------------------------
if ip6tables -S OUTPUT >/dev/null 2>&1; then
  ip6tables -F INPUT
  ip6tables -F OUTPUT
  ip6tables -F FORWARD
  ip6tables -A INPUT  -i lo -j ACCEPT
  ip6tables -A OUTPUT -o lo -j ACCEPT
  ip6tables -P INPUT DROP
  ip6tables -P FORWARD DROP
  ip6tables -P OUTPUT DROP
else
  log "WARNING: ip6tables unavailable; relying on the container having no IPv6 route"
fi

# --- Verify (fail closed) ---------------------------------------------------
if curl -sS --max-time 5 -o /dev/null https://example.com 2>/dev/null; then
  die "verification failed: https://example.com is reachable"
fi
if ! curl -sS --max-time 10 -o /dev/null https://api.anthropic.com 2>/dev/null; then
  die "verification failed: https://api.anthropic.com is not reachable"
fi

log "enabled ($count allowed domains)"
