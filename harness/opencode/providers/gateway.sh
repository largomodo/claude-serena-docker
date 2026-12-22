#!/bin/bash
# Provider gateway for the opencode harness: a company LLM gateway with one
# bearer key, reached over two routes: OpenAI Chat Completions and Anthropic
# Messages. Sourced by launch.sh on the host and by init-workspace.sh in the
# container; defines functions only. The gateway URL is private: it lives in
# .env only and is never printed. The key is referenced as {env:GATEWAY_API_KEY}
# in the system file, which OpenCode resolves at request time, so the key is
# never written to any file.

# Names whose shell values must win over .env.
provider_host_source_names() {
    printf '%s\n' GATEWAY_API_KEY GATEWAY_BASE_URL GATEWAY_MODELS GATEWAY_MESSAGES_MODELS GATEWAY_OPENCODE_MODEL
}

# OPENCODE_DISABLE_MODELS_FETCH=1 stops the model-catalogue fetch from
# models.opencode.ai. Read-only.
provider_host_setup() {
    provider_require_vars GATEWAY_API_KEY
    provider_check_root_url GATEWAY_BASE_URL
    if [ -z "${GATEWAY_MODELS:-}" ] && [ -z "${GATEWAY_MESSAGES_MODELS:-}" ]; then
        echo "Error: GATEWAY_MODELS and GATEWAY_MESSAGES_MODELS are both empty; set at least one (provider $PROVIDER)" >&2
        exit 1
    fi
    FORWARD_NAMES+=(GATEWAY_API_KEY GATEWAY_BASE_URL GATEWAY_MODELS GATEWAY_MESSAGES_MODELS GATEWAY_OPENCODE_MODEL)
    PROVIDER_ARGS+=(-e OPENCODE_DISABLE_MODELS_FETCH=1)
}

# Writes providers.gateway (Chat Completions, baseURL root + /v1) and
# providers.gateway-messages (Messages, baseURL root + /v1 because the
# anthropic-compatible package appends /messages) into the system file, plus
# the provider policy and the startup model. A provider is present only when
# its list is non-empty. The startup model is GATEWAY_OPENCODE_MODEL, else the
# first Messages ID, else the first Chat Completions ID. Fatal on any failure.
provider_container_provision() {
    local chat msgs dup providers ids model
    if [ -z "${GATEWAY_API_KEY:-}" ] || [ -z "${GATEWAY_BASE_URL:-}" ]; then
        echo "  Error: GATEWAY_API_KEY or GATEWAY_BASE_URL is empty -- start the container with ./launch.sh --harness opencode --provider gateway"
        return 1
    fi
    chat=$(opencode_split_ids "${GATEWAY_MODELS:-}")
    msgs=$(opencode_split_ids "${GATEWAY_MESSAGES_MODELS:-}")
    if [ -z "$chat" ] && [ -z "$msgs" ]; then
        echo "  Error: GATEWAY_MODELS and GATEWAY_MESSAGES_MODELS are both empty; set at least one"
        return 1
    fi
    # shellcheck disable=SC2016 # jq variables, not shell expansions
    dup=$(jq -rn --arg c "$chat" --arg m "$msgs" '
        ($c | split("\n") | map(select(length > 0))) as $a
        | ($m | split("\n") | map(select(length > 0))) as $b
        | [$a[] | select(. as $x | $b | index($x))] | first // empty') || return 1
    if [ -n "$dup" ]; then
        echo "  Error: model ID '$dup' is in both GATEWAY_MODELS and GATEWAY_MESSAGES_MODELS"
        return 1
    fi
    # shellcheck disable=SC2016 # jq variables and the literal {env:...} string
    providers=$(jq -nc --arg base "${GATEWAY_BASE_URL:-}" --arg c "$chat" --arg m "$msgs" '
        (($c | split("\n") | map(select(length > 0))) | map({key: ., value: {}}) | from_entries) as $chat
        | (($m | split("\n") | map(select(length > 0))) | map({key: ., value: {}}) | from_entries) as $msgs
        | (if ($chat | length) > 0 then {gateway: {
            package: "@opencode/ai/providers/openai-compatible",
            settings: {baseURL: ($base + "/v1"), apiKey: "{env:GATEWAY_API_KEY}"},
            models: $chat}} else {} end)
        + (if ($msgs | length) > 0 then {"gateway-messages": {
            package: "@opencode/ai/providers/anthropic-compatible",
            settings: {baseURL: ($base + "/v1"), authToken: "{env:GATEWAY_API_KEY}"},
            models: $msgs}} else {} end)') || return 1
    # shellcheck disable=SC2016 # jq variables, not shell expansions
    ids=$(jq -c 'keys' <<< "$providers") || return 1
    model="${GATEWAY_OPENCODE_MODEL:-}"
    if [ -z "$model" ]; then
        if [ -n "$msgs" ]; then
            model="gateway-messages/$(printf '%s\n' "$msgs" | sed -n '1p')"
        else
            model="gateway/$(printf '%s\n' "$chat" | sed -n '1p')"
        fi
    fi
    if ! opencode_set_provider "$providers" "$model" "$ids"; then
        return 1
    fi
    return 0
}
