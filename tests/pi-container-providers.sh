#!/usr/bin/env bash
# Tests for the container half of the pi providers: pi_json_edit,
# shellcheck disable=SC2034 # the GATEWAY_* variables are read by the sourced provider files
# pi_drop_provider_state, the gateway models.json regeneration, overrides,
# the duplicate-ID refusal and the gateway/openrouter provider sequence.
# Needs only bash and jq, no Docker daemon. Usage: tests/pi-container-providers.sh

set -u

HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(dirname "$HERE")
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1" >&2; }
# check <description> <command...>: passes when the command succeeds.
check() {
    local desc="$1"
    shift
    if "$@"; then ok; else bad "$desc"; fi
}
# check_not <description> <command...>: passes when the command fails.
check_not() {
    local desc="$1"
    shift
    if "$@"; then bad "$desc"; else ok; fi
}

warn() { echo "WARN: $*" >> "$TMP/warnings"; }

# fresh_home: new HOME_DIR with an empty ~/.pi/agent.
fresh_home() {
    HOME_DIR=$(mktemp -d "$TMP/home.XXXXXX")
    mkdir -p "$HOME_DIR/.pi/agent"
    MODELS="$HOME_DIR/.pi/agent/models.json"
    SETTINGS="$HOME_DIR/.pi/agent/settings.json"
    : > "$TMP/warnings"
}

# load <provider>: sources pi's container.sh and the provider file in a clean state.
load() {
    unset -f provider_host_source_names provider_host_setup provider_container_provision
    # shellcheck source=/dev/null
    . "$REPO/harness/pi/container.sh"
    # shellcheck source=/dev/null
    . "$REPO/harness/pi/providers/$1.sh"
}

jqt() { jq -e "$1" "$2" > /dev/null 2>&1; }

# --- pi_json_edit ---
fresh_home
load gateway
check "pi_json_edit creates the file from {}" pi_json_edit "$TMP/new.json" '.a = 1' > /dev/null
check "pi_json_edit result" jqt '.a == 1' "$TMP/new.json"
printf 'not json' > "$TMP/bad.json"
check_not "pi_json_edit refuses invalid JSON" pi_json_edit "$TMP/bad.json" '.a = 1' > /dev/null
check "pi_json_edit leaves invalid file alone" test "$(cat "$TMP/bad.json")" = "not json"

# --- pi_drop_provider_state ---
fresh_home
echo '{"providers":{"gateway":{"x":1},"other":{"y":2}}}' > "$MODELS"
check "drop removes gateway entry" pi_drop_provider_state
check "gateway entry gone" jqt '.providers | has("gateway") | not' "$MODELS"
check "other provider kept" jqt '.providers.other.y == 2' "$MODELS"
fresh_home
check "drop with no models.json succeeds" pi_drop_provider_state
check_not "drop does not create models.json" test -e "$MODELS"
echo 'broken' > "$MODELS"
check_not "drop refuses invalid models.json" pi_drop_provider_state > /dev/null

# --- gateway provision ---
# shellcheck disable=SC2034 # read by the sourced provider file
gateway_env() {
    GATEWAY_BASE_URL=https://gw.example
    GATEWAY_MODELS="chat-a, chat-b[1m]"
    GATEWAY_MESSAGES_MODELS="msg-a"
}

fresh_home
gateway_env
load gateway
check "gateway provision succeeds" provider_container_provision > /dev/null
check "gateway openai baseUrl has /v1" jqt '.providers.gateway.baseUrl == "https://gw.example/v1"' "$MODELS"
# shellcheck disable=SC2016  # the literal string "$GATEWAY_API_KEY" is what models.json must hold
check "gateway apiKey is the literal variable name" jqt '.providers.gateway.apiKey == "$GATEWAY_API_KEY"' "$MODELS"
check "chat model with glob characters kept" jqt '[.providers.gateway.models[].id] == ["chat-a","chat-b[1m]","msg-a"]' "$MODELS"
check "messages model uses the root URL" jqt '.providers.gateway.models[2].baseUrl == "https://gw.example" and .providers.gateway.models[2].api == "anthropic-messages"' "$MODELS"
check "default provider set" jqt '.defaultProvider == "gateway" and .defaultModel == "chat-a"' "$SETTINGS"

# regeneration drops stale models and keeps other providers
echo '{"providers":{"other":{"z":1},"gateway":{"models":[{"id":"stale"}]}}}' > "$MODELS"
GATEWAY_MODELS="chat-a"
GATEWAY_MESSAGES_MODELS=""
check "gateway provision regenerates" provider_container_provision > /dev/null
check "stale model dropped" jqt '[.providers.gateway.models[].id] == ["chat-a"]' "$MODELS"
check "other provider kept on regeneration" jqt '.providers.other.z == 1' "$MODELS"

# overrides merge over the generated entry
echo '{"chat-a":{"contextWindow":12345}}' > "$HOME_DIR/.pi/agent/gateway-model-overrides.json"
check "provision with overrides" provider_container_provision > /dev/null
check "override merged" jqt '.providers.gateway.models[0].contextWindow == 12345' "$MODELS"
echo '[1]' > "$HOME_DIR/.pi/agent/gateway-model-overrides.json"
check_not "non-object overrides refused" provider_container_provision > /dev/null

# duplicate IDs
fresh_home
gateway_env
GATEWAY_MODELS="same"
GATEWAY_MESSAGES_MODELS="same"
check_not "duplicate model ID refused" provider_container_provision > /dev/null

# an existing default for another provider is replaced, its model dropped
fresh_home
gateway_env
echo '{"defaultProvider":"openrouter","defaultModel":"x/y"}' > "$SETTINGS"
provider_container_provision > /dev/null
check "other default replaced" jqt '.defaultProvider == "gateway" and .defaultModel == "chat-a"' "$SETTINGS"

# --- openrouter provision after gateway ---
load openrouter
check "openrouter provision succeeds" provider_container_provision > /dev/null
check "gateway entry removed under openrouter" jqt '(.providers // {}) | has("gateway") | not' "$MODELS"
check "gateway default moved to openrouter" jqt '.defaultProvider == "openrouter" and (has("defaultModel") | not)' "$SETTINGS"
echo '{"defaultProvider":"mine","defaultModel":"m"}' > "$SETTINGS"
provider_container_provision > /dev/null
check "user's own default left alone" jqt '.defaultProvider == "mine" and .defaultModel == "m"' "$SETTINGS"

echo "pi-container-providers: $PASS passed, $FAIL failed"
if [ "$FAIL" -ne 0 ]; then exit 1; fi
