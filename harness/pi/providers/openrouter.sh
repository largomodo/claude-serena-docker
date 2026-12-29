#!/bin/bash
# Provider openrouter for the pi harness. Sourced by launch.sh on the host and
# by init-workspace.sh in the container; defines functions only. The key lives
# in the gitignored .env next to launch.sh (or the shell) and is never written
# into the state folder.

# Startup model when OPENROUTER_PI_MODEL is unset and the state folder holds no
# default: OpenRouter's `latest` alias, as under opencode. Quoted so the
# leading ~ is never tilde-expanded.
OPENROUTER_DEFAULT_MODEL="~anthropic/claude-sonnet-latest"

# Names whose shell values must win over .env.
provider_host_source_names() {
    printf '%s\n' OPENROUTER_API_KEY OPENROUTER_PI_MODEL
}

# An empty key is a warning, not an error: a Pi user may rely on a provider of
# their own in ~/.pi. OPENROUTER_PI_MODEL is forwarded only when set (launch.sh
# drops empty values), so the container half can tell a pin from no pin.
# Read-only.
provider_host_setup() {
    FORWARD_NAMES+=(OPENROUTER_API_KEY OPENROUTER_PI_MODEL)
    if [ -z "${OPENROUTER_API_KEY:-}" ]; then
        echo "Warning: OPENROUTER_API_KEY is empty -- pi has no OpenRouter key. Set it in .env next to launch.sh or export it; a spending limit on the key is recommended." >&2
    fi
}

# Writes the default model into settings.json. A default the user set to
# another provider is left alone (and a pin is then reported as unused). With
# OPENROUTER_PI_MODEL set, that ID becomes the default on every launch; without
# it the alias is seeded only when no default model is stored, so a model saved
# with /model survives.
pi_openrouter_write_default() {
    local settings="$HOME_DIR/.pi/agent/settings.json" pin="${OPENROUTER_PI_MODEL:-}"
    if [ -f "$settings" ] && jq -e '.defaultProvider != null and .defaultProvider != "openrouter"' "$settings" >/dev/null 2>&1; then
        if [ -n "$pin" ]; then
            warn "OPENROUTER_PI_MODEL is ignored: ~/.pi/agent/settings.json sets another defaultProvider"
        fi
        return 0
    fi
    # shellcheck disable=SC2016 # jq variables, not shell expansions
    pi_json_edit "$settings" '
        .defaultProvider = "openrouter"
        | (if $pin != "" then .defaultModel = $pin
           elif .defaultModel then .
           else .defaultModel = $fallback end)' --arg pin "$pin" --arg fallback "$OPENROUTER_DEFAULT_MODEL"
}

# Drops the gateway entry from models.json, moves a persisted gateway default
# back to openrouter and writes the default model. Every failure is a warning:
# a stale gateway entry has no key under this provider and stays unavailable in
# /model, and a session without a default model still starts.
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
    if ! pi_openrouter_write_default; then
        warn "could not write the default model to ~/.pi/agent/settings.json -- pick one with /model"
    fi
    return 0
}
