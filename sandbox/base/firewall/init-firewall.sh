#!/usr/bin/env bash
# Egress control: a domain-filtering proxy plus a default-deny firewall.
# Run as root by the entrypoint; exits non-zero (stopping the container) if
# anything isn't right.
#
# - tinyproxy listens on 127.0.0.1:3128 as the unprivileged `harness-proxy`
#   user and only forwards requests to hosts in the allowlist:
#     /etc/harness/allowed-domains.d/*.txt     (from the image and variant)
#     /workspace/.harness/allowed-domains.txt  (from the repository, optional)
#   An entry is a domain, or *.domain for its subdomains. Requests and
#   refusals are logged to /var/log/harness/proxy.log.
# - iptables lets only `harness-proxy` make DNS lookups and outbound HTTP(S)
#   connections. Everything else, including the agent, is limited to
#   loopback, so the agent has to go through the proxy.
set -euo pipefail

PROXY_USER=harness-proxy
PROXY_FILTER=/run/harness/proxy-filter
PROXY_LOG=/var/log/harness/proxy.log

die() { echo "firewall: ERROR: $*" >&2; exit 1; }

iptables -S OUTPUT >/dev/null 2>&1 \
  || die "cannot manage iptables; start the container with --cap-add=NET_ADMIN --cap-add=NET_RAW"

# --- Allowlist: one anchored regex per entry, for tinyproxy's filter -----------
label='[a-z0-9]([a-z0-9-]*[a-z0-9])?'
mkdir -p "$(dirname "$PROXY_FILTER")"
count=0
: > "$PROXY_FILTER"
for f in /etc/harness/allowed-domains.d/*.txt /workspace/.harness/allowed-domains.txt; do
  [ -f "$f" ] || continue
  while read -r domain || [ -n "$domain" ]; do   # (also reads a last line with no newline)
    domain="${domain%%#*}"           # strip comments
    domain="${domain//[[:space:]]/}"
    domain="${domain,,}"
    [ -n "$domain" ] || continue
    name="${domain#\*.}"
    [[ "$name" =~ ^($label\.)+$label$ ]] || die "invalid entry in $f: '$domain'"
    if [ "$name" != "$domain" ]; then
      printf '^([a-z0-9_-]+\\.)+%s$\n' "${name//./\\.}" >> "$PROXY_FILTER"   # *.domain: subdomains only
    else
      printf '^%s$\n' "${name//./\\.}" >> "$PROXY_FILTER"
    fi
    count=$((count + 1))
  done < "$f"
done
chmod 0644 "$PROXY_FILTER"

# --- Start the proxy, unprivileged and without capabilities ----------------------
install -m 0644 -o "$PROXY_USER" -g "$PROXY_USER" /dev/null "$PROXY_LOG"
setpriv --reuid="$PROXY_USER" --regid="$PROXY_USER" --clear-groups \
  --inh-caps=-all --bounding-set=-all --no-new-privs \
  tinyproxy -d -c /etc/harness/proxy/tinyproxy.conf </dev/null >>"$PROXY_LOG" 2>&1 &
for _ in $(seq 50); do
  [ -z "$(ss -Hltn 'sport = :3128')" ] || break
  sleep 0.1
done
[ -n "$(ss -Hltn 'sport = :3128')" ] || die "the proxy didn't start; see $PROXY_LOG"

# --- IPv4: only the proxy user may look up names or connect out ------------------
# DNS is matched on the original port, which also covers Docker's internal
# resolver (127.0.0.11 is redirected to another port). Docker's own nat rules
# are left alone.
proxy_uid="$(id -u "$PROXY_USER")"
iptables -F INPUT
iptables -F OUTPUT
iptables -A INPUT  -i lo -j ACCEPT
iptables -A INPUT  -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
iptables -A OUTPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
iptables -A OUTPUT -p udp -m conntrack --ctorigdstport 53 -m owner --uid-owner "$proxy_uid" -j ACCEPT
iptables -A OUTPUT -p tcp -m conntrack --ctorigdstport 53 -m owner --uid-owner "$proxy_uid" -j ACCEPT
iptables -A OUTPUT -p udp -m conntrack --ctorigdstport 53 -j REJECT
iptables -A OUTPUT -p tcp -m conntrack --ctorigdstport 53 -j REJECT --reject-with tcp-reset
iptables -A OUTPUT -o lo -j ACCEPT
iptables -A OUTPUT -p tcp -m multiport --dports 80,443 -m owner --uid-owner "$proxy_uid" -j ACCEPT
# Reject rather than drop, so blocked connections fail fast instead of hanging.
iptables -A OUTPUT -p tcp -j REJECT --reject-with tcp-reset
iptables -A OUTPUT -j REJECT
iptables -P INPUT DROP
iptables -P FORWARD DROP
iptables -P OUTPUT DROP

# --- IPv6: nothing needs it; loopback only ---------------------------------------
if ip6tables -S OUTPUT >/dev/null 2>&1; then
  ip6tables -F INPUT
  ip6tables -F OUTPUT
  ip6tables -A INPUT  -i lo -j ACCEPT
  ip6tables -A OUTPUT -o lo -j ACCEPT
  ip6tables -P INPUT DROP
  ip6tables -P FORWARD DROP
  ip6tables -P OUTPUT DROP
fi

# --- Check it works, as the agent ----------------------------------------------
agent_curl() {
  setpriv --reuid=agent --regid=agent --clear-groups \
    curl -sS --max-time 15 -o /dev/null --proxy http://127.0.0.1:3128 "$@" 2>/dev/null
}
agent_curl https://api.anthropic.com || die "https://api.anthropic.com is not reachable through the proxy"
! agent_curl https://example.com || die "https://example.com is reachable through the proxy"
! agent_curl --noproxy '*' https://example.com || die "https://example.com is reachable without the proxy"

echo "firewall: enabled (egress proxy, $count allowed domains)" >&2
