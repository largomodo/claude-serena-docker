#!/usr/bin/env bash
# Tests for the container half of the pi providers: pi_json_edit,
# shellcheck disable=SC2034 # the GATEWAY_* variables are read by the sourced provider files
# pi_drop_provider_state, the gateway models.json regeneration, overrides,
# the duplicate-ID refusal, the gateway/openrouter provider sequence, the
# default-model variables, the auth.json warning and harness_mcp_unregister.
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
check "gateway default moved to openrouter" jqt '.defaultProvider == "openrouter"' "$SETTINGS"
# shellcheck disable=SC2088 # a literal model ID, not a path
check "alias default seeded after the gateway default" jqt '.defaultModel == "~anthropic/claude-sonnet-latest"' "$SETTINGS"
echo '{"defaultProvider":"mine","defaultModel":"m"}' > "$SETTINGS"
provider_container_provision > /dev/null
check "user's own default left alone" jqt '.defaultProvider == "mine" and .defaultModel == "m"' "$SETTINGS"
OPENROUTER_PI_MODEL=vendor/pinned
provider_container_provision > /dev/null
check "pin does not replace another provider's default" jqt '.defaultProvider == "mine" and .defaultModel == "m"' "$SETTINGS"
check "ignored pin is reported" grep -q "OPENROUTER_PI_MODEL is ignored" "$TMP/warnings"
unset OPENROUTER_PI_MODEL

# --- openrouter default model ---
fresh_home
load openrouter
check "openrouter provision on an empty state folder" provider_container_provision > /dev/null
# shellcheck disable=SC2088 # a literal model ID, not a path
check "alias default seeded" jqt '.defaultProvider == "openrouter" and .defaultModel == "~anthropic/claude-sonnet-latest"' "$SETTINGS"
echo '{"defaultProvider":"openrouter","defaultModel":"saved/model","theme":"x"}' > "$SETTINGS"
provider_container_provision > /dev/null
check "saved /model choice kept without a pin" jqt '.defaultModel == "saved/model" and .theme == "x"' "$SETTINGS"
echo '{"defaultModel":"saved/model"}' > "$SETTINGS"
provider_container_provision > /dev/null
check "saved model without a provider kept" jqt '.defaultProvider == "openrouter" and .defaultModel == "saved/model"' "$SETTINGS"
OPENROUTER_PI_MODEL=vendor/pinned
provider_container_provision > /dev/null
check "pin replaces the saved model" jqt '.defaultProvider == "openrouter" and .defaultModel == "vendor/pinned"' "$SETTINGS"
unset OPENROUTER_PI_MODEL
echo 'broken' > "$SETTINGS"
check "broken settings.json only warns under openrouter" provider_container_provision > /dev/null
check "broken settings.json warning" grep -q "could not write the default model" "$TMP/warnings"

# --- gateway default model pin ---
fresh_home
gateway_env
load gateway
GATEWAY_PI_MODEL=msg-a
check "gateway provision with a pin" provider_container_provision > /dev/null
check "gateway pin is the default" jqt '.defaultProvider == "gateway" and .defaultModel == "msg-a"' "$SETTINGS"
unset GATEWAY_PI_MODEL
provider_container_provision > /dev/null
check "stored gateway default kept without a pin" jqt '.defaultModel == "msg-a"' "$SETTINGS"
GATEWAY_PI_MODEL="chat-b[1m]"
provider_container_provision > /dev/null
check "gateway pin with glob characters" jqt '.defaultModel == "chat-b[1m]"' "$SETTINGS"
GATEWAY_PI_MODEL=chat
check_not "gateway pin outside the lists refused" provider_container_provision > /dev/null
check "refused pin leaves the default" jqt '.defaultModel == "chat-b[1m]"' "$SETTINGS"
unset GATEWAY_PI_MODEL

# --- auth.json warning (harness_provision, every provider) ---
fresh_home
WORKSPACE_DIR="$TMP/ws"
TEMPLATE_DIR="$TMP/tpl"
mkdir -p "$WORKSPACE_DIR" "$TEMPLATE_DIR"
echo sheet > "$TEMPLATE_DIR/claude-env.md"
load openrouter
echo '{}' > "$HOME_DIR/.pi/agent/auth.json"
harness_provision > /dev/null
check_not "empty auth.json is silent" grep -q "auth.json" "$TMP/warnings"
echo '{"openrouter":{"key":"x"}}' > "$HOME_DIR/.pi/agent/auth.json"
harness_provision > /dev/null
check "stored credential warned about" grep -q "auth.json holds stored credentials" "$TMP/warnings"

# --- harness_mcp_unregister ---
fresh_home
MCP="$HOME_DIR/.pi/agent/mcp.json"
check "unregister with no mcp.json succeeds" harness_mcp_unregister rea
check_not "unregister does not create mcp.json" test -e "$MCP"
echo '{"mcpServers":{"serena":{"command":"serena"},"rea":{"command":"rea"},"mine":{"url":"https://x.example"}}}' > "$MCP"
check "unregister removes the entry" harness_mcp_unregister rea
check "only the named entry is gone" jqt '(.mcpServers | keys) == ["mine","serena"]' "$MCP"
cp "$MCP" "$TMP/mcp.before"
check "unregister of an absent entry succeeds" harness_mcp_unregister kicad
check "absent entry leaves the file byte-identical" cmp -s "$MCP" "$TMP/mcp.before"

# --- harness_uninstall_skill ---
SKILLS="$HOME_DIR/.pi/agent/skills"
mkdir -p "$SKILLS/reverse-engineer-anything/sub" "$SKILLS/mine"
check "uninstall removes the skill" harness_uninstall_skill reverse-engineer-anything > /dev/null
check_not "skill directory gone" test -e "$SKILLS/reverse-engineer-anything"
check "other skill kept" test -d "$SKILLS/mine"
check "uninstall of an absent skill succeeds" harness_uninstall_skill reverse-engineer-anything
check_not "name with a slash refused" harness_uninstall_skill ../mine
check_not "empty name refused" harness_uninstall_skill ""
check "refusals removed nothing" test -d "$SKILLS/mine"

echo "pi-container-providers: $PASS passed, $FAIL failed"
if [ "$FAIL" -ne 0 ]; then exit 1; fi
