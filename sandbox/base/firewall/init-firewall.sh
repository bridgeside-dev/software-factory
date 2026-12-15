#!/usr/bin/env bash
# Egress control: a domain-filtering proxy plus a default-deny firewall.
#
#   - tinyproxy runs on 127.0.0.1:3128 as the unprivileged `harness-proxy`
#     user and only forwards requests whose hostname (HTTP Host or HTTPS
#     CONNECT target) matches the allowlist:
#         /etc/harness/allowed-domains.d/*.txt     (baked into the image/variant)
#         /workspace/.harness/allowed-domains.txt  (per repository, optional)
#     Entries are exact domains or `*.suffix` wildcards (subdomains only).
#     Every request, and every refusal, is logged to /var/log/harness/proxy.log.
#   - iptables only lets `harness-proxy` make DNS and outbound HTTP(S)
#     connections. Everything else, including the agent, can only use loopback,
#     so the agent must go through the proxy (HTTP(S)_PROXY is set by the
#     entrypoint).
#
# Domains are matched by name on every request, so CDN IP changes don't matter.
# Run as root by the entrypoint; fails closed.
set -euo pipefail

ALLOWLIST_DIR=/etc/harness/allowed-domains.d
REPO_ALLOWLIST=/workspace/.harness/allowed-domains.txt
PROXY_USER=harness-proxy
PROXY_CONF=/etc/harness/proxy/tinyproxy.conf
PROXY_FILTER=/run/harness/proxy-filter
PROXY_LOG=/var/log/harness/proxy.log
PROXY_PORT=3128
PROXY_URL="http://127.0.0.1:$PROXY_PORT"
AGENT=agent

log() { printf 'firewall: %s\n' "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }

iptables -S OUTPUT >/dev/null 2>&1 \
  || die "cannot manage iptables; start the container with --cap-add=NET_ADMIN --cap-add=NET_RAW"

proxy_uid="$(id -u "$PROXY_USER")" || die "user $PROXY_USER is missing"
[ "$(id -u "$AGENT")" != "$proxy_uid" ] || die "$AGENT and $PROXY_USER must not share a uid"

read_domains() {
  local f
  for f in "$ALLOWLIST_DIR"/*.txt "$REPO_ALLOWLIST"; do
    [ -f "$f" ] || continue
    sed -e 's/#.*//' -e 's/[[:space:]]//g' "$f"
  done | grep -v '^$' | tr '[:upper:]' '[:lower:]' | sort -u || true
}

# --- Proxy allowlist ----------------------------------------------------------
# Each entry becomes an anchored, case-insensitive ERE matched against the host.
label='[a-z0-9]([a-z0-9-]*[a-z0-9])?'
install -d -m 0755 "$(dirname "$PROXY_FILTER")"
count=0
: > "$PROXY_FILTER.tmp"
while read -r domain; do
  case "$domain" in
    \*.*.*) suffix="${domain#\*.}" ;;   # *.example.com: any subdomain, not the apex
    *)      suffix="" ;;
  esac
  name="${suffix:-$domain}"
  [[ "$name" =~ ^($label\.)*$label$ ]] || die "invalid entry in allowlist: '$domain'"
  escaped="${name//./\\.}"
  if [ -n "$suffix" ]; then
    printf '^([a-z0-9_-]+\\.)+%s$\n' "$escaped" >> "$PROXY_FILTER.tmp"
  else
    printf '^%s$\n' "$escaped" >> "$PROXY_FILTER.tmp"
  fi
  count=$((count + 1))
done < <(read_domains)
chmod 0644 "$PROXY_FILTER.tmp"
mv "$PROXY_FILTER.tmp" "$PROXY_FILTER"

# --- Start the proxy (unprivileged, no capabilities) ------------------------
install -d -m 0755 "$(dirname "$PROXY_LOG")"
install -m 0644 -o "$PROXY_USER" -g "$PROXY_USER" /dev/null "$PROXY_LOG"
setpriv --reuid="$PROXY_USER" --regid="$PROXY_USER" --clear-groups \
  --inh-caps=-all --bounding-set=-all --no-new-privs \
  tinyproxy -d -c "$PROXY_CONF" </dev/null >>"$PROXY_LOG" 2>&1 &
proxy_pid=$!

listening() { [ -n "$(ss -Hltn "sport = :$PROXY_PORT")" ]; }
for _ in $(seq 50); do
  kill -0 "$proxy_pid" 2>/dev/null || die "proxy exited; see $PROXY_LOG"
  listening && break
  sleep 0.1
done
listening || die "proxy is not listening on port $PROXY_PORT"

# --- IPv4 rules (filter table only; Docker's nat rules are left alone) -----
# DNS is matched on the original destination port so Docker's embedded
# resolver (127.0.0.11, DNAT'd to another port) is covered too.
iptables -P INPUT ACCEPT
iptables -P OUTPUT ACCEPT
iptables -F INPUT
iptables -F OUTPUT
iptables -F FORWARD

iptables -A INPUT  -i lo -j ACCEPT
iptables -A INPUT  -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
iptables -A OUTPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
for proto in udp tcp; do
  iptables -A OUTPUT -p "$proto" -m conntrack --ctorigdstport 53 -m owner --uid-owner "$proxy_uid" -j ACCEPT
done
iptables -A OUTPUT -p udp -m conntrack --ctorigdstport 53 -j REJECT --reject-with icmp-admin-prohibited
iptables -A OUTPUT -p tcp -m conntrack --ctorigdstport 53 -j REJECT --reject-with tcp-reset
iptables -A OUTPUT -o lo -j ACCEPT
iptables -A OUTPUT -p tcp -m multiport --dports 80,443 -m owner --uid-owner "$proxy_uid" -j ACCEPT
# Reject (rather than silently drop) so blocked requests fail fast.
iptables -A OUTPUT -p tcp -j REJECT --reject-with tcp-reset
iptables -A OUTPUT -j REJECT --reject-with icmp-admin-prohibited

iptables -P INPUT DROP
iptables -P FORWARD DROP
iptables -P OUTPUT DROP

# --- IPv6: same policy ------------------------------------------------------
if ip6tables -S OUTPUT >/dev/null 2>&1; then
  ip6tables -P INPUT ACCEPT
  ip6tables -P OUTPUT ACCEPT
  ip6tables -F INPUT
  ip6tables -F OUTPUT
  ip6tables -F FORWARD
  ip6tables -A INPUT  -i lo -j ACCEPT
  ip6tables -A INPUT  -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
  ip6tables -A OUTPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
  for proto in udp tcp; do
    ip6tables -A OUTPUT -p "$proto" -m conntrack --ctorigdstport 53 -m owner --uid-owner "$proxy_uid" -j ACCEPT
  done
  ip6tables -A OUTPUT -p udp -m conntrack --ctorigdstport 53 -j REJECT
  ip6tables -A OUTPUT -p tcp -m conntrack --ctorigdstport 53 -j REJECT --reject-with tcp-reset
  ip6tables -A OUTPUT -o lo -j ACCEPT
  ip6tables -A OUTPUT -p tcp -m multiport --dports 80,443 -m owner --uid-owner "$proxy_uid" -j ACCEPT
  ip6tables -A OUTPUT -p tcp -j REJECT --reject-with tcp-reset
  ip6tables -A OUTPUT -j REJECT
  ip6tables -P INPUT DROP
  ip6tables -P FORWARD DROP
  ip6tables -P OUTPUT DROP
else
  log "WARNING: ip6tables unavailable; relying on the container having no IPv6 route"
fi

# --- Verify as the agent (fail closed) ----------------------------------------
as_agent() {
  setpriv --reuid="$AGENT" --regid="$AGENT" --clear-groups \
    env HTTPS_PROXY="$PROXY_URL" HTTP_PROXY="$PROXY_URL" "$@"
}
if ! as_agent curl -sS --max-time 15 -o /dev/null https://api.anthropic.com 2>/dev/null; then
  die "verification failed: https://api.anthropic.com is not reachable through the proxy"
fi
if as_agent curl -sS --max-time 5 -o /dev/null https://example.com 2>/dev/null; then
  die "verification failed: https://example.com is reachable through the proxy"
fi
if as_agent curl -sS --max-time 5 -o /dev/null --noproxy '*' https://example.com 2>/dev/null; then
  die "verification failed: https://example.com is reachable without the proxy"
fi
# Direct connection to an allowed host's IP, bypassing DNS.
ip="$(setpriv --reuid="$PROXY_USER" --regid="$PROXY_USER" --clear-groups \
        getent ahostsv4 api.anthropic.com | awk 'NR == 1 {print $1}')"
[ -n "$ip" ] || die "verification failed: the proxy user cannot resolve api.anthropic.com"
if as_agent curl -sS --max-time 5 -o /dev/null --noproxy '*' \
     --resolve "api.anthropic.com:443:$ip" https://api.anthropic.com 2>/dev/null; then
  die "verification failed: the agent can connect to $ip directly"
fi

log "enabled (egress proxy, $count allowed domains)"
