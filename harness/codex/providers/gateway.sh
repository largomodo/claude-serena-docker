#!/bin/bash
# Provider gateway for the codex harness: a company LLM gateway serving OpenAI
# Responses under /v1 with one bearer key. Sourced by launch.sh on the host and
# by init-workspace.sh in the container; defines functions only. The gateway URL
# is private: it lives in .env only and is never printed.

# Names whose shell values must win over .env.
provider_host_source_names() {
    printf '%s\n' GATEWAY_API_KEY GATEWAY_BASE_URL GATEWAY_CODEX_MODEL
}

# Read-only. The model is required: Codex has no useful default for a gateway.
provider_host_setup() {
    provider_require_vars GATEWAY_API_KEY GATEWAY_CODEX_MODEL
    provider_check_root_url GATEWAY_BASE_URL
    FORWARD_NAMES+=(GATEWAY_API_KEY GATEWAY_BASE_URL GATEWAY_CODEX_MODEL)
}

# The key stays in the environment (env_key); only the URL and model are
# written, to the enforced requirements file.
provider_container_provision() {
    codex_write_provider gateway Gateway "$GATEWAY_BASE_URL/v1" GATEWAY_API_KEY "$GATEWAY_CODEX_MODEL"
}
