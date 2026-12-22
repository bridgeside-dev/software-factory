#!/usr/bin/env bash
# Container entrypoint. Starts as root to set up the firewall and the agent
# user, then permanently drops to the unprivileged `agent` user.
set -euo pipefail

AGENT=agent
AGENT_HOME=/home/agent

# On Linux, harnessw passes your uid/gid so files the agent writes to the
# repository are owned by you. (Docker Desktop doesn't need this.)
uid="${HARNESS_UID:-}"
gid="${HARNESS_GID:-$uid}"
if [ -n "$uid" ] && [ "$uid" != 0 ] && [ "$gid" != 0 ] && [ "$uid" != "$(id -u "$AGENT")" ]; then
  groupmod -o -g "$gid" "$AGENT"
  usermod -o -u "$uid" "$AGENT"
  chown -R "$AGENT:$AGENT" "$AGENT_HOME"
fi

# The /cache and Claude state volumes must belong to the agent.
for dir in /cache "$CLAUDE_CONFIG_DIR"; do
  if [ "$(stat -c %u "$dir")" != "$(id -u "$AGENT")" ]; then chown -R "$AGENT:$AGENT" "$dir"; fi
done

# Egress proxy and firewall. Exits non-zero (so the container stops) if they
# can't be set up. All outbound HTTP(S) has to go through the proxy.
/usr/local/lib/harness/init-firewall.sh
export HTTP_PROXY=http://127.0.0.1:3128 HTTPS_PROXY=http://127.0.0.1:3128 NO_PROXY=localhost,127.0.0.1,::1
export http_proxy="$HTTP_PROXY" https_proxy="$HTTPS_PROXY" no_proxy="$NO_PROXY"

# Claude's instructions: the base CLAUDE.md plus the variant's, then a list of
# the knowledge base's topics, one line each from its description: core and
# the variant's (in the image) and the repository's. This is the first level
# of progressive disclosure; the read-topic hook is the second.
topics() {
  for readme in "$@"; do
    if [ -f "$readme" ]; then echo "- $readme: $(sed -n 's/^description:[[:space:]]*//p' "$readme" | head -n 1)"; fi
  done
}
cat /etc/harness/claude.d/*.md > /etc/claude-code/CLAUDE.md
{ echo; echo "## Knowledge base topics"; echo
  topics /etc/harness/knowledge/*/*/README.md
  if [ -d /workspace/docs/knowledge ]; then (cd /workspace && topics docs/knowledge/*/README.md); fi
} >> /etc/claude-code/CLAUDE.md

# Mark first-run setup, folder trust and the API key as accepted, so Claude
# starts without prompts. Merged into the saved state, which persists in a
# volume between runs.
claude_json="$CLAUDE_CONFIG_DIR/.claude.json"
jq -e 'type == "object"' "$claude_json" >/dev/null 2>&1 || echo '{}' > "$claude_json"
api_key="${ANTHROPIC_API_KEY:-}"
jq --arg key "${api_key: -20}" '
  .hasCompletedOnboarding = true
  | .bypassPermissionsModeAccepted = true
  | .projects["/workspace"].hasTrustDialogAccepted = true
  | if $key == "" then . else
      .customApiKeyResponses.approved = ((.customApiKeyResponses.approved // []) + [$key] | unique)
    end
' "$claude_json" > "$claude_json.tmp"
mv "$claude_json.tmp" "$claude_json"
chown "$AGENT:$AGENT" "$claude_json"
chmod 600 "$claude_json"

# Drop privileges for good: no capabilities, and no_new_privs, so the agent
# can't change the firewall or become root again.
exec setpriv --reuid="$AGENT" --regid="$AGENT" --init-groups \
  --inh-caps=-all --bounding-set=-all --no-new-privs \
  env HOME="$AGENT_HOME" USER="$AGENT" LOGNAME="$AGENT" "$@"
