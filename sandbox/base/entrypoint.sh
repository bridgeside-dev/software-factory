#!/usr/bin/env bash
# Container entrypoint. Starts as root to lock down the network and prepare the
# agent user, then permanently drops to the unprivileged `agent` user.
set -euo pipefail

AGENT=agent
AGENT_HOME=/home/agent

log() { printf 'harness: %s\n' "$*" >&2; }

if [ "$(id -u)" -ne 0 ]; then
  log "the entrypoint must start as root (do not pass --user); it drops privileges itself"
  exit 1
fi

# 1. Optionally match the host user's uid/gid so files written to the bind
#    mount are owned correctly (needed on Linux hosts, not Docker Desktop).
uid="${HARNESS_UID:-}"
gid="${HARNESS_GID:-$uid}"
if [ -n "$uid" ] && [ "$uid" != 0 ] && [ "$gid" != 0 ] && [ "$uid" != "$(id -u "$AGENT")" ]; then
  groupmod -o -g "$gid" "$AGENT"
  usermod -o -u "$uid" "$AGENT"
  chown -R "$AGENT:$AGENT" "$AGENT_HOME"
fi

# 2. Package-manager caches. Variants symlink dot-dirs in the home directory
#    into /cache; make sure the targets exist and belong to the agent.
if [ "$(stat -c %u /cache)" != "$(id -u "$AGENT")" ]; then
  chown -R "$AGENT:$AGENT" /cache
fi
for link in "$AGENT_HOME"/.[!.]*; do
  [ -L "$link" ] || continue
  target="$(readlink "$link")"
  case "$target" in
    /cache/*) install -d -o "$AGENT" -g "$AGENT" "$target" ;;
  esac
done

# 3. Egress proxy + firewall (fails closed: the container exits if it cannot be
#    applied). All outbound HTTP(S) must go through the proxy.
/usr/local/lib/harness/init-firewall.sh
export HTTP_PROXY=http://127.0.0.1:3128 HTTPS_PROXY=http://127.0.0.1:3128 \
       NO_PROXY=localhost,127.0.0.1,::1
export http_proxy="$HTTP_PROXY" https_proxy="$HTTPS_PROXY" no_proxy="$NO_PROXY"

# 4. Claude configuration: managed CLAUDE.md is the base guidance plus any
#    variant fragments. Pre-seed ~/.claude.json so the ephemeral container
#    doesn't show first-run, trust or API-key prompts on every start.
cat /etc/harness/claude.d/*.md > /etc/claude-code/CLAUDE.md
api_key="${ANTHROPIC_API_KEY:-}"
jq -n --arg key "${api_key: -20}" '{
  hasCompletedOnboarding: true,
  bypassPermissionsModeAccepted: true,
  projects: { "/workspace": { hasTrustDialogAccepted: true } },
  customApiKeyResponses: { approved: (if $key == "" then [] else [$key] end), rejected: [] }
}' > "$AGENT_HOME/.claude.json"
chown "$AGENT:$AGENT" "$AGENT_HOME/.claude.json"

# 5. Drop privileges for good: no capabilities, empty bounding set, and
#    no_new_privs, so the agent cannot touch the firewall or regain root.
exec setpriv --reuid="$AGENT" --regid="$AGENT" --init-groups \
  --inh-caps=-all --bounding-set=-all --no-new-privs \
  env HOME="$AGENT_HOME" USER="$AGENT" LOGNAME="$AGENT" "$@"
