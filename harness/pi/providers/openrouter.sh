#!/bin/bash
# Provider openrouter for the pi harness. Sourced by launch.sh on the host and
# by init-workspace.sh in the container; defines functions only. The key lives
# in the gitignored .env next to launch.sh (or the shell) and is never written
# into the state folder.

# Names whose shell values must win over .env.
provider_host_source_names() {
    echo OPENROUTER_API_KEY
}

# An empty key is a warning, not an error: a Pi user may rely on a provider of
# their own in ~/.pi. Read-only.
provider_host_setup() {
    FORWARD_NAMES+=(OPENROUTER_API_KEY)
    if [ -z "${OPENROUTER_API_KEY:-}" ]; then
        echo "Warning: OPENROUTER_API_KEY is empty -- pi has no OpenRouter key. Set it in .env next to launch.sh or export it; a spending limit on the key is recommended." >&2
    fi
}

# Drops the gateway entry from models.json and moves a persisted gateway
# default back to openrouter. Every failure is a warning: a stale gateway entry
# has no key under this provider and stays unavailable in /model. A default the
# user set to another provider is left alone, and no file is created.
provider_container_provision() {
    local settings="$HOME_DIR/.pi/agent/settings.json"
    if ! pi_drop_provider_state; then
        warn "could not remove the gateway entry from ~/.pi/agent/models.json"
    fi
    if [ -f "$settings" ] && jq -e '.defaultProvider == "gateway"' "$settings" >/dev/null 2>&1; then
        if ! pi_json_edit "$settings" '.defaultProvider = "openrouter" | del(.defaultModel)'; then
            warn "could not reset defaultProvider in ~/.pi/agent/settings.json"
        fi
    fi
    return 0
}
