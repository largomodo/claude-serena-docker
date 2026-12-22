#!/bin/bash
# Provider openrouter for the codex harness: OpenRouter's OpenAI Responses route
# with one bearer key. Sourced by launch.sh on the host and by init-workspace.sh
# in the container; defines functions only.

# Names whose shell values must win over .env.
provider_host_source_names() {
    printf '%s\n' OPENROUTER_API_KEY OPENROUTER_CODEX_MODEL
}

# Read-only. The default is OpenRouter's `latest` alias, which needs no
# maintenance here. Quoted so the leading ~ is never tilde-expanded.
provider_host_setup() {
    provider_require_vars OPENROUTER_API_KEY
    : "${OPENROUTER_CODEX_MODEL:="~openai/gpt-sol-latest"}"
    FORWARD_NAMES+=(OPENROUTER_API_KEY OPENROUTER_CODEX_MODEL)
}

# The key stays in OPENROUTER_API_KEY (env_key); only the URL and model
# reach the requirements file.
provider_container_provision() {
    codex_write_provider openrouter OpenRouter https://openrouter.ai/api/v1 OPENROUTER_API_KEY "$OPENROUTER_CODEX_MODEL"
}
