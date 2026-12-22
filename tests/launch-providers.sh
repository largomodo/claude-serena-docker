#!/bin/bash
# Host-side test for the provider plumbing in launch.sh and the harness provider
# files. Needs no Docker daemon: a fake `docker` first on PATH answers
# `image inspect` and records the `docker run` argument vector. Runs a temp copy
# of launch.sh and harness/ with a fixture .env of fake values and never reads
# the repository's .env. Every launch uses variant c, which probes nothing on
# the host. Usage: tests/launch-providers.sh

set -u

HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(dirname "$HERE")
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

PASS=0
FAIL=0
NPROJ=0
RC=0
P=""
RUN_FILE="$TMP/run.vec"
ENV_FILE="$TMP/run.env"
LAUNCH_ENV=()

# Fake values; none may ever appear in the recorded docker run vector (no secret value on the docker run argument list).
SECRETS=(fixture-oauth-secret fixture-openrouter-secret fixture-gateway-secret
    shell-oauth-secret shell-openrouter-secret shell-gateway-secret)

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

setup_repo() {
    mkdir -p "$TMP/repo" "$TMP/bin"
    cp "$REPO/launch.sh" "$TMP/repo/launch.sh"
    cp -r "$REPO/harness" "$TMP/repo/harness"
    cat > "$TMP/bin/docker" <<'FAKE'
#!/bin/bash
# Fake docker for tests/launch-providers.sh.
case "$1" in
    image)
        printf '%s\n' "${FAKE_LABEL-1}"
        exit "${FAKE_INSPECT_STATUS:-0}"
        ;;
    run)
        shift
        printf '%s\0' "$@" > "$FAKE_RUN_FILE"
        args=("$@")
        for ((i = 0; i < ${#args[@]}; i++)); do
            if [ "${args[$i]}" = "-e" ]; then
                n="${args[$((i + 1))]}"
                case "$n" in
                    *=*) ;;
                    *) printf '%s=%s\n' "$n" "${!n-}" >> "$FAKE_ENV_FILE" ;;
                esac
            fi
        done
        ;;
esac
exit 0
FAKE
    chmod +x "$TMP/bin/docker"
}

# write_env [extra lines]: the fixture .env. Some lines carry `export`, some do
# not; the PROVIDER/HARNESS lines must be ignored by launch.sh.
write_env() {
    cat > "$TMP/repo/.env" <<ENVEOF
CLAUDE_CODE_OAUTH_TOKEN=fixture-oauth-secret
export OPENROUTER_API_KEY=fixture-openrouter-secret
GATEWAY_API_KEY=fixture-gateway-secret
export GATEWAY_BASE_URL=https://gateway.invalid
PROVIDER=openrouter
PROVIDER_ARG=openrouter
HARNESS=pi
${1:-}
ENVEOF
}

# Conflicting values exported in the shell: they must win over .env for the
# selected provider's names and must not be forwarded for any other provider.
export CLAUDE_CODE_OAUTH_TOKEN=shell-oauth-secret
export OPENROUTER_API_KEY=shell-openrouter-secret
export GATEWAY_API_KEY=shell-gateway-secret
export ANTHROPIC_DEFAULT_OPUS_MODEL=shell-derived-model

new_project() {
    NPROJ=$((NPROJ + 1))
    P="$TMP/proj$NPROJ"
    mkdir -p "$P"
}

# launch <args...>: runs the copied launch.sh; sets RC, stdout in $TMP/out,
# stderr in $TMP/err, the run vector in RUN_FILE and -e values in ENV_FILE.
launch() {
    rm -f "$RUN_FILE" "$ENV_FILE"
    (cd "$TMP/repo" && env "${LAUNCH_ENV[@]}" PATH="$TMP/bin:$PATH" \
        FAKE_RUN_FILE="$RUN_FILE" FAKE_ENV_FILE="$ENV_FILE" bash ./launch.sh "$@") \
        > "$TMP/out" 2> "$TMP/err"
    RC=$?
}

vec_tokens() { tr '\0' '\n' < "$RUN_FILE"; }
# e_names: every token after -e, as NAME or NAME=VALUE.
vec_has() { vec_tokens | grep -qxF -- "$1"; }
e_names() { vec_tokens | awk 'prev == "-e" { print } { prev = $0 }'; }
e_has() { e_names | grep -qxF -- "$1"; }
e_has_name() { e_names | grep -q -- "^$1\(=\|$\)"; }
vec_has_secret() {
    local s
    for s in "${SECRETS[@]}"; do
        if vec_tokens | grep -qF -- "$s"; then return 0; fi
    done
    return 1
}
forwarded_value() { grep "^$1=" "$ENV_FILE" | cut -d= -f2-; }
err_has() { grep -qF -- "$1" "$TMP/err"; }
out_has() { grep -qF -- "$1" "$TMP/out"; }
snap() { (cd "$1" && find . | sort && find . -type f -print0 | sort -z | xargs -0 -r sha256sum); }
dir_empty() { [ -z "$(ls -A "$1")" ]; }
image_arg() { vec_tokens | tail -n 1; }

# assert_launched <description>: exit 0, a recorded vector, and no secret value on it.
assert_launched() {
    check "$1: exit 0" test "$RC" -eq 0
    check_not "$1: no secret value on the docker run vector" vec_has_secret
}

# assert_refused <description> <stderr substring>
assert_refused() {
    check "$1: exit 1" test "$RC" -eq 1
    check "$1: message '$2'" err_has "$2"
    check "$1: docker run not reached" test ! -e "$RUN_FILE"
}

cell_claude_anthropic() {
    new_project
    launch c "$P"
    assert_launched "claude/anthropic"
    check "claude/anthropic: token forwarded" e_has_name CLAUDE_CODE_OAUTH_TOKEN
    check "claude/anthropic: shell value wins over .env" test "$(forwarded_value CLAUDE_CODE_OAUTH_TOKEN)" = shell-oauth-secret
    check "claude/anthropic: provider variable" e_has CLAUDE_ENV_PROVIDER=anthropic
    check_not "claude/anthropic: no OpenRouter key" e_has_name OPENROUTER_API_KEY
    check_not "claude/anthropic: no gateway key" e_has_name GATEWAY_API_KEY
    check "claude/anthropic: summary line" out_has "Provider: anthropic"
    check "claude/anthropic: .env HARNESS line ignored" test "$(image_arg)" = claude-env-c:latest
}

cell_pi_openrouter() {
    new_project
    launch --harness pi c "$P"
    assert_launched "pi/openrouter"
    check "pi/openrouter: key forwarded" e_has_name OPENROUTER_API_KEY
    check "pi/openrouter: shell value wins over .env" test "$(forwarded_value OPENROUTER_API_KEY)" = shell-openrouter-secret
    check "pi/openrouter: provider variable" e_has CLAUDE_ENV_PROVIDER=openrouter
    check_not "pi/openrouter: no OAuth token" e_has_name CLAUDE_CODE_OAUTH_TOKEN
    check_not "pi/openrouter: no gateway key" e_has_name GATEWAY_API_KEY
    check "pi/openrouter: image" test "$(image_arg)" = pi-env-c:latest

    write_env
    sed -i '/OPENROUTER_API_KEY/d' "$TMP/repo/.env"
    LAUNCH_ENV=(-u OPENROUTER_API_KEY)
    new_project
    launch --harness pi c "$P"
    LAUNCH_ENV=()
    write_env
    check "pi/openrouter: empty key still launches" test "$RC" -eq 0
    check "pi/openrouter: empty-key warning" err_has "OPENROUTER_API_KEY is empty"
}

cell_option_parsing() {
    new_project
    launch --provider=anthropic c "$P"
    assert_launched "--provider=anthropic"
    new_project
    launch --provider anthropic c "$P"
    assert_launched "--provider anthropic"
    new_project
    launch c "$P" --provider anthropic
    assert_launched "--provider after the positionals"
    new_project
    launch --provider=anthropic --provider anthropic c "$P"
    assert_refused "both forms of --provider" "--provider given more than once"
    new_project
    launch --usb-disk --provider --provider anthropic c "$P"
    check_not "--usb-disk value is not scanned as --provider" err_has "more than once"
    check "--usb-disk value is that option's business" err_has "--usb-disk needs a USB ID"
}

cell_error_exits() {
    local args
    new_project
    launch --provider nope c "$P"
    assert_refused "unknown provider" "unknown provider 'nope' for harness 'claude'"
    check "unknown provider: fresh project untouched" dir_empty "$P"
    new_project
    launch --provider anthropic --provider anthropic c "$P"
    assert_refused "repeated --provider" "--provider given more than once"
    check "repeated --provider: fresh project untouched" dir_empty "$P"
    new_project
    launch c "$P" --provider
    assert_refused "--provider last" "--provider needs a name"
    check "--provider last: fresh project untouched" dir_empty "$P"
    new_project
    launch --provider --harness pi c "$P"
    assert_refused "--provider --harness" "--provider needs a name"
    check "--provider --harness: fresh project untouched" dir_empty "$P"

    write_env 'if then'
    launch -h
    args=$RC
    write_env
    check "-h with a broken .env: exit 1" test "$args" -eq 1
    check "-h with a broken .env: usage text" err_has "Usage:"
    check "-h with a broken .env: claude provider line" err_has "claude: anthropic gateway openrouter (default: anthropic)"
    check "-h with a broken .env: opencode provider line" err_has "opencode: gateway openrouter (default: openrouter)"
}

cell_last_provider_guard() {
    new_project
    mkdir -p "$P/.claudeproject"
    printf 'gateway\n' > "$P/.claudeproject/.claude-env-provider"
    local before after
    before=$(snap "$P")
    launch c "$P"
    after=$(snap "$P")
    assert_refused "guard" "this project last used 'gateway'"
    check "guard: project byte-identical" test "$before" = "$after"
    launch --provider anthropic c "$P"
    assert_launched "guard: explicit provider"
    printf 'Bad Name\n' > "$P/.claudeproject/.claude-env-provider"
    launch c "$P"
    assert_refused "guard with a garbled marker" ".claude-env-provider does not hold a provider name"
    printf 'anthropic\n' > "$P/.claudeproject/.claude-env-provider"
    launch c "$P"
    assert_launched "guard: same provider"
}

cell_image_label() {
    new_project
    FAKE_LABEL=2 launch c "$P"
    assert_refused "label 2" "rebuild with ./build.sh --harness claude latest c"
    FAKE_LABEL=2 launch --harness pi c "$P"
    assert_refused "label 2 on pi" "rebuild with ./build.sh --harness pi latest c"
    FAKE_LABEL="" launch c "$P"
    assert_launched "label missing, default provider"
    FAKE_INSPECT_STATUS=1 launch c "$P"
    assert_launched "failing inspect"
}

# The default provider of each harness equals CLAUDE_ENV_DEFAULT_PROVIDER in its
# Dockerfile, and every Dockerfile's label equals PROVIDER_API in launch.sh.
cell_dockerfile_agreement() {
    local api dir h label want have
    api=$(sed -n 's/^PROVIDER_API=//p' "$REPO/launch.sh")
    for dir in "$REPO"/harness/*/; do
        h=$(basename "$dir")
        if [ ! -f "$dir/Dockerfile" ]; then continue; fi
        label=$(sed -n 's/^LABEL claude-env.provider-api=//p' "$dir/Dockerfile")
        check "$h: Dockerfile label equals PROVIDER_API" test "$label" = "$api"
        # shellcheck source=/dev/null
        want=$( . "$dir/host.sh"; if declare -F harness_host_default_provider > /dev/null; then harness_host_default_provider; fi )
        have=$(grep -o 'CLAUDE_ENV_DEFAULT_PROVIDER=[a-z0-9-]*' "$dir/Dockerfile" | cut -d= -f2)
        check "$h: default provider equals CLAUDE_ENV_DEFAULT_PROVIDER" test "$want" = "$have"
    done
}

cell_claude_gateway() {
    local v before after
    write_env $'GATEWAY_OPUS_MODEL=opus-id[1m]\nGATEWAY_HAIKU_MODEL=haiku-id'
    new_project
    launch --provider gateway c "$P"
    assert_launched "claude/gateway"
    for v in ANTHROPIC_AUTH_TOKEN ANTHROPIC_BASE_URL ANTHROPIC_DEFAULT_OPUS_MODEL ANTHROPIC_DEFAULT_HAIKU_MODEL; do
        check "claude/gateway: $v forwarded" e_has_name "$v"
    done
    for v in ANTHROPIC_DEFAULT_SONNET_MODEL ANTHROPIC_DEFAULT_FABLE_MODEL CLAUDE_CODE_SUBAGENT_MODEL \
        GATEWAY_API_KEY GATEWAY_BASE_URL OPENROUTER_API_KEY CLAUDE_CODE_OAUTH_TOKEN; do
        check_not "claude/gateway: $v not forwarded" e_has_name "$v"
    done
    check "claude/gateway: empty ANTHROPIC_API_KEY pair" e_has ANTHROPIC_API_KEY=
    check "claude/gateway: traffic switch" e_has CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1
    check "claude/gateway: provider variable" e_has CLAUDE_ENV_PROVIDER=gateway
    check "claude/gateway: key from the shell value" test "$(forwarded_value ANTHROPIC_AUTH_TOKEN)" = shell-gateway-secret
    check "claude/gateway: role value passes through unglobbed" test "$(forwarded_value ANTHROPIC_DEFAULT_OPUS_MODEL)" = 'opus-id[1m]'
    check_not "claude/gateway: no warning when the haiku role is set" err_has GATEWAY_HAIKU_MODEL

    write_env
    new_project
    launch --provider gateway c "$P"
    check_not "claude/gateway: host-exported derived name not forwarded" e_has_name ANTHROPIC_DEFAULT_OPUS_MODEL
    check "claude/gateway: warns when the haiku role is unset" err_has GATEWAY_HAIKU_MODEL

    for v in "https://gateway.invalid/" "https://gateway.invalid/v1" "gateway.invalid" ""; do
        write_env "GATEWAY_BASE_URL=$v"
        new_project
        launch --provider gateway c "$P"
        assert_refused "base URL '$v'" "GATEWAY_BASE_URL must be the gateway root URL"
        if [ -n "$v" ]; then
            check_not "base URL '$v': value not echoed" err_has "$v"
        fi
        check "base URL '$v': fresh project untouched" dir_empty "$P"
    done
    write_env 'GATEWAY_API_KEY='
    LAUNCH_ENV=(-u GATEWAY_API_KEY)
    new_project
    launch --provider gateway c "$P"
    LAUNCH_ENV=()
    assert_refused "empty key" "GATEWAY_API_KEY is empty"
    check "empty key: fresh project untouched" dir_empty "$P"
    write_env

    new_project
    mkdir -p "$P/.claudeproject/.claude"
    printf '{"claudeAiOauth": {"accessToken": "fixture"}}\n' > "$P/.claudeproject/.claude/.credentials.json"
    before=$(snap "$P")
    launch --provider gateway c "$P"
    after=$(snap "$P")
    assert_refused "stored login" ".credentials.json holds a stored Claude login"
    check "stored login: project byte-identical" test "$before" = "$after"
    launch --provider anthropic c "$P"
    assert_launched "stored login does not block anthropic"

    new_project
    mkdir -p "$P/.claudeproject/.claude"
    printf '{"env": {"ANTHROPIC_BASE_URL": "x"}}\n' > "$P/.claudeproject/.claude/settings.json"
    before=$(snap "$P")
    launch --provider gateway c "$P"
    after=$(snap "$P")
    assert_refused "stored settings" "settings.json"
    check "stored settings: project byte-identical" test "$before" = "$after"
    launch --provider anthropic c "$P"
    assert_launched "stored settings only warn under anthropic"
    check "stored settings: anthropic warning" err_has "sets ANTHROPIC_* or apiKeyHelper"

    new_project
    mkdir -p "$P/.claude"
    printf '{"apiKeyHelper": "x"}\n' > "$P/.claude/settings.local.json"
    launch --provider gateway c "$P"
    assert_launched "project settings"
    check "project settings: warning" err_has "sets ANTHROPIC_* or apiKeyHelper"

    new_project
    FAKE_LABEL="" launch --provider gateway c "$P"
    assert_refused "missing label, non-default provider" "rebuild with ./build.sh --harness claude latest c"
    check "missing label: fresh project untouched" dir_empty "$P"
}

cell_claude_openrouter() {
    local v
    write_env
    new_project
    launch --provider openrouter c "$P"
    assert_launched "claude/openrouter"
    check "claude/openrouter: token from the shell value" test "$(forwarded_value ANTHROPIC_AUTH_TOKEN)" = shell-openrouter-secret
    check "claude/openrouter: base URL" test "$(forwarded_value ANTHROPIC_BASE_URL)" = https://openrouter.ai/api
    check "claude/openrouter: alias default" test "$(forwarded_value ANTHROPIC_DEFAULT_OPUS_MODEL)" = '~anthropic/claude-opus-latest[1m]'
    check "claude/openrouter: discovery pair" e_has CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY=1
    check "claude/openrouter: fast-mode pair" e_has CLAUDE_CODE_SKIP_FAST_MODE_ORG_CHECK=1
    for v in GATEWAY_API_KEY GATEWAY_BASE_URL CLAUDE_CODE_OAUTH_TOKEN OPENROUTER_API_KEY; do
        check_not "claude/openrouter: $v not forwarded" e_has_name "$v"
    done
}

cell_pi_gateway() {
    local v
    write_env $'GATEWAY_MODELS=chat-a,chat-b\nGATEWAY_MESSAGES_MODELS=msg-a'
    new_project
    launch --harness pi --provider gateway c "$P"
    assert_launched "pi/gateway"
    for v in GATEWAY_API_KEY GATEWAY_BASE_URL GATEWAY_MODELS GATEWAY_MESSAGES_MODELS; do
        check "pi/gateway: $v forwarded" e_has_name "$v"
    done
    check_not "pi/gateway: no OpenRouter key" e_has_name OPENROUTER_API_KEY
    check_not "pi/gateway: no OAuth token" e_has_name CLAUDE_CODE_OAUTH_TOKEN
    check "pi/gateway: PI_OFFLINE pair" e_has PI_OFFLINE=1
    check "pi/gateway: provider variable" e_has CLAUDE_ENV_PROVIDER=gateway
    check "pi/gateway: key from the shell value" test "$(forwarded_value GATEWAY_API_KEY)" = shell-gateway-secret

    write_env
    new_project
    launch --harness pi --provider gateway c "$P"
    assert_refused "pi/gateway both lists empty" "GATEWAY_MODELS and GATEWAY_MESSAGES_MODELS are both empty"
    check "pi/gateway both lists empty: fresh project untouched" dir_empty "$P"

    write_env $'GATEWAY_MODELS=chat-a\nGATEWAY_BASE_URL=https://gateway.invalid/v1'
    new_project
    launch --harness pi --provider gateway c "$P"
    assert_refused "pi/gateway base URL" "GATEWAY_BASE_URL must be the gateway root URL"

    write_env $'GATEWAY_API_KEY=\nGATEWAY_MODELS=chat-a'
    LAUNCH_ENV=(-u GATEWAY_API_KEY)
    new_project
    launch --harness pi --provider gateway c "$P"
    LAUNCH_ENV=()
    assert_refused "pi/gateway empty key" "GATEWAY_API_KEY is empty"
    write_env
}

cell_codex_gateway() {
    local v
    write_env 'GATEWAY_CODEX_MODEL=codex-model'
    new_project
    launch --harness codex c "$P"
    assert_refused "codex without --provider" "--provider is required for harness 'codex'"
    check "codex without --provider: fresh project untouched" dir_empty "$P"

    launch --harness codex --provider gateway c "$P"
    assert_launched "codex/gateway"
    for v in GATEWAY_API_KEY GATEWAY_BASE_URL GATEWAY_CODEX_MODEL; do
        check "codex/gateway: $v forwarded" e_has_name "$v"
    done
    check_not "codex/gateway: no OpenRouter key" e_has_name OPENROUTER_API_KEY
    check_not "codex/gateway: no OAuth token" e_has_name CLAUDE_CODE_OAUTH_TOKEN
    check "codex/gateway: provider variable" e_has CLAUDE_ENV_PROVIDER=gateway
    check "codex/gateway: image" test "$(image_arg)" = codex-env-c:latest

    write_env
    new_project
    launch --harness codex --provider gateway c "$P"
    assert_refused "codex/gateway empty model" "GATEWAY_CODEX_MODEL is empty"
    check "codex/gateway empty model: fresh project untouched" dir_empty "$P"

    write_env 'GATEWAY_CODEX_MODEL=codex-model'
    new_project
    FAKE_LABEL="" launch --harness codex --provider gateway c "$P"
    assert_refused "codex/gateway missing label" "rebuild with ./build.sh --harness codex latest c"
    write_env
}

cell_codex_openrouter() {
    write_env
    new_project
    launch --harness codex --provider openrouter c "$P"
    assert_launched "codex/openrouter"
    check "codex/openrouter: key forwarded" e_has_name OPENROUTER_API_KEY
    check "codex/openrouter: model forwarded" e_has_name OPENROUTER_CODEX_MODEL
    check "codex/openrouter: alias default" test "$(forwarded_value OPENROUTER_CODEX_MODEL)" = '~openai/gpt-sol-latest'
    check_not "codex/openrouter: no gateway key" e_has_name GATEWAY_API_KEY
    check_not "codex/openrouter: no gateway URL" e_has_name GATEWAY_BASE_URL
    check_not "codex/openrouter: no gateway model" e_has_name GATEWAY_CODEX_MODEL
    check_not "codex/openrouter: no OAuth token" e_has_name CLAUDE_CODE_OAUTH_TOKEN
    check "codex/openrouter: provider variable" e_has CLAUDE_ENV_PROVIDER=openrouter

    write_env 'OPENROUTER_CODEX_MODEL=vendor/pinned-model'
    new_project
    launch --harness codex --provider openrouter c "$P"
    assert_launched "codex/openrouter pinned model"
    check "codex/openrouter: .env model wins over the default" test "$(forwarded_value OPENROUTER_CODEX_MODEL)" = vendor/pinned-model

    write_env
    new_project
    sed -i '/OPENROUTER_API_KEY/d' "$TMP/repo/.env"
    LAUNCH_ENV=(-u OPENROUTER_API_KEY)
    launch --harness codex --provider openrouter c "$P"
    LAUNCH_ENV=()
    assert_refused "codex/openrouter empty key" "OPENROUTER_API_KEY is empty"
    check "codex/openrouter empty key: fresh project untouched" dir_empty "$P"
    write_env
}

cell_opencode_openrouter() {
    local suffix
    write_env
    new_project
    launch --harness opencode c "$P"
    assert_launched "opencode/openrouter"
    check "opencode/openrouter: key forwarded" e_has_name OPENROUTER_API_KEY
    check "opencode/openrouter: shell value wins over .env" test "$(forwarded_value OPENROUTER_API_KEY)" = shell-openrouter-secret
    check "opencode/openrouter: model forwarded" e_has_name OPENROUTER_OPENCODE_MODEL
    check "opencode/openrouter: alias default" test "$(forwarded_value OPENROUTER_OPENCODE_MODEL)" = 'openrouter/~anthropic/claude-sonnet-latest'
    check_not "opencode/openrouter: no gateway key" e_has_name GATEWAY_API_KEY
    check_not "opencode/openrouter: no gateway URL" e_has_name GATEWAY_BASE_URL
    check_not "opencode/openrouter: no OAuth token" e_has_name CLAUDE_CODE_OAUTH_TOKEN
    check_not "opencode/openrouter: no catalogue-fetch pair" e_has_name OPENCODE_DISABLE_MODELS_FETCH
    check "opencode/openrouter: provider variable" e_has CLAUDE_ENV_PROVIDER=openrouter
    check "opencode/openrouter: image" test "$(image_arg)" = opencode-env-c:latest
    for suffix in config:/home/codeuser/.config/opencode data:/home/codeuser/.local/share/opencode state:/home/codeuser/.local/state/opencode; do
        check "opencode/openrouter: mount ${suffix%%:*}" vec_has "$P/.opencodeproject/.opencode/$suffix"
    done

    write_env 'OPENROUTER_OPENCODE_MODEL=vendor/pinned'
    new_project
    launch --harness opencode c "$P"
    assert_launched "opencode/openrouter pinned model"
    check "opencode/openrouter: .env model wins over the default" test "$(forwarded_value OPENROUTER_OPENCODE_MODEL)" = vendor/pinned

    write_env
    new_project
    sed -i '/OPENROUTER_API_KEY/d' "$TMP/repo/.env"
    LAUNCH_ENV=(-u OPENROUTER_API_KEY)
    launch --harness opencode c "$P"
    LAUNCH_ENV=()
    assert_refused "opencode/openrouter empty key" "OPENROUTER_API_KEY is empty"
    check "opencode/openrouter empty key: fresh project untouched" dir_empty "$P"
    write_env

    new_project
    FAKE_LABEL="" launch --harness opencode c "$P"
    assert_launched "opencode/openrouter missing label, default provider"
}

cell_opencode_gateway() {
    local v before after
    write_env $'GATEWAY_MODELS=chat-a,chat-b[1m]\nGATEWAY_MESSAGES_MODELS=msg-a\nGATEWAY_OPENCODE_MODEL=gateway/chat-a'
    new_project
    launch --harness opencode --provider gateway c "$P"
    assert_launched "opencode/gateway"
    for v in GATEWAY_API_KEY GATEWAY_BASE_URL GATEWAY_MODELS GATEWAY_MESSAGES_MODELS GATEWAY_OPENCODE_MODEL; do
        check "opencode/gateway: $v forwarded" e_has_name "$v"
    done
    check_not "opencode/gateway: no OpenRouter key" e_has_name OPENROUTER_API_KEY
    check_not "opencode/gateway: no OAuth token" e_has_name CLAUDE_CODE_OAUTH_TOKEN
    check "opencode/gateway: catalogue-fetch pair" e_has OPENCODE_DISABLE_MODELS_FETCH=1
    check "opencode/gateway: provider variable" e_has CLAUDE_ENV_PROVIDER=gateway
    check "opencode/gateway: key from the shell value" test "$(forwarded_value GATEWAY_API_KEY)" = shell-gateway-secret
    check "opencode/gateway: list value passes through unglobbed" test "$(forwarded_value GATEWAY_MODELS)" = 'chat-a,chat-b[1m]'

    write_env $'GATEWAY_MODELS=chat-a'
    new_project
    launch --harness opencode --provider gateway c "$P"
    assert_launched "opencode/gateway without a model name"
    check_not "opencode/gateway: unset GATEWAY_OPENCODE_MODEL not forwarded" e_has_name GATEWAY_OPENCODE_MODEL

    write_env
    new_project
    launch --harness opencode --provider gateway c "$P"
    assert_refused "opencode/gateway both lists empty" "GATEWAY_MODELS and GATEWAY_MESSAGES_MODELS are both empty"
    check "opencode/gateway both lists empty: fresh project untouched" dir_empty "$P"

    write_env $'GATEWAY_MODELS=chat-a\nGATEWAY_BASE_URL=https://gateway.invalid/v1'
    new_project
    launch --harness opencode --provider gateway c "$P"
    assert_refused "opencode/gateway base URL" "GATEWAY_BASE_URL must be the gateway root URL"

    write_env $'GATEWAY_API_KEY=\nGATEWAY_MODELS=chat-a'
    LAUNCH_ENV=(-u GATEWAY_API_KEY)
    new_project
    launch --harness opencode --provider gateway c "$P"
    LAUNCH_ENV=()
    assert_refused "opencode/gateway empty key" "GATEWAY_API_KEY is empty"
    write_env

    new_project
    mkdir -p "$P/.opencodeproject"
    printf 'gateway\n' > "$P/.opencodeproject/.claude-env-provider"
    before=$(snap "$P")
    launch --harness opencode c "$P"
    after=$(snap "$P")
    assert_refused "opencode last-provider guard" "this project last used 'gateway'"
    check "opencode last-provider guard: project byte-identical" test "$before" = "$after"

    write_env 'GATEWAY_MODELS=chat-a'
    new_project
    FAKE_LABEL="" launch --harness opencode --provider gateway c "$P"
    assert_refused "opencode/gateway missing label" "rebuild with ./build.sh --harness opencode latest c"
    write_env
}

finish() {
    echo "$PASS passed, $FAIL failed"
    [ "$FAIL" -eq 0 ]
}

setup_repo
write_env

cell_claude_anthropic
cell_pi_openrouter
cell_claude_gateway
cell_claude_openrouter
cell_pi_gateway
cell_codex_gateway
cell_codex_openrouter
cell_opencode_openrouter
cell_opencode_gateway
cell_option_parsing
cell_error_exits
cell_last_provider_guard
cell_image_label
cell_dockerfile_agreement
finish
