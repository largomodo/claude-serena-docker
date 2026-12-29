#!/usr/bin/env bash
# Needs bash and python3 only; no Docker daemon.
# Tests for the container half of the codex harness: codex_toml_string,
# codex_write_provider (requirements file and system config.toml), the two
# provider files, and harness_provision (tool sheet, one-time config.toml seed,
# project-model warning). Needs only bash and python3 (tomllib).
# Usage: tests/codex-container-providers.sh
# shellcheck disable=SC2034 # the variables below are read by the sourced hook and provider files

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

# fresh_env: new home, workspace, template and requirements directories.
fresh_env() {
    local root
    root=$(mktemp -d "$TMP/env.XXXXXX")
    HOME_DIR="$root/home"
    WORKSPACE_DIR="$root/workspace"
    TEMPLATE_DIR="$root/template"
    PERSIST_DIR="$WORKSPACE_DIR/.codexproject"
    VARIANT=c
    mkdir -p "$HOME_DIR" "$WORKSPACE_DIR" "$TEMPLATE_DIR" "$root/etc"
    echo "tool sheet" > "$TEMPLATE_DIR/claude-env.md"
    CODEX_REQUIREMENTS_FILE="$root/etc/requirements.toml"
    REQ="$CODEX_REQUIREMENTS_FILE"
    SYSCFG="$root/etc/config.toml"
    USERCFG="$HOME_DIR/.codex/config.toml"
    : > "$TMP/warnings"
}

# load [<provider>]: sources codex's container.sh and, when named, a provider
# file, in a clean state.
load() {
    unset -f provider_host_source_names provider_host_setup provider_container_provision
    # shellcheck source=/dev/null
    . "$REPO/harness/codex/container.sh"
    if [ "$#" -gt 0 ]; then
        # shellcheck source=/dev/null
        . "$REPO/harness/codex/providers/$1.sh"
    fi
}

# toml <file> <python expression over d>: passes when the file parses as TOML
# and the expression is true.
toml() {
    python3 -I -c 'import sys, tomllib
d = tomllib.load(open(sys.argv[1], "rb"))
sys.exit(0 if eval(sys.argv[2]) else 1)' "$1" "$2" 2> /dev/null
}

# --- codex_toml_string ---
fresh_env
load
check "plain value is quoted" test "$(codex_toml_string f 'abc-1.2/x')" = '"abc-1.2/x"'
check "tilde and brackets pass" test "$(codex_toml_string f '~openai/gpt[1m]')" = '"~openai/gpt[1m]"'
check_not "double quote refused" codex_toml_string f 'a"b' > /dev/null 2>&1
check_not "backslash refused" codex_toml_string f 'a\b' > /dev/null 2>&1
check_not "newline refused" codex_toml_string f $'a\nb' > /dev/null 2>&1
msg=$(codex_toml_string "base URL" 'secret"value' 2>&1)
check "refusal names the field" grep -q "base URL" <<< "$msg"
check_not "refusal does not print the value" grep -q "secret" <<< "$msg"

# --- codex_write_provider ---
fresh_env
load
check "write succeeds" codex_write_provider gateway Gateway http://gw.invalid/v1 GATEWAY_API_KEY model-a
check "requirements: provider enforced" toml "$REQ" 'd["model_provider"] == "gateway"'
check "requirements: provider table" toml "$REQ" \
    'd["model_providers"]["gateway"] == {"name": "Gateway", "base_url": "http://gw.invalid/v1", "env_key": "GATEWAY_API_KEY", "wire_api": "responses", "requires_openai_auth": False}'
check "requirements: ephemeral credential store" toml "$REQ" 'd["cli_auth_credentials_store"] == "ephemeral"'
check "requirements: update check and feedback off" toml "$REQ" \
    'd["check_for_update_on_startup"] is False and d["feedback"]["enabled"] is False'
check "requirements: no model key" toml "$REQ" '"model" not in d and "models" not in d'
check "system config: model only" toml "$SYSCFG" 'd == {"model": "model-a"}'
check "no temp files left" test "$(find "$(dirname "$REQ")" -type f | wc -l)" -eq 2
check_not "user config untouched" test -e "$USERCFG"

check_not "invalid provider id refused" codex_write_provider 'Bad Id' n http://x K m > /dev/null 2>&1
check_not "quote in URL refused" codex_write_provider gateway n 'http://x"y' K m > /dev/null 2>&1
check_not "quote in model refused" codex_write_provider gateway n http://x K 'm"x' > /dev/null 2>&1
check "refused write leaves the previous file" toml "$REQ" 'd["model_provider"] == "gateway"'

check "second provider replaces the first" codex_write_provider openrouter OpenRouter https://openrouter.ai/api/v1 OPENROUTER_API_KEY m2
check "only the second provider remains" toml "$REQ" \
    'd["model_provider"] == "openrouter" and list(d["model_providers"]) == ["openrouter"]'
check "model replaced" toml "$SYSCFG" 'd == {"model": "m2"}'

CODEX_REQUIREMENTS_FILE="$TMP/missing-dir/requirements.toml"
check_not "unwritable requirements directory fails" codex_write_provider gateway n http://x K m > /dev/null 2>&1

# --- provider files ---
fresh_env
load gateway
GATEWAY_API_KEY=fake-secret-key
GATEWAY_BASE_URL=http://gw.invalid
GATEWAY_CODEX_MODEL=gw-model
check "gateway provision" provider_container_provision
check "gateway: /v1 appended to the root URL" toml "$REQ" \
    'd["model_providers"]["gateway"]["base_url"] == "http://gw.invalid/v1"'
check "gateway: key read from GATEWAY_API_KEY" toml "$REQ" \
    'd["model_providers"]["gateway"]["env_key"] == "GATEWAY_API_KEY"'
check "gateway: model" toml "$SYSCFG" 'd["model"] == "gw-model"'
check_not "gateway: key value never written" grep -rq fake-secret-key "$(dirname "$REQ")"

load openrouter
OPENROUTER_API_KEY=fake-or-key
OPENROUTER_CODEX_MODEL='~openai/gpt-sol-latest'
check "openrouter provision" provider_container_provision
check "openrouter: fixed URL and key name" toml "$REQ" \
    'd["model_provider"] == "openrouter" and d["model_providers"]["openrouter"]["base_url"] == "https://openrouter.ai/api/v1" and d["model_providers"]["openrouter"]["env_key"] == "OPENROUTER_API_KEY"'
check "openrouter: gateway table gone" toml "$REQ" '"gateway" not in d["model_providers"]'
check "openrouter: alias model kept verbatim" toml "$SYSCFG" 'd["model"] == "~openai/gpt-sol-latest"'
check_not "openrouter: key value never written" grep -rq fake-or-key "$(dirname "$REQ")"

# --- harness_provision ---
fresh_env
load
check "provision succeeds" harness_provision > /dev/null
check "tool sheet delivered as AGENTS.md" cmp -s "$TEMPLATE_DIR/claude-env.md" "$HOME_DIR/.codex/AGENTS.md"
check "config.toml seeded" toml "$USERCFG" \
    'd == {"approval_policy": "never", "sandbox_mode": "danger-full-access", "analytics": {"enabled": False}}'
check "no warning without a project config" test ! -s "$TMP/warnings"

printf 'approval_policy = "on-request"\n' > "$USERCFG"
echo "newer sheet" > "$TEMPLATE_DIR/claude-env.md"
harness_provision > /dev/null
check "user's config.toml is not overwritten" toml "$USERCFG" 'd == {"approval_policy": "on-request"}'
check "tool sheet refreshed on every launch" grep -q "newer sheet" "$HOME_DIR/.codex/AGENTS.md"

mkdir -p "$WORKSPACE_DIR/.codex"
printf 'model = "project-model"\n' > "$WORKSPACE_DIR/.codex/config.toml"
harness_provision > /dev/null
check "project config with model warns" grep -q "sets model" "$TMP/warnings"
: > "$TMP/warnings"
printf '[tui]\nnotifications = true\n' > "$WORKSPACE_DIR/.codex/config.toml"
harness_provision > /dev/null
check "project config without model does not warn" test ! -s "$TMP/warnings"

rm "$TEMPLATE_DIR/claude-env.md"
# harness_provision exits on a missing sheet, so it runs in a subshell.
check_not "missing tool sheet is fatal" eval '( harness_provision ) > /dev/null 2>&1'

# --- hooks with fixed answers ---
check "serena context" test "$(harness_serena_context)" = codex
check "start hint" test "$(harness_start_hint)" = codex

# --- harness_uninstall_skill ---
SKILLS="$HOME_DIR/.codex/skills"
mkdir -p "$SKILLS/reverse-engineer-anything/sub" "$SKILLS/mine"
check "uninstall removes the skill" harness_uninstall_skill reverse-engineer-anything > /dev/null
check_not "skill directory gone" test -e "$SKILLS/reverse-engineer-anything"
check "other skill kept" test -d "$SKILLS/mine"
check "uninstall of an absent skill succeeds" harness_uninstall_skill reverse-engineer-anything
check_not "name with a slash refused" harness_uninstall_skill ../mine
check_not "empty name refused" harness_uninstall_skill ""
check "refusals removed nothing" test -d "$SKILLS/mine"

echo "codex-container-providers: $PASS passed, $FAIL failed"
if [ "$FAIL" -ne 0 ]; then exit 1; fi
