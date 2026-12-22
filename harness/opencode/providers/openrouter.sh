#!/bin/bash
# Provider openrouter for the opencode harness: OpenCode's built-in OpenRouter
# provider with one bearer key. Sourced by launch.sh on the host and by
# init-workspace.sh in the container; defines functions only. The key lives in
# the gitignored .env next to launch.sh (or the shell) and is referenced as
# {env:OPENROUTER_API_KEY} in the system file, never written.

OPENROUTER_DEFAULT_MODEL="openrouter/~anthropic/claude-sonnet-latest"

# Names whose shell values must win over .env.
provider_host_source_names() {
    printf '%s\n' OPENROUTER_API_KEY OPENROUTER_OPENCODE_MODEL
}

# Read-only. The key is required: the provider policy admits no other
# provider, so a session without it could not reach a model. The default model
# is OpenRouter's `latest` alias; quoted so the leading ~ is never
# tilde-expanded.
provider_host_setup() {
    provider_require_vars OPENROUTER_API_KEY
    : "${OPENROUTER_OPENCODE_MODEL:=$OPENROUTER_DEFAULT_MODEL}"
    FORWARD_NAMES+=(OPENROUTER_API_KEY OPENROUTER_OPENCODE_MODEL)
}

# Pins the OpenRouter endpoint in the system file, which has the highest
# precedence, so the key can only go to openrouter.ai at provider level. Fatal
# on any failure; an empty key means the container was started without
# launch.sh.
provider_container_provision() {
    local providers
    if [ -z "${OPENROUTER_API_KEY:-}" ]; then
        echo "  Error: OPENROUTER_API_KEY is empty -- start the container with ./launch.sh --harness opencode"
        return 1
    fi
    # shellcheck disable=SC2016 # the literal {env:...} string
    providers='{"openrouter":{"settings":{"baseURL":"https://openrouter.ai/api/v1","apiKey":"{env:OPENROUTER_API_KEY}"}}}'
    if ! opencode_set_provider "$providers" "${OPENROUTER_OPENCODE_MODEL:-$OPENROUTER_DEFAULT_MODEL}" '["openrouter"]'; then
        return 1
    fi
    return 0
}
