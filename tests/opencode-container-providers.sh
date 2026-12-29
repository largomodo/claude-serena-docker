#!/usr/bin/env bash
# Tests for the container half of the opencode harness: the system-file merge
# helper, harness_provision, harness_mcp_register and the gateway and
# openrouter provider steps. Needs only bash and jq, no Docker daemon (a fake opencode stands in
# for the binary). Usage: tests/opencode-container-providers.sh
# shellcheck disable=SC2034,SC2016 # provider variables are read by the sourced files; bash -c bodies are single-quoted on purpose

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

# Fake opencode: records its arguments, exits with $FAKE_OPENCODE_STATUS.
mkdir -p "$TMP/bin"
cat > "$TMP/bin/opencode" <<'FAKE'
#!/bin/bash
echo "$*" >> "$FAKE_OPENCODE_LOG"
exit "${FAKE_OPENCODE_STATUS:-0}"
FAKE
chmod +x "$TMP/bin/opencode"
PATH="$TMP/bin:$PATH"
FAKE_OPENCODE_LOG="$TMP/opencode.log"
export FAKE_OPENCODE_LOG

# fresh_env: new HOME_DIR, WORKSPACE_DIR, TEMPLATE_DIR (with the tool sheet)
# and a system file path that does not exist yet.
fresh_env() {
    HOME_DIR=$(mktemp -d "$TMP/home.XXXXXX")
    WORKSPACE_DIR=$(mktemp -d "$TMP/ws.XXXXXX")
    TEMPLATE_DIR=$(mktemp -d "$TMP/tpl.XXXXXX")
    echo "tool sheet" > "$TEMPLATE_DIR/claude-env.md"
    PERSIST_DIR=$WORKSPACE_DIR/.opencodeproject
    VARIANT=c
    SYS=$(mktemp -d "$TMP/etc.XXXXXX")/opencode.json
    CLAUDE_ENV_OPENCODE_SYSTEM_CONFIG=$SYS
    export CLAUDE_ENV_OPENCODE_SYSTEM_CONFIG
    unset FAKE_OPENCODE_STATUS GATEWAY_BASE_URL GATEWAY_MODELS GATEWAY_MESSAGES_MODELS GATEWAY_OPENCODE_MODEL OPENROUTER_OPENCODE_MODEL
    GATEWAY_API_KEY=fixture-secret
    OPENROUTER_API_KEY=fixture-secret
    : > "$TMP/warnings"
    : > "$FAKE_OPENCODE_LOG"
}

# load <provider>: sources the opencode container.sh and the provider file in a clean state.
load() {
    unset -f provider_host_source_names provider_host_setup provider_container_provision
    # shellcheck source=/dev/null
    . "$REPO/harness/opencode/container.sh"
    # shellcheck source=/dev/null
    . "$REPO/harness/opencode/providers/$1.sh"
}

jqt() { jq -e "$1" "$SYS" > /dev/null 2>&1; }
no_text() { ! grep -qF -- "$1" "$SYS"; }
has_text() { grep -qF -- "$1" "$SYS"; }

gateway_env() {
    GATEWAY_BASE_URL=https://gw.fixture.example
    GATEWAY_MODELS="chat-a, chat-b[1m]"
    GATEWAY_MESSAGES_MODELS="msg-a"
}

# --- opencode_system_config_edit ---
fresh_env
load gateway
check "edit creates the file from {}" opencode_system_config_edit '.a = 1'
check "edit result" jqt '.a == 1'
check "edit merges, keeping other keys" opencode_system_config_edit '.b = 2'
check "edit kept earlier key" jqt '.a == 1 and .b == 2'
printf 'not json' > "$SYS"
check_not "edit refuses invalid JSON" opencode_system_config_edit '.a = 1' > /dev/null
check "edit leaves invalid file alone" test "$(cat "$SYS")" = "not json"
check "no temp file left behind" test "$(find "$(dirname "$SYS")" -type f | wc -l)" -eq 1

# --- opencode_split_ids ---
check "split trims and drops empties, keeps glob characters" test "$(opencode_split_ids ' a , b[1m] ,, c ' | tr '\n' '|')" = "a|b[1m]|c|"

# --- harness_provision ---
fresh_env
load gateway
check "provision succeeds" harness_provision > /dev/null
check "tool sheet delivered" test "$(cat "$HOME_DIR/.config/opencode/AGENTS.md")" = "tool sheet"
check "service disabled through opencode" grep -qx 'service set disabled true' "$FAKE_OPENCODE_LOG"
check "permissions allow-all" jqt '.permissions == [{"action":"*","resource":"*","effect":"allow"}]'
check "web search allowed" jqt '.policies == [{"action":"websearch.use","resource":"*","effect":"allow"}]'
check "update and share off" jqt '.update == "disable" and .share == "disabled"'
check "no warning without project files" test ! -s "$TMP/warnings"
echo '{"stale":true}' > "$SYS"
harness_provision > /dev/null
check "provision rebuilds the file from {}" jqt 'has("stale") | not'
touch "$WORKSPACE_DIR/opencode.json" "$WORKSPACE_DIR/opencode.jsonc"
mkdir "$WORKSPACE_DIR/.opencode"
: > "$TMP/warnings"
harness_provision > /dev/null
check "three project warnings" test "$(wc -l < "$TMP/warnings")" -eq 3
check_not "missing sheet exits 1" bash -c '. "$1"; HOME_DIR=$2; TEMPLATE_DIR=$3/none; WORKSPACE_DIR=$4; VARIANT=c; warn() { :; }; harness_provision' _ "$REPO/harness/opencode/container.sh" "$HOME_DIR" "$TMP" "$WORKSPACE_DIR" > /dev/null
check_not "failing service command exits 1" env FAKE_OPENCODE_STATUS=1 bash -c '. "$1"; HOME_DIR=$2; TEMPLATE_DIR=$3; WORKSPACE_DIR=$4; VARIANT=c; warn() { :; }; harness_provision' _ "$REPO/harness/opencode/container.sh" "$HOME_DIR" "$TEMPLATE_DIR" "$WORKSPACE_DIR" > /dev/null

# --- gateway, both lists ---
fresh_env
gateway_env
load gateway
harness_provision > /dev/null
check "gateway provision succeeds" provider_container_provision > /dev/null
check "chat provider shape" jqt '.providers.gateway.package == "@opencode/ai/providers/openai-compatible" and .providers.gateway.settings.baseURL == "https://gw.fixture.example/v1" and .providers.gateway.settings.apiKey == "{env:GATEWAY_API_KEY}"'
check "chat models with glob characters kept" jqt '(.providers.gateway.models | keys) == ["chat-a","chat-b[1m]"]'
check "messages provider shape" jqt '.providers["gateway-messages"].package == "@opencode/ai/providers/anthropic-compatible" and .providers["gateway-messages"].settings.baseURL == "https://gw.fixture.example/v1" and .providers["gateway-messages"].settings.authToken == "{env:GATEWAY_API_KEY}" and (.providers["gateway-messages"].settings | has("apiKey") | not)'
check "messages models" jqt '(.providers["gateway-messages"].models | keys) == ["msg-a"]'
check "default model is the first messages ID" jqt '.model == "gateway-messages/msg-a"'
check "provider policy denies * then allows both" jqt '[.policies[] | select(.action == "provider.use")] == [{"action":"provider.use","resource":"*","effect":"deny"},{"action":"provider.use","resource":"gateway","effect":"allow"},{"action":"provider.use","resource":"gateway-messages","effect":"allow"}]'
check "common keys survive the provider step" jqt '.permissions[0].effect == "allow" and (.policies | map(select(.action == "websearch.use")) | length) == 1 and .update == "disable"'
check "key value never written" no_text fixture-secret
check "env reference written" has_text '{env:GATEWAY_API_KEY}'
check "gateway URL not in any other state file" test "$(grep -rlF gw.fixture.example "$HOME_DIR" "$WORKSPACE_DIR" 2>/dev/null | wc -l)" -eq 0

# explicit model
GATEWAY_OPENCODE_MODEL="gateway/chat-b[1m]"
provider_container_provision > /dev/null
check "explicit model used" jqt '.model == "gateway/chat-b[1m]"'
GATEWAY_OPENCODE_MODEL="other/x"
check_not "model prefix not a written provider refused" provider_container_provision > /dev/null
unset GATEWAY_OPENCODE_MODEL

# only chat list
GATEWAY_MESSAGES_MODELS=""
provider_container_provision > /dev/null
check "chat-only has no messages provider" jqt '(.providers | keys) == ["gateway"]'
check "chat-only default model" jqt '.model == "gateway/chat-a"'
check "chat-only policy" jqt '[.policies[] | select(.action == "provider.use") | .resource] == ["*","gateway"]'

# only messages list
GATEWAY_MODELS=""
GATEWAY_MESSAGES_MODELS="msg-a"
provider_container_provision > /dev/null
check "messages-only has no chat provider" jqt '(.providers | keys) == ["gateway-messages"]'
check "messages-only policy" jqt '[.policies[] | select(.action == "provider.use") | .resource] == ["*","gateway-messages"]'

# both empty, duplicate
GATEWAY_MODELS=""
GATEWAY_MESSAGES_MODELS=""
check_not "both lists empty refused" provider_container_provision > /dev/null
GATEWAY_MODELS="same"
GATEWAY_MESSAGES_MODELS="same"
check_not "duplicate model ID refused" provider_container_provision > /dev/null

# invalid system file stays untouched and the step fails
gateway_env
printf 'not json' > "$SYS"
check_not "invalid system file fails the provider step" provider_container_provision > /dev/null
check "invalid system file left untouched" test "$(cat "$SYS")" = "not json"

# --- openrouter after gateway ---
fresh_env
gateway_env
load gateway
harness_provision > /dev/null
provider_container_provision > /dev/null
load openrouter
check "openrouter provision succeeds" provider_container_provision > /dev/null
check "providers replaced wholesale" jqt '(.providers | keys) == ["openrouter"]'
check "openrouter endpoint pinned and key referenced" jqt '.providers.openrouter.settings.baseURL == "https://openrouter.ai/api/v1" and .providers.openrouter.settings.apiKey == "{env:OPENROUTER_API_KEY}"'
check "default model" jqt '.model == "openrouter/~anthropic/claude-sonnet-latest"'
check "gateway allow rule replaced" jqt '[.policies[] | select(.action == "provider.use")] == [{"action":"provider.use","resource":"*","effect":"deny"},{"action":"provider.use","resource":"openrouter","effect":"allow"}]'
check "websearch rule kept" jqt '[.policies[] | select(.action == "websearch.use")] | length == 1'
check "key value never written" no_text fixture-secret
check "gateway URL gone" no_text gw.fixture.example
OPENROUTER_OPENCODE_MODEL="openrouter/vendor/model"
provider_container_provision > /dev/null
check "explicit openrouter model" jqt '.model == "openrouter/vendor/model"'
OPENROUTER_OPENCODE_MODEL="gateway/x"
check_not "openrouter model with another prefix refused" provider_container_provision > /dev/null
unset OPENROUTER_OPENCODE_MODEL
OPENROUTER_API_KEY=""
check_not "empty OPENROUTER_API_KEY refused" provider_container_provision > /dev/null
OPENROUTER_API_KEY=fixture-secret

# --- harness_mcp_register ---
fresh_env
load gateway
check "register direct with env containing =" harness_mcp_register serena direct A=x=y B=z -- /usr/bin/serena start --flag
check "direct entry shape" jqt '.mcp.servers.serena == {"type":"local","command":["/usr/bin/serena","start","--flag"],"environment":{"A":"x=y","B":"z"},"protocol":"legacy","codemode":false}'
check "register deferred" harness_mcp_register rea deferred -- rea mcp
check "deferred entry codemode true, no env" jqt '.mcp.servers.rea.codemode == true and .mcp.servers.rea.environment == {}'
harness_mcp_register serena direct -- other cmd
check "repeated registration converges to one entry" jqt '(.mcp.servers | keys) == ["rea","serena"] and .mcp.servers.serena.command == ["other","cmd"] and .mcp.servers.serena.environment == {}'
check_not "bad exposure refused" harness_mcp_register x bogus -- cmd
check_not "env name with a bad character refused" harness_mcp_register x direct 'A-B=1' -- cmd
check_not "env value with {env: refused" harness_mcp_register x direct 'A={env:HOME}' -- cmd
check_not "env value with {file: refused" harness_mcp_register x direct 'A={file:/etc/passwd}' -- cmd
check "refused registrations wrote nothing" jqt '.mcp.servers | has("x") | not'
printf 'not json' > "$SYS"
check_not "invalid system file fails registration" harness_mcp_register serena direct -- cmd
check "invalid file untouched by registration" test "$(cat "$SYS")" = "not json"

# --- harness_mcp_unregister ---
fresh_env
load gateway
check "unregister on an empty system file succeeds" harness_mcp_unregister rea
harness_mcp_register serena direct -- serena start
harness_mcp_register rea deferred -- rea mcp
check "unregister removes the entry" harness_mcp_unregister rea
check "only the named entry is gone" jqt '(.mcp.servers | keys) == ["serena"]'
check "unregister of an absent entry succeeds" harness_mcp_unregister kicad

# --- the three steps preserve each other's keys, in any order ---
fresh_env
gateway_env
load gateway
harness_mcp_register serena direct -- serena start
harness_provision > /dev/null
check "provision rebuilds, dropping the earlier MCP entry" jqt '(.mcp // {}) | has("servers") | not'
provider_container_provision > /dev/null
harness_mcp_register serena direct -- serena start
check "provision, provider and MCP keep each other's keys" jqt 'has("permissions") and has("providers") and has("model") and (.mcp.servers | has("serena")) and has("update")'
harness_mcp_register rea deferred -- rea mcp
check "MCP step preserves providers and policies" jqt '(.providers | has("gateway")) and (.policies | length) == 4'

# --- harness_uninstall_skill ---
SKILLS="$HOME_DIR/.config/opencode/skills"
mkdir -p "$SKILLS/reverse-engineer-anything/sub" "$SKILLS/mine"
check "uninstall removes the skill" harness_uninstall_skill reverse-engineer-anything > /dev/null
check_not "skill directory gone" test -e "$SKILLS/reverse-engineer-anything"
check "other skill kept" test -d "$SKILLS/mine"
check "uninstall of an absent skill succeeds" harness_uninstall_skill reverse-engineer-anything
check_not "name with a slash refused" harness_uninstall_skill ../mine
check_not "empty name refused" harness_uninstall_skill ""
check "refusals removed nothing" test -d "$SKILLS/mine"

echo "opencode-container-providers: $PASS passed, $FAIL failed"
if [ "$FAIL" -ne 0 ]; then exit 1; fi
