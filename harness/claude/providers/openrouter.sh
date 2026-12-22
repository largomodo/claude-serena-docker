#!/bin/bash
# Provider openrouter for the claude harness: OpenRouter's Anthropic-compatible
# endpoint with one bearer key. Sourced by launch.sh on the host; defines
# functions only.

# Names whose shell values must win over .env.
provider_host_source_names() {
    printf '%s\n' OPENROUTER_API_KEY \
        OPENROUTER_FABLE_MODEL OPENROUTER_OPUS_MODEL OPENROUTER_SONNET_MODEL \
        OPENROUTER_HAIKU_MODEL OPENROUTER_SUBAGENT_MODEL
}

# The defaults are OpenRouter's `latest` aliases, which need no maintenance
# here. /fast needs versioned IDs, which a user sets in .env. Discovery lets
# Claude Code list OpenRouter's models; the org check does not apply to a
# bearer key.
provider_host_setup() {
    : "${OPENROUTER_FABLE_MODEL:=~anthropic/claude-fable-latest[1m]}"
    : "${OPENROUTER_OPUS_MODEL:=~anthropic/claude-opus-latest[1m]}"
    : "${OPENROUTER_SONNET_MODEL:=~anthropic/claude-sonnet-latest[1m]}"
    : "${OPENROUTER_HAIKU_MODEL:=~anthropic/claude-haiku-latest[1m]}"
    : "${OPENROUTER_SUBAGENT_MODEL:=~anthropic/claude-sonnet-latest[1m]}"
    claude_bearer_setup OPENROUTER_API_KEY https://openrouter.ai/api OPENROUTER
    PROVIDER_ARGS+=(-e CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY=1 -e CLAUDE_CODE_SKIP_FAST_MODE_ORG_CHECK=1)
}

# Container half: a container started without launch.sh has no forwarded
# credential, and claude would fall back to a stored login or Anthropic while
# the marker names this provider, so an empty token or URL ends the launch.
provider_container_provision() {
    if [ -z "${ANTHROPIC_BASE_URL:-}" ] || [ -z "${ANTHROPIC_AUTH_TOKEN:-}" ]; then
        echo "  Error: provider openrouter needs ANTHROPIC_BASE_URL and ANTHROPIC_AUTH_TOKEN; start this container with ./launch.sh --provider openrouter"
        return 1
    fi
    return 0
}
