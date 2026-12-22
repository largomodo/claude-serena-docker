#!/bin/bash
# End-to-end request-shape test for one harness/provider cell. Needs a built
# image (./build.sh --harness <h> latest c) and a Docker daemon. Runs a temp copy
# of launch.sh with a fixture .env pointing GATEWAY_BASE_URL at a stub gateway
# that runs inside the container, runs the harness once non-interactively and
# asserts at least one POST to the cell's path with an Authorization header and
# without x-api-key (pi's Messages route may carry x-api-key as well: Pi's
# Anthropic client always sets it from the same key). Never reads the
# repository's .env.
#
# Usage: tests/cell-request-shape.sh [--project <dir>] [--cmd <bash>]
#        [--drop-arg <K=V>] [--model <id>] <harness> <provider>
#   --project   existing project directory (default: an empty temp directory)
#
# Rootless Docker maps the container's codeuser to a subordinate uid that owns
# nothing on the host, so the state folder launch.sh creates would be read-only
# to it. When the daemon is rootless the script runs launch.sh under umask 000
# and makes the default temp project world-writable; a --project directory is
# the caller's and must already be writable by others (chmod 777).
#   --cmd       bash command run instead of the cell's harness invocation
#   --drop-arg  a `docker run` -e pair to remove (e.g. ANTHROPIC_API_KEY=)
#   --model     model ID the cell's harness invocation selects (cells that use it)

set -u

HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(dirname "$HERE")
PORT=18999
PROJECT=""
CMD=""
DROP_ARG=""
MODEL=""
ALLOW_X_API_KEY=false

usage() {
    sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//' >&2
    exit 2
}

while [ $# -gt 0 ]; do
    case "$1" in
        --project) PROJECT="${2:-}"; shift ;;
        --cmd) CMD="${2:-}"; shift ;;
        --drop-arg) DROP_ARG="${2:-}"; shift ;;
        --model) MODEL="${2:-}"; shift ;;
        -h|--help) usage ;;
        --) shift; break ;;
        -*) echo "Error: unknown option '$1'" >&2; usage ;;
        *) break ;;
    esac
    shift
done
if [ $# -ne 2 ]; then
    usage
fi
HARNESS="$1"
PROVIDER="$2"

# One row per cell: the harness invocation and the path it must POST to. A
# harness exits non-zero against the 401 stub, so the command's status is not
# an assertion.
case "$HARNESS/$PROVIDER" in
    claude/gateway)
        CELL_CMD='claude -p "Reply with the word ok."'
        EXPECT_PATH=/v1/messages
        ;;
    pi/gateway)
        # --model picks the route: fake-chat-model is on the Chat Completions
        # route, fake-messages-model on the Messages route (the stub run fixes its path).
        CELL_CMD="pi -p --model gateway/${MODEL:-fake-chat-model} \"Reply with the word ok.\""
        case "$MODEL" in
            fake-messages-model) EXPECT_PATH=/v1/messages; ALLOW_X_API_KEY=true ;;
            *) EXPECT_PATH=/v1/chat/completions ;;
        esac
        ;;
    codex/gateway)
        # A reduced-environment run is made with
        #   --cmd 'env -i HOME=$HOME PATH=$PATH GATEWAY_API_KEY=x codex exec --skip-git-repo-check "ok"'
        # and must record the same request.
        CELL_CMD='codex exec --skip-git-repo-check "Reply with the word ok."'
        EXPECT_PATH=/v1/responses
        ;;
    */openrouter)
        echo "Error: $HARNESS/$PROVIDER has a fixed public URL; it is covered by tests/launch-providers.sh" >&2
        exit 2
        ;;
    *)
        echo "Error: no request-shape cell for $HARNESS/$PROVIDER" >&2
        exit 2
        ;;
esac
if [ -n "$CMD" ]; then
    CELL_CMD="$CMD"
fi
if [ "$ALLOW_X_API_KEY" = true ]; then
    EXPECT_AUTH="Authorization (x-api-key allowed)"
else
    EXPECT_AUTH="Authorization and without x-api-key"
fi

TMP=$(mktemp -d)
ROOTLESS=false
TEMP_PROJECT=false
# Files the container created in the temp project belong to a subordinate uid
# under rootless Docker; container root is the host user there and can remove them.
cleanup() {
    if [ "$ROOTLESS" = true ] && [ "$TEMP_PROJECT" = true ]; then
        "$REAL_DOCKER" run --rm --user 0 --entrypoint rm -v "$TMP:/t" "$HARNESS-env-c:latest" -rf /t/project > /dev/null 2>&1 || true
    fi
    rm -rf "$TMP"
}
trap cleanup EXIT
REAL_DOCKER=$(command -v docker)
if [ -z "$REAL_DOCKER" ]; then
    echo "Error: docker not found" >&2
    exit 2
fi
if "$REAL_DOCKER" info --format '{{.SecurityOptions}}' 2>/dev/null | grep -q rootless; then
    ROOTLESS=true
fi
if [ -z "$PROJECT" ]; then
    PROJECT="$TMP/project"
    TEMP_PROJECT=true
    mkdir -p "$PROJECT"
    if [ "$ROOTLESS" = true ]; then
        chmod 777 "$PROJECT"
    fi
fi
LAUNCH_UMASK=$(umask)
if [ "$ROOTLESS" = true ]; then
    LAUNCH_UMASK=000
fi

# Provider variables of the real shell must not leak into the cell.
for v in $(compgen -e | grep -E '^(GATEWAY_|OPENROUTER_|ANTHROPIC_|CLAUDE_CODE_)'); do
    unset "$v"
done

mkdir -p "$TMP/repo" "$TMP/bin"
cp "$REPO/launch.sh" "$TMP/repo/launch.sh"
cp -r "$REPO/harness" "$TMP/repo/harness"
cat > "$TMP/repo/.env" <<ENVEOF
GATEWAY_API_KEY=fixture-gateway-key
GATEWAY_BASE_URL=http://127.0.0.1:$PORT
GATEWAY_MODELS=fake-chat-model
GATEWAY_MESSAGES_MODELS=fake-messages-model
GATEWAY_CODEX_MODEL=fake-codex-model
GATEWAY_FABLE_MODEL=fake-claude-model
GATEWAY_OPUS_MODEL=fake-claude-model
GATEWAY_SONNET_MODEL=fake-claude-model
GATEWAY_HAIKU_MODEL=fake-claude-model
GATEWAY_SUBAGENT_MODEL=fake-claude-model
ENVEOF

# The script the container runs after provisioning: start the stub, run the
# cell, print the stub's record.
CELL_SCRIPT=$(cat <<SCRIPT
python3 /stub.py --port $PORT --record /tmp/stub.rec &
for i in \$(seq 50); do
    if (exec 3<>/dev/tcp/127.0.0.1/$PORT) 2>/dev/null; then break; fi
    sleep 0.1
done
$CELL_CMD > /tmp/cell.log 2>&1 || true
sed 's/^/STUB /' /tmp/stub.rec 2>/dev/null
SCRIPT
)

# Replay mode: `run` is rewritten and handed to the real docker, which inherits
# the variables launch.sh exported for its -e NAME arguments.
cat > "$TMP/bin/docker" <<'FAKE'
#!/bin/bash
if [ "$1" != run ]; then
    exec "$REAL_DOCKER" "$@"
fi
shift
vec=("$@")
n=${#vec[@]}
out=(run)
i=0
while [ "$i" -lt $((n - 1)) ]; do
    t="${vec[$i]}"
    case "$t" in
        -it) out+=(-i) ;;
        -p)
            if [ "${vec[$((i + 1))]}" = 24282:24282 ]; then i=$((i + 1)); else out+=("$t"); fi
            ;;
        -e)
            if [ -n "${DROP_ARG:-}" ] && [ "${vec[$((i + 1))]}" = "$DROP_ARG" ]; then i=$((i + 1)); else out+=("$t"); fi
            ;;
        *) out+=("$t") ;;
    esac
    i=$((i + 1))
done
exec "$REAL_DOCKER" "${out[@]}" -v "$STUB_PY:/stub.py:ro" "${vec[$((n - 1))]}" bash -c "$CELL_SCRIPT"
FAKE
chmod +x "$TMP/bin/docker"

OUT=$(cd "$TMP/repo" && umask "$LAUNCH_UMASK" && REAL_DOCKER="$REAL_DOCKER" DROP_ARG="$DROP_ARG" CELL_SCRIPT="$CELL_SCRIPT" \
    STUB_PY="$HERE/stub-gateway.py" PATH="$TMP/bin:$PATH" \
    bash ./launch.sh --harness "$HARNESS" --provider "$PROVIDER" c "$PROJECT" 2>&1)
printf '%s\n' "$OUT" | grep '^STUB ' || true

if printf '%s\n' "$OUT" | grep '^STUB ' | sed 's/^STUB //' | jq -es --arg p "$EXPECT_PATH" --argjson allow "$ALLOW_X_API_KEY" \
    'any(.[]; .method == "POST" and .path == $p and (.auth_headers | index("authorization") != null) and ($allow or (.auth_headers | index("x-api-key") == null)))' > /dev/null; then
    echo "PASS: $HARNESS/$PROVIDER POST $EXPECT_PATH with $EXPECT_AUTH"
else
    echo "FAIL: $HARNESS/$PROVIDER: no POST $EXPECT_PATH with $EXPECT_AUTH" >&2
    exit 1
fi
