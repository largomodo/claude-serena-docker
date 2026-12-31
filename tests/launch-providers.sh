#!/usr/bin/env bash
# Host-side test for the provider plumbing in launch.sh and the harness provider
# files, and for build.sh (step order, image names, variant list, refresh
# switches). Needs no Docker daemon: a fake `docker` first on PATH answers
# `image inspect`, `info`, `compose version`, `compose config --services` and
# `buildx version`, and records the
# `docker run`, `docker build` and `docker compose build` argument vectors. Runs a
# temp copy of launch.sh, build.sh, darwin-variants.sh and harness/ with a fixture
# .env of fake values and never reads the repository's .env. Launches use variant
# c unless a cell needs another; every launch pins CLAUDE_ENV_PORT_24282 so no
# check depends on the host's free ports. The suite also runs under bash 3.2
# (docker run --rm -v "$PWD":/repo:ro bash:3.2 bash /repo/tests/launch-providers.sh);
# the guard BUSYBOX skips what fails there because of busybox, not bash.
# Usage: tests/launch-providers.sh

set -u

HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(dirname "$HERE")
TMP=$(mktemp -d)
trap 'release_port; rm -rf "$TMP"' EXIT

PASS=0
FAIL=0
SKIP=0
NPROJ=0
RC=0
P=""
RUN_FILE="$TMP/run.vec"
ENV_FILE="$TMP/run.env"
BUILD_FILE="$TMP/build.vec"
LAUNCH_ENV=()
HOLD_PID=""

# BUSYBOX is true when the userland is busybox (the bash:3.2 image is Alpine).
BUSYBOX=false
LS_HELP=$(ls --help 2>&1 || true)
case "$LS_HELP" in
    *[Bb]usy[Bb]ox*) BUSYBOX=true ;;
esac

# Fake values; none may ever appear in the recorded docker run vector (no secret value on the docker run argument list).
SECRETS=(fixture-oauth-secret fixture-openrouter-secret fixture-gateway-secret
    shell-oauth-secret shell-openrouter-secret shell-gateway-secret)

ok() { PASS=$((PASS + 1)); }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1" >&2; }
# skip <description> <reason>: a check that cannot run here; the reason is printed.
skip() { SKIP=$((SKIP + 1)); echo "SKIP: $1: $2" >&2; }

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
    cp "$REPO/build.sh" "$TMP/repo/build.sh"
    cp "$REPO/darwin-variants.sh" "$TMP/repo/darwin-variants.sh"
    cp -r "$REPO/harness" "$TMP/repo/harness"
    : > "$TMP/repo/docker-compose.yml"
    cat > "$TMP/bin/docker" <<'FAKE'
#!/usr/bin/env bash
# Fake docker for tests/launch-providers.sh.
case "$1" in
    image)
        # Two labels are read: claude-env.provider-api (FAKE_LABEL) and
        # claude-env.entrypoint (FAKE_EP_LABEL), told apart by the format.
        case "$*" in
            *claude-env.entrypoint*) printf '%s\n' "${FAKE_EP_LABEL-1}" ;;
            *) printf '%s\n' "${FAKE_LABEL-1}" ;;
        esac
        exit "${FAKE_INSPECT_STATUS:-0}"
        ;;
    info)
        printf '%s\t%s\t%s\t%s\n' "${FAKE_OS-Ubuntu}" "${FAKE_DAEMON_NAME-host}" \
            "${FAKE_MEMTOTAL-16000000000}" "${FAKE_SECOPTS-[name=seccomp,profile=default]}"
        exit "${FAKE_INFO_STATUS:-0}"
        ;;
    compose)
        case "$2" in
            version) exit "${FAKE_COMPOSE_STATUS:-0}" ;;
            # `compose config --services`: the variant list build.sh reads,
            # deliberately unsorted. FAKE_SERVICES replaces it (also with the
            # empty string); FAKE_CONFIG_STATUS is the exit status.
            config)
                printf '%s' "${FAKE_SERVICES-x86
c
java
}"
                exit "${FAKE_CONFIG_STATUS:-0}"
                ;;
            build) printf '%s\0' "compose" "$@" "--END--" >> "$FAKE_BUILD_FILE" ;;
        esac
        exit 0
        ;;
    buildx)
        exit "${FAKE_BUILDX_STATUS:-0}"
        ;;
    build)
        printf '%s\0' "$@" "--END--" >> "$FAKE_BUILD_FILE"
        exit 0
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
        exit "${FAKE_RUN_STATUS:-0}"
        ;;
esac
exit 0
FAKE
    # uname and id shims: FAKE_UNAME makes the launcher see macOS, FAKE_ID_U and
    # FAKE_ID_G let the build tests use macOS IDs. Without the variables each
    # shim runs the real tool found on the PATH after this directory.
    cat > "$TMP/bin/uname" <<'FAKE'
#!/usr/bin/env bash
if [ "${1-}" = -s ] && [ -n "${FAKE_UNAME-}" ]; then
    echo "$FAKE_UNAME"
    exit 0
fi
here=$(cd "$(dirname "$0")" && pwd)
IFS=:
for p in $PATH; do
    if [ "$p" != "$here" ] && [ -x "$p/uname" ]; then exec "$p/uname" "$@"; fi
done
exit 127
FAKE
    cat > "$TMP/bin/id" <<'FAKE'
#!/usr/bin/env bash
if [ "${1-}" = -u ] && [ -n "${FAKE_ID_U-}" ]; then echo "$FAKE_ID_U"; exit 0; fi
if [ "${1-}" = -g ] && [ -n "${FAKE_ID_G-}" ]; then echo "$FAKE_ID_G"; exit 0; fi
here=$(cd "$(dirname "$0")" && pwd)
IFS=:
for p in $PATH; do
    if [ "$p" != "$here" ] && [ -x "$p/id" ]; then exec "$p/id" "$@"; fi
done
exit 127
FAKE
    chmod +x "$TMP/bin/docker" "$TMP/bin/uname" "$TMP/bin/id"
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

# The launcher and build.sh see Linux unless a cell sets FAKE_UNAME, so the
# suite gives the same result on a macOS host (where the real uname would make
# launch.sh refuse variant c).
# drop_env_line <name>: removes the fixture .env lines naming <name> (grep and
# mv: sed's in-place flag differs between GNU and BSD).
drop_env_line() {
    grep -v -- "$1" "$TMP/repo/.env" > "$TMP/repo/.env.new" || true
    mv "$TMP/repo/.env.new" "$TMP/repo/.env"
}

# launch <args...>: runs the copied launch.sh; sets RC, stdout in $TMP/out,
# stderr in $TMP/err, the run vector in RUN_FILE and -e values in ENV_FILE.
# CLAUDE_ENV_PORT_24282 is pinned for every launch; a cell that needs the probe
# puts -u CLAUDE_ENV_PORT_24282 into LAUNCH_ENV (env needs its options before any
# assignment, hence the pin comes after LAUNCH_ENV and is dropped when LAUNCH_ENV
# names the variable). ${a[@]+"${a[@]}"} is the form
# that expands a possibly empty array under set -u in bash 3.2.
launch() {
    local pin=(CLAUDE_ENV_PORT_24282=24282) joined=" " item
    for item in ${LAUNCH_ENV[@]+"${LAUNCH_ENV[@]}"}; do
        joined="$joined$item "
    done
    case "$joined" in
        *" CLAUDE_ENV_PORT_24282"*) pin=() ;;
    esac
    rm -f "$RUN_FILE" "$ENV_FILE"
    (cd "$TMP/repo" && env ${LAUNCH_ENV[@]+"${LAUNCH_ENV[@]}"} ${pin[@]+"${pin[@]}"} PATH="$TMP/bin:$PATH" \
        FAKE_UNAME="${FAKE_UNAME:-Linux}" FAKE_RUN_FILE="$RUN_FILE" FAKE_ENV_FILE="$ENV_FILE" bash ./launch.sh "$@") \
        > "$TMP/out" 2> "$TMP/err"
    RC=$?
}

# build <args...>: runs the copied build.sh with the fake docker; sets RC and
# leaves the docker build and docker compose build vectors in BUILD_FILE.
build() {
    rm -f "$BUILD_FILE"
    (cd "$TMP/repo" && env PATH="$TMP/bin:$PATH" FAKE_UNAME="${FAKE_UNAME:-Linux}" FAKE_BUILD_FILE="$BUILD_FILE" bash ./build.sh "$@") \
        > "$TMP/out" 2> "$TMP/err"
    RC=$?
}

vec_tokens() { tr '\0' '\n' < "$RUN_FILE"; }
# e_names: every token after -e, as NAME or NAME=VALUE.
vec_has() { vec_tokens | grep -qxF -- "$1"; }
e_names() { vec_tokens | awk 'prev == "-e" { print } { prev = $0 }'; }
e_has() { e_names | grep -qxF -- "$1"; }
e_has_name() { e_names | grep -Eq -- "^$1(=|$)"; }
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
# snap <dir>: the file list plus a checksum of every file; equal output before
# and after a refused launch shows the project directory is byte-identical.
# cksum is in POSIX, busybox and macOS alike, unlike sha256sum.
snap() { (cd "$1" && find . | sort && find . -type f | sort | while IFS= read -r f; do cksum "$f"; done); }
dir_empty() { [ -z "$(ls -A "$1")" ]; }
image_arg() { vec_tokens | tail -n 1; }
build_tokens() { tr '\0' '\n' < "$BUILD_FILE"; }
build_has() { build_tokens | grep -qxF -- "$1"; }
# One line per recorded build vector, tokens joined and wrapped by single
# spaces (no token holds one), so " <token> " matches a whole token.
build_vectors() {
    build_tokens | awk '$0 == "--END--" { print line " "; line = ""; next } { line = line " " $0 }'
}
# build_vec_count <selector>: the number of vectors holding the selector token.
build_vec_count() { build_vectors | grep -cF -- " $1 "; }
# build_vec_has <selector> <token>: some vector holding the selector token also
# holds the token. Selectors: Dockerfile.base (common image), compose (variant
# build), install (harness install stage), VARIANT_IMAGE=agent-env-<variant>
# (harness image of one variant).
build_vec_has() { build_vectors | grep -F -- " $1 " | grep -qF -- " $2 "; }
# build_vec_line <selector>: the position of the first vector holding it.
build_vec_line() { build_vectors | grep -nF -- " $1 " | head -n 1 | cut -d: -f1; }

# probe_busy <port>: true when a connect on the IPv4 or IPv6 loopback succeeds,
# the same test launch.sh applies.
probe_busy() {
    (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null || (exec 3<>"/dev/tcp/::1/$1") 2>/dev/null
}
# first_free <port>: the first port from <port> upward that probe_busy calls free.
first_free() {
    local p="$1"
    while probe_busy "$p"; do p=$((p + 1)); done
    echo "$p"
}
# hold_port <port>: best-effort listener on 127.0.0.1 (needs python3); true when
# the port answers afterwards, whoever holds it.
hold_port() {
    command -v python3 >/dev/null 2>&1 || return 1
    python3 -c 'import socket, sys, time
s = socket.socket()
s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("127.0.0.1", int(sys.argv[1])))
s.listen(5)
time.sleep(120)' "$1" 2>/dev/null &
    HOLD_PID=$!
    sleep 1
    probe_busy "$1"
}
release_port() {
    if [ -n "$HOLD_PID" ]; then
        kill "$HOLD_PID" 2>/dev/null
        wait "$HOLD_PID" 2>/dev/null
        HOLD_PID=""
    fi
}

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
    check_not "pi/openrouter: unset OPENROUTER_PI_MODEL not forwarded" e_has_name OPENROUTER_PI_MODEL

    write_env 'OPENROUTER_PI_MODEL=vendor/pinned'
    new_project
    launch --harness pi c "$P"
    assert_launched "pi/openrouter with a model"
    check "pi/openrouter: .env model forwarded" test "$(forwarded_value OPENROUTER_PI_MODEL)" = vendor/pinned

    write_env
    drop_env_line OPENROUTER_API_KEY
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
    check_not "pi/gateway: unset GATEWAY_PI_MODEL not forwarded" e_has_name GATEWAY_PI_MODEL

    write_env $'GATEWAY_MODELS=chat-a,chat-b\nGATEWAY_MESSAGES_MODELS=msg-a\nGATEWAY_PI_MODEL=msg-a'
    new_project
    launch --harness pi --provider gateway c "$P"
    assert_launched "pi/gateway with a model"
    check "pi/gateway: .env model forwarded" test "$(forwarded_value GATEWAY_PI_MODEL)" = msg-a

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
    drop_env_line OPENROUTER_API_KEY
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
    drop_env_line OPENROUTER_API_KEY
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

# The four variables the entrypoint decides the remap by are assigned by the
# launcher after .env, so .env cannot claim another identity.
cell_host_identity() {
    local before after
    write_env 'CLAUDE_ENV_HOST_UID=0'
    new_project
    launch c "$P"
    assert_launched "host identity"
    check "host identity: UID" e_has "CLAUDE_ENV_HOST_UID=$(id -u)"
    check "host identity: GID" e_has "CLAUDE_ENV_HOST_GID=$(id -g)"
    check "host identity: OS" e_has CLAUDE_ENV_HOST_OS=Linux
    check "host identity: rootful daemon" e_has CLAUDE_ENV_DAEMON_ROOTLESS=false
    write_env

    new_project
    FAKE_SECOPTS='[name=seccomp,profile=default name=rootless]' launch c "$P"
    assert_launched "rootless daemon"
    check "rootless daemon: flag" e_has CLAUDE_ENV_DAEMON_ROOTLESS=true

    new_project
    before=$(snap "$P")
    FAKE_SECOPTS='[name=seccomp,profile=default name=userns]' launch c "$P"
    after=$(snap "$P")
    assert_refused "userns-remapped daemon" "remaps user namespaces"
    check "userns-remapped daemon: project byte-identical" test "$before" = "$after"

    new_project
    LAUNCH_ENV=(DOCKER_HOST=tcp://remote.invalid:2375)
    launch c "$P"
    LAUNCH_ENV=()
    assert_launched "remote DOCKER_HOST"
    check "remote DOCKER_HOST: warning" err_has "DOCKER_HOST is a remote daemon"
}

cell_rootless() {
    local v before after
    new_project
    before=$(snap "$P")
    FAKE_SECOPTS='[name=seccomp,profile=default name=rootless]' FAKE_EP_LABEL="" launch c "$P"
    after=$(snap "$P")
    assert_refused "rootless, image without entrypoint label" "predates the runtime user remap"
    check "rootless, old image: message names the rebuild" err_has "rebuild with ./build.sh --harness claude latest c"
    check "rootless, old image: project byte-identical" test "$before" = "$after"

    new_project
    FAKE_EP_LABEL="" launch c "$P"
    assert_launched "rootful, image without entrypoint label"

    for v in image-dev java-docker; do
        new_project
        before=$(snap "$P")
        FAKE_SECOPTS='[name=seccomp,profile=default name=rootless]' launch "$v" "$P"
        after=$(snap "$P")
        assert_refused "$v on a rootless daemon" "needs a rootful Docker daemon"
        check "$v on a rootless daemon: project byte-identical" test "$before" = "$after"
    done
    new_project
    launch image-dev "$P"
    assert_launched "image-dev on a rootful daemon"
}

# Pins keep every assertion independent of the host's free ports; the one probe
# check computes its expectation with the same /dev/tcp test.
cell_ports() {
    local before after v exp pins
    pins=(CLAUDE_ENV_PORT_24282=24283 CLAUDE_ENV_PORT_5005=15005 CLAUDE_ENV_PORT_4200=14200 CLAUDE_ENV_PORT_8080=18080)
    new_project
    LAUNCH_ENV=("${pins[@]}")
    launch java-angular "$P"
    LAUNCH_ENV=()
    assert_launched "ports: java-angular pinned"
    check "ports: dashboard pin" vec_has 127.0.0.1:24283:24282
    check "ports: 4200 pin" vec_has 127.0.0.1:14200:4200
    check "ports: 8080 pin" vec_has 127.0.0.1:18080:8080
    check "ports: 5005 pin" vec_has 127.0.0.1:15005:5005
    check "ports: no literal dashboard publish" test "$(vec_tokens | grep -cxF 24282:24282)" -eq 0
    check "ports: HOST_PORTS equals the summary" e_has "CLAUDE_ENV_HOST_PORTS=24282=24283 5005=15005 4200=14200 8080=18080"
    check "ports: summary dashboard line" out_has "Port: 24282 -> 127.0.0.1:24283"
    check "ports: summary app line" out_has "Port: 4200 -> 127.0.0.1:14200"
    check "ports: dashboard URL" out_has "Serena dashboard: http://localhost:24283/dashboard/"

    new_project
    LAUNCH_ENV=("${pins[@]}" CLAUDE_ENV_PUBLISH_ADDRESS=0.0.0.0)
    launch java-angular "$P"
    LAUNCH_ENV=()
    assert_launched "ports: publish address 0.0.0.0"
    check "ports: app ports follow the address" vec_has 0.0.0.0:14200:4200
    check "ports: 8080 follows the address" vec_has 0.0.0.0:18080:8080
    check "ports: JDWP stays on loopback" vec_has 127.0.0.1:15005:5005
    check "ports: dashboard stays on loopback" vec_has 127.0.0.1:24283:24282
    check "ports: non-loopback warning" err_has "CLAUDE_ENV_PUBLISH_ADDRESS=0.0.0.0"

    new_project
    LAUNCH_ENV=("${pins[@]}" CLAUDE_ENV_PUBLISH_ADDRESS=::1)
    launch java-angular "$P"
    LAUNCH_ENV=()
    assert_launched "ports: IPv6 loopback address"
    check "ports: IPv6 address is bracketed" vec_has "[::1]:14200:4200"
    check_not "ports: IPv6 loopback draws no warning" err_has "Warning: CLAUDE_ENV_PUBLISH_ADDRESS"

    write_env 'CLAUDE_ENV_PUBLISH_ADDRESS=0.0.0.0'
    new_project
    LAUNCH_ENV=("${pins[@]}")
    launch java-angular "$P"
    check "ports: address from .env" vec_has 0.0.0.0:14200:4200
    LAUNCH_ENV=("${pins[@]}" CLAUDE_ENV_PUBLISH_ADDRESS=127.0.0.1)
    launch java-angular "$P"
    LAUNCH_ENV=()
    check "ports: shell address wins over .env" vec_has 127.0.0.1:14200:4200
    write_env

    for v in localhost 999.1.1.1 1.2.3 ::: 1:2:3:4:5:6:7:8:9 12345::1::2; do
        new_project
        before=$(snap "$P")
        LAUNCH_ENV=("${pins[@]}" "CLAUDE_ENV_PUBLISH_ADDRESS=$v")
        launch java-angular "$P"
        LAUNCH_ENV=()
        after=$(snap "$P")
        assert_refused "ports: publish address '$v'" "CLAUDE_ENV_PUBLISH_ADDRESS must be an IPv4 or IPv6 address literal"
        check "ports: publish address '$v': project byte-identical" test "$before" = "$after"
    done
    for v in abc 0 65536 -1; do
        new_project
        before=$(snap "$P")
        LAUNCH_ENV=("CLAUDE_ENV_PORT_4200=$v")
        launch java-angular "$P"
        LAUNCH_ENV=()
        after=$(snap "$P")
        assert_refused "ports: pin '$v'" "CLAUDE_ENV_PORT_4200 must be a port number from 1 to 65535"
        check "ports: pin '$v': project byte-identical" test "$before" = "$after"
    done

    exp=$(first_free 24282)
    new_project
    LAUNCH_ENV=(-u CLAUDE_ENV_PORT_24282)
    launch c "$P"
    LAUNCH_ENV=()
    assert_launched "ports: dashboard probe"
    check "ports: dashboard takes the first free port" out_has "Port: 24282 -> 127.0.0.1:$exp"

    new_project
    FAKE_RUN_STATUS=125 launch c "$P"
    check "ports: docker run status 125 is returned" test "$RC" -eq 125
    check "ports: status 125 prints the relaunch hint" err_has "another launch took a probed port"
    FAKE_RUN_STATUS=3 launch c "$P"
    check "ports: other docker run status is returned unchanged" test "$RC" -eq 3
    check_not "ports: other status prints no hint" err_has "another launch took a probed port"

    cell_ports_android
}

# android's 8080 pairs with adb reverse and cannot move: loopback only, never
# shifted, a busy port is an error.
cell_ports_android() {
    local before after
    if probe_busy 8080; then
        skip "ports: android 8080 checks" "host port 8080 is already in use"
        return 0
    fi
    new_project
    LAUNCH_ENV=(CLAUDE_ENV_PORT_8080=9999 CLAUDE_ENV_PUBLISH_ADDRESS=0.0.0.0)
    launch android "$P"
    LAUNCH_ENV=()
    assert_launched "ports: android"
    check "ports: android 8080 on loopback, not shifted" vec_has 127.0.0.1:8080:8080
    check_not "ports: android 8080 ignores the publish address" vec_has 0.0.0.0:8080:8080
    check "ports: android pin warning" err_has "CLAUDE_ENV_PORT_8080 is ignored"

    if hold_port 8080; then
        new_project
        before=$(snap "$P")
        launch android "$P"
        after=$(snap "$P")
        assert_refused "ports: android with 8080 busy" "host port 8080 is in use"
        check "ports: android 8080 busy: project byte-identical" test "$before" = "$after"
    else
        skip "ports: android 8080 busy refusal" "no listener could be started (python3 missing?)"
    fi
    release_port
}

# FAKE_UNAME=Darwin makes the launcher see macOS. Every refusal leaves the
# project byte-identical; the nonce exists only after the last refusal.
cell_darwin() {
    local v before after
    new_project
    before=$(snap "$P")
    FAKE_UNAME=Darwin launch c "$P"
    after=$(snap "$P")
    assert_refused "darwin variant off the allowlist" "variant 'c' is not supported on macOS"
    check "darwin variant refusal lists the allowlist" err_has "supported: java java-angular"
    check "darwin variant refusal: project byte-identical" test "$before" = "$after"

    for v in --raw-io --kmod "--usb-disk 0483:5720"; do
        new_project
        before=$(snap "$P")
        # shellcheck disable=SC2086 # $v is one switch or a switch and its value
        FAKE_UNAME=Darwin launch $v java "$P"
        after=$(snap "$P")
        assert_refused "darwin $v" "is not available on macOS"
        check "darwin $v: project byte-identical" test "$before" = "$after"
    done
    new_project
    before=$(snap "$P")
    FAKE_UNAME=Darwin launch --pci-device 0000:00:00.0 java "$P"
    after=$(snap "$P")
    check "darwin --pci-device: refused" test "$RC" -eq 1
    check "darwin --pci-device: docker run not reached" test ! -e "$RUN_FILE"
    check "darwin --pci-device: project byte-identical" test "$before" = "$after"

    new_project
    before=$(snap "$P")
    FAKE_UNAME=Darwin FAKE_EP_LABEL="" launch java "$P"
    after=$(snap "$P")
    assert_refused "darwin image without entrypoint label" "predates the runtime user remap"
    check "darwin old image: project byte-identical" test "$before" = "$after"

    new_project
    FAKE_UNAME=Darwin FAKE_DAEMON_NAME=colima launch java "$P"
    assert_launched "darwin java"
    check "darwin: nonce file written" test -f "$P/.claudeproject/.launch-nonce"
    check "darwin: nonce passed equals the file" e_has "CLAUDE_ENV_LAUNCH_NONCE=$(cat "$P/.claudeproject/.launch-nonce")"
    if [ "$BUSYBOX" = true ]; then
        skip "darwin: nonce is 32 hex digits" "busybox od may not take -An -tx1 -N16"
    else
        check "darwin: nonce is 32 hex digits" test "$(tr -d '\n' < "$P/.claudeproject/.launch-nonce" | grep -cE '^[0-9a-f]{32}$')" -eq 1
    fi
    check "darwin: state folder .gitignore written" test -f "$P/.claudeproject/.gitignore"
    check "darwin: runtime from the daemon name" e_has CLAUDE_ENV_HOST_RUNTIME=colima
    check "darwin: host OS passed" e_has CLAUDE_ENV_HOST_OS=Darwin
    check_not "darwin: enough memory draws no warning" err_has "less than about 5.5 GiB"

    new_project
    FAKE_UNAME=Darwin FAKE_MEMTOTAL=4000000000 launch java "$P"
    assert_launched "darwin low memory"
    check "darwin low memory: warning" err_has "less than about 5.5 GiB"

    new_project
    launch c "$P"
    check_not "linux: no nonce file" test -e "$P/.claudeproject/.launch-nonce"
    check_not "linux: no nonce variable" e_has_name CLAUDE_ENV_LAUNCH_NONCE
    check_not "linux: no runtime variable" e_has_name CLAUDE_ENV_HOST_RUNTIME
}

# build.sh against the fake docker: build arguments, the macOS allowlist and the
# plugin checks.
cell_build() {
    FAKE_UNAME=Darwin FAKE_ID_U=501 FAKE_ID_G=20 build latest java
    check "build: macOS user builds" test "$RC" -eq 0
    check "build: UID 501 passed to the common build" build_vec_has Dockerfile.base USER_UID=501
    check "build: GID 20 passed to the common build" build_vec_has Dockerfile.base USER_GID=20
    check "build: user IDs go to the common build only" test "$(build_vec_count USER_UID=501)" -eq 1
    check_not "build: no BASE_IMAGE arg is passed" eval 'build_tokens | grep -q "^BASE_IMAGE="'
    check "build: compose names the variant" build_vec_has compose java
    check "build: one common build" test "$(build_vec_count Dockerfile.base)" -eq 1
    check "build: one compose build" test "$(build_vec_count compose)" -eq 1
    check "build: one install-stage build" test "$(build_vec_count install)" -eq 1
    check "build: install stage is tagged as its own image" build_vec_has install claude-env-install:latest
    check "build: harness build names the install image" build_vec_has VARIANT_IMAGE=agent-env-java INSTALL_IMAGE=claude-env-install
    check "build: install stage uses the harness Dockerfile" build_vec_has install harness/claude/Dockerfile
    check "build: one harness build for the variant" test "$(build_vec_count VARIANT_IMAGE=agent-env-java)" -eq 1
    check "build: harness build uses the harness Dockerfile" build_vec_has VARIANT_IMAGE=agent-env-java harness/claude/Dockerfile
    check "build: harness build tags the final image" build_vec_has VARIANT_IMAGE=agent-env-java claude-env-java:latest
    check_not "build: harness build has no --target" build_vec_has VARIANT_IMAGE=agent-env-java --target
    check "build: single variant does not read the service list" test "$(build_vec_count VARIANT_IMAGE=agent-env-c)" -eq 0
    check "build: order is common, compose, install, harness" test \
        "$(build_vec_line Dockerfile.base),$(build_vec_line compose),$(build_vec_line install),$(build_vec_line VARIANT_IMAGE=agent-env-java)" = "1,2,3,4"
    check "build: cache-buster is the year and month" eval 'build_tokens | grep -Eqx "TRAFILATURA_UA_REFRESH=[0-9]{4}-[0-9]{2}"'
    check_not "build: no switch, no --no-cache" build_has --no-cache
    check_not "build: no switch, no --pull" build_has --pull

    FAKE_ID_U=0 FAKE_ID_G=0 build
    check "build: root builder succeeds" test "$RC" -eq 0
    check "build: UID 0 becomes 1000" build_vec_has Dockerfile.base USER_UID=1000
    check "build: GID 0 becomes 1000" build_vec_has Dockerfile.base USER_GID=1000
    check_not "build: no UID 0 left" build_has USER_UID=0

    FAKE_UNAME=Darwin build latest c
    check "build: darwin variant refusal exit" test "$RC" -eq 1
    check "build: darwin variant refusal message" err_has "does not build on macOS; supported: java java-angular"
    check "build: darwin refusal precedes every docker call" test ! -e "$BUILD_FILE"

    FAKE_UNAME=Darwin build
    check "build: darwin without a variant builds" test "$RC" -eq 0
    check "build: darwin compose gets java" build_has java
    check "build: darwin compose gets java-angular" build_has java-angular
    check "build: darwin harness image for java" test "$(build_vec_count VARIANT_IMAGE=agent-env-java)" -eq 1
    check "build: darwin harness image for java-angular" test "$(build_vec_count VARIANT_IMAGE=agent-env-java-angular)" -eq 1
    check "build: darwin builds no other variant" test "$(build_vec_count VARIANT_IMAGE=agent-env-c)" -eq 0

    # All variants on Linux: the list comes from `compose config --services`
    # (the fake prints x86, c, java) and is built sorted.
    build
    check "build: all variants builds" test "$RC" -eq 0
    check "build: compose gets every listed service" eval 'build_vec_has compose c && build_vec_has compose java && build_vec_has compose x86'
    check_not "build: compose gets no unlisted service" build_vec_has compose java-angular
    check "build: all variants, one install-stage build" test "$(build_vec_count install)" -eq 1
    check "build: all variants, one harness build each" test \
        "$(build_vec_count VARIANT_IMAGE=agent-env-c),$(build_vec_count VARIANT_IMAGE=agent-env-java),$(build_vec_count VARIANT_IMAGE=agent-env-x86)" = "1,1,1"
    check "build: harness builds are sorted" test \
        "$(build_vec_line VARIANT_IMAGE=agent-env-c),$(build_vec_line VARIANT_IMAGE=agent-env-java),$(build_vec_line VARIANT_IMAGE=agent-env-x86)" = "4,5,6"

    build --harness pi sometag c
    check "build: --harness builds" test "$RC" -eq 0
    check "build: --harness selects the Dockerfile" build_vec_has VARIANT_IMAGE=agent-env-c harness/pi/Dockerfile
    check "build: --harness and tag name the image" build_vec_has VARIANT_IMAGE=agent-env-c pi-env-c:sometag
    check "build: tag reaches the harness build" build_vec_has VARIANT_IMAGE=agent-env-c BASE_TAG=sometag
    check "build: tag reaches the install stage" build_vec_has install BASE_TAG=sometag
    check "build: --harness and tag name the install image" build_vec_has install pi-env-install:sometag
    check "build: tag names the common image" build_vec_has Dockerfile.base agent-env-common:sometag

    # A failing or empty service list stops the build before any docker build.
    FAKE_CONFIG_STATUS=1 build
    check "build: failing service list refused" test "$RC" -eq 1
    check "build: failing service list message" err_has "cannot read the variant list"
    check "build: failing service list precedes every docker build" test ! -e "$BUILD_FILE"
    FAKE_SERVICES="" build
    check "build: empty service list refused" test "$RC" -eq 1
    check "build: empty service list message" err_has "no variants in docker-compose.yml"
    check "build: empty service list precedes every docker build" test ! -e "$BUILD_FILE"

    # --refresh: no cache on every step except the per-variant harness builds
    # (they copy from the install image and rebuild when the copied files change); --pull on
    # the common image only (the later steps build FROM local images).
    build --refresh latest c
    check "build: --refresh builds" test "$RC" -eq 0
    check "build: --refresh, common without cache" build_vec_has Dockerfile.base --no-cache
    check "build: --refresh, common pulls" build_vec_has Dockerfile.base --pull
    check "build: --refresh, compose without cache" build_vec_has compose --no-cache
    check "build: --refresh, install stage without cache" build_vec_has install --no-cache
    check_not "build: --refresh, harness build keeps the cache" build_vec_has VARIANT_IMAGE=agent-env-c --no-cache
    check "build: --refresh, --pull on one vector only" test "$(build_vec_count --pull)" -eq 1
    check "build: --refresh, tag and variant kept" build_vec_has VARIANT_IMAGE=agent-env-c claude-env-c:latest

    build latest c --refresh-harness
    check "build: --refresh-harness builds" test "$RC" -eq 0
    check "build: --refresh-harness, install stage without cache" build_vec_has install --no-cache
    check "build: --refresh-harness, --no-cache on one vector only" test "$(build_vec_count --no-cache)" -eq 1
    check_not "build: --refresh-harness, no --pull" build_has --pull

    FAKE_COMPOSE_STATUS=1 build
    check "build: missing compose plugin refused" test "$RC" -eq 1
    check "build: missing compose message" err_has "'docker compose' is not available"
    check "build: compose check precedes every docker build" test ! -e "$BUILD_FILE"
    FAKE_BUILDX_STATUS=1 build
    check "build: missing buildx plugin refused" test "$RC" -eq 1
    check "build: missing buildx message" err_has "'docker buildx' is not available"

    build -h
    check "build: -h exits 1" test "$RC" -eq 1
    check "build: usage explains the single positional" err_has "./build.sh java builds every variant with tag java"
    check "build: usage names --refresh" err_has "--refresh: Rebuild the common image, the variants and the harness install without the build cache"
    check "build: usage names --refresh-harness" err_has "--refresh-harness: Re-run only the harness install"
}

# The lint must pass on the tree and must fail, naming file:line, on a scratch
# copy of launch.sh with each forbidden construct appended on its own line.
cell_lint() {
    local lintroot="$TMP/lintroot" construct n
    check "lint: tests/portability-lint.sh passes on the tree" bash "$REPO/tests/portability-lint.sh"
    mkdir -p "$lintroot"
    cp -r "$TMP/repo/." "$lintroot/"
    while IFS= read -r construct; do
        cp "$TMP/repo/launch.sh" "$lintroot/launch.sh"
        printf '%s\n' "$construct" >> "$lintroot/launch.sh"
        n=$(wc -l < "$lintroot/launch.sh" | tr -d ' ')
        PORTABILITY_LINT_ROOT="$lintroot" bash "$REPO/tests/portability-lint.sh" > "$TMP/out" 2> "$TMP/err"
        RC=$?
        check "lint: '$construct' fails the lint" test "$RC" -eq 1
        check "lint: '$construct' is named at launch.sh:$n" out_has "launch.sh:$n:"
    done <<'EOF'
x=${y,,}
x=${y^^}
x=${y,}
x=${y^}
x=${y,,[A]}
declare -A m
local -A m
typeset -A m
declare -n r=x
typeset -n r=x
mapfile -t a < f
readarray -t a < f
sed -i s/a/b/ f
sed -Ei s/a/b/ f
sed -n -i p f
sed --in-place s/a/b/ f
sha256sum f
timeout 3 true
if timeout 3 true; then :; fi
! timeout 3 true
xargs -r true
xargs --no-run-if-empty true
x=$(case a in a) :;; esac)
declare -g -A m
local -r -A m
sed -e s/a/b/ -i f
sed -n -e p -i f
time timeout 3 true
nohup timeout 3 true
nice timeout 3 true
xargs timeout 3 true
readlink -f x
EOF
}

finish() {
    echo "$PASS passed, $FAIL failed, $SKIP skipped"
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
cell_host_identity
cell_rootless
cell_ports
cell_darwin
cell_build
cell_lint
finish
