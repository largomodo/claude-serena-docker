#!/bin/bash
# Provider gateway for the claude harness: a company LLM gateway that serves
# Anthropic Messages at its root, with one bearer key. Sourced by launch.sh on
# the host; defines functions only. The gateway URL is private: it lives in
# .env only and is never printed.
#
# The variable set follows the OpenRouter-derived guide for Claude Code against
# a bearer gateway and is applied to the gateway as an inference; a rejected
# beta header in a real session is the signal to add
# CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS=1 to PROVIDER_ARGS.

# Names whose shell values must win over .env.
provider_host_source_names() {
    printf '%s\n' GATEWAY_API_KEY GATEWAY_BASE_URL \
        GATEWAY_FABLE_MODEL GATEWAY_OPUS_MODEL GATEWAY_SONNET_MODEL \
        GATEWAY_HAIKU_MODEL GATEWAY_SUBAGENT_MODEL
}

# Validates, then forwards through claude_bearer_setup (host.sh). The gateway
# may not serve Claude Code's default small model, so an unset
# GATEWAY_HAIKU_MODEL is worth a warning.
provider_host_setup() {
    provider_check_root_url GATEWAY_BASE_URL
    claude_bearer_setup GATEWAY_API_KEY "$GATEWAY_BASE_URL" GATEWAY
    if [ -z "${GATEWAY_HAIKU_MODEL:-}" ]; then
        echo "Warning: GATEWAY_HAIKU_MODEL is empty; the gateway may not serve Claude Code's default small model" >&2
    fi
}

# Container half: a container started without launch.sh has no forwarded
# credential, and claude would fall back to a stored login or Anthropic while
# the marker names this provider, so an empty token or URL ends the launch.
provider_container_provision() {
    if [ -z "${ANTHROPIC_BASE_URL:-}" ] || [ -z "${ANTHROPIC_AUTH_TOKEN:-}" ]; then
        echo "  Error: provider gateway needs ANTHROPIC_BASE_URL and ANTHROPIC_AUTH_TOKEN; start this container with ./launch.sh --provider gateway"
        return 1
    fi
    return 0
}
