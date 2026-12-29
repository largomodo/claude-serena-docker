#!/bin/bash
# Provider gateway for the pi harness: a company LLM gateway with one bearer
# key, reached over two routes: OpenAI Chat Completions and Anthropic Messages.
# Sourced by launch.sh on the host and by init-workspace.sh in the container;
# defines functions only. The gateway URL is private: it lives in .env only and
# is never printed. The apiKey in models.json is the literal string
# $GATEWAY_API_KEY, which Pi resolves at request time, so the key is never
# written to the state folder.

# Names whose shell values must win over .env.
provider_host_source_names() {
    printf '%s\n' GATEWAY_API_KEY GATEWAY_BASE_URL GATEWAY_MODELS GATEWAY_MESSAGES_MODELS GATEWAY_PI_MODEL
}

# PI_OFFLINE=1 stops Pi's startup requests to pi.dev; no OpenRouter key is
# forwarded, so Pi makes no OpenRouter request either. Read-only.
provider_host_setup() {
    provider_require_vars GATEWAY_API_KEY
    provider_check_root_url GATEWAY_BASE_URL
    if [ -z "${GATEWAY_MODELS:-}" ] && [ -z "${GATEWAY_MESSAGES_MODELS:-}" ]; then
        echo "Error: GATEWAY_MODELS and GATEWAY_MESSAGES_MODELS are both empty; set at least one (provider $PROVIDER)" >&2
        exit 1
    fi
    FORWARD_NAMES+=(GATEWAY_API_KEY GATEWAY_BASE_URL GATEWAY_MODELS GATEWAY_MESSAGES_MODELS GATEWAY_PI_MODEL)
    PROVIDER_ARGS+=(-e PI_OFFLINE=1)
}

# Regenerates .providers.gateway in models.json from scratch on every launch,
# so a changed URL or model list can never leave a stale entry. User tuning
# (contextWindow, reasoning, ...) lives in gateway-model-overrides.json, an
# object keyed by model ID that is merged over each generated entry. The
# Messages-route baseUrl is the gateway root; the OpenAI route appends /v1.
pi_gateway_write_models() {
    local agent="$HOME_DIR/.pi/agent"
    local overrides="$agent/gateway-model-overrides.json" ov='{}' chat msgs dup
    chat=$(pi_split_ids "${GATEWAY_MODELS:-}")
    msgs=$(pi_split_ids "${GATEWAY_MESSAGES_MODELS:-}")
    # shellcheck disable=SC2016 # jq variables, not shell expansions
    dup=$(jq -rn --arg c "$chat" --arg m "$msgs" '
        ($c | split("\n") | map(select(length > 0))) as $a
        | ($m | split("\n") | map(select(length > 0))) as $b
        | [$a[] | select(. as $x | $b | index($x))] | first // empty') || return 1
    if [ -n "$dup" ]; then
        echo "  Error: model ID '$dup' is in both GATEWAY_MODELS and GATEWAY_MESSAGES_MODELS"
        return 1
    fi
    if [ -f "$overrides" ]; then
        if ! ov=$(jq -ce 'if type == "object" then . else error("not an object") end' "$overrides" 2>/dev/null); then
            echo "  Error: $overrides is not a JSON object"
            return 1
        fi
    fi
    # shellcheck disable=SC2016 # jq variables, not shell expansions
    pi_json_edit "$agent/models.json" '
        (($c | split("\n") | map(select(length > 0))) | map({id: .})) as $chat
        | (($m | split("\n") | map(select(length > 0)))
            | map({id: ., api: "anthropic-messages", baseUrl: $base})) as $msgs
        | .providers = ((.providers // {}) + {gateway: {
            baseUrl: ($base + "/v1"),
            api: "openai-completions",
            apiKey: "$GATEWAY_API_KEY",
            authHeader: true,
            models: (($chat + $msgs) | map(. * ($ov[.id] // {})))
        }})' --arg base "$GATEWAY_BASE_URL" --arg c "$chat" --arg m "$msgs" --argjson ov "$ov"
}

# The launch chose the gateway on the command line; a persisted default for
# another provider would have no key, so it is replaced and its model dropped.
# GATEWAY_PI_MODEL, when set, must be one of the listed IDs and becomes the
# default on every launch; otherwise a stored default model is kept and a
# missing one becomes the first listed ID.
pi_gateway_write_settings() {
    local settings="$HOME_DIR/.pi/agent/settings.json" ids first pin="${GATEWAY_PI_MODEL:-}"
    ids=$(printf '%s\n%s\n' "$(pi_split_ids "${GATEWAY_MODELS:-}")" "$(pi_split_ids "${GATEWAY_MESSAGES_MODELS:-}")" | sed '/^$/d')
    first=$(printf '%s\n' "$ids" | sed -n '1p')
    if [ -n "$pin" ] && ! printf '%s\n' "$ids" | grep -Fxq -- "$pin"; then
        echo "  Error: GATEWAY_PI_MODEL is not one of the IDs in GATEWAY_MODELS or GATEWAY_MESSAGES_MODELS"
        return 1
    fi
    # shellcheck disable=SC2016 # jq variables, not shell expansions
    pi_json_edit "$settings" '
        (if .defaultProvider != "gateway" then (.defaultProvider = "gateway" | del(.defaultModel)) else . end)
        | (if $pin != "" then .defaultModel = $pin
           elif .defaultModel then .
           else .defaultModel = $first end)' --arg first "$first" --arg pin "$pin"
}

# enabledModels patterns saved under another provider can hide the gateway's
# models. That does not prove a conflict, so it is a warning.
pi_gateway_warn_conflicts() {
    local agent="$HOME_DIR/.pi/agent"
    if jq -e 'has("enabledModels")' "$agent/settings.json" >/dev/null 2>&1; then
        warn "$agent/settings.json has enabledModels -- patterns saved under another provider may hide the gateway's models"
    fi
    return 0
}

# Fatal on any failure: a session that starts after a failed write could reach
# a model through a different provider's persisted entry.
provider_container_provision() {
    if ! pi_drop_provider_state; then
        return 1
    fi
    if ! pi_gateway_write_models; then
        return 1
    fi
    if ! pi_gateway_write_settings; then
        return 1
    fi
    pi_gateway_warn_conflicts
    return 0
}
