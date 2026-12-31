#!/usr/bin/env bash
# Integration test for resources/scripts/entrypoint.sh (claude-env-entrypoint)
# against built images. Needs a Docker daemon and the images; runs the wrapper
# directly (--entrypoint claude-env-entrypoint) with the four CLAUDE_ENV_* host
# variables set by hand, so the rootless development daemon can exercise the
# remap by passing CLAUDE_ENV_DAEMON_ROOTLESS=false.
# Projects are prepared and removed through containers run with --user 0: a
# directory chowned to a foreign UID belongs to a subuid on a rootless daemon
# and cannot be touched from the host.
# Branches covered (one section_* function each): unchanged, remap, root mode,
# environment, decision order, Darwin, errors, git, performance, layout; --builds,
# --java and --image-dev add the optional sections. Built images are required.
# The layout section checks what harness/<name>/Dockerfile copies onto the
# variant image: owners, the CLI link and the shared variant layers.
# Usage: tests/entrypoint-remap.sh [--harness <name>] [--builds] [--java] [--image-dev]
#   default run: images <harness>-env-c (and agent-env-c for the shared-layer
#                check of the layout section, skipped if absent)
#   --builds:    Dockerfile.base user creation for several builder IDs
#   --java:      remapped <harness>-env-java (read access to the root-owned trees)
#   --image-dev: image-dev under a remap (inner daemon starts)

# shellcheck disable=SC2016 # commands in single quotes run inside the container, where the expansion belongs
set -u

HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(dirname "$HERE")
HARNESS=claude
DO_BUILDS=false
DO_JAVA=false
DO_IMAGE_DEV=false
while [ $# -gt 0 ]; do
    case "$1" in
        --harness) HARNESS="${2:-}"; shift ;;
        --builds) DO_BUILDS=true ;;
        --java) DO_JAVA=true ;;
        --image-dev) DO_IMAGE_DEV=true ;;
        *) echo "Usage: $0 [--harness <name>] [--builds] [--java] [--image-dev]" >&2; exit 2 ;;
    esac
    shift
done

IMG_C="${HARNESS}-env-c:latest"
TMP=$(mktemp -d)
PASS=0
FAIL=0
RC=0
OUT=""
HV=()
PROJECTS=()

cleanup() {
    local p
    for p in ${PROJECTS[@]+"${PROJECTS[@]}"}; do
        docker run --rm --user 0 --entrypoint bash -v "$p:/p" "$IMG_C" -c 'chown -R 0:0 /p; rm -rf /p/* /p/.[!.]*' >/dev/null 2>&1
    done
    rm -rf "$TMP"
}
trap cleanup EXIT

ok() { PASS=$((PASS + 1)); }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1" >&2; }
check() {
    local desc="$1"
    shift
    if "$@"; then ok; else bad "$desc"; fi
}
out_has() { printf '%s\n' "$OUT" | grep -qF -- "$1"; }
out_last() { printf '%s\n' "$OUT" | tail -n 1; }

# hv <uid> <gid> <os> <rootless>: fills HV with the four -e flags.
hv() {
    HV=(-e "CLAUDE_ENV_HOST_UID=$1" -e "CLAUDE_ENV_HOST_GID=$2" -e "CLAUDE_ENV_HOST_OS=$3" -e "CLAUDE_ENV_DAEMON_ROOTLESS=$4")
}

# ep <image> [docker options...] -- <command...>: runs claude-env-entrypoint with
# the command as the real entrypoint plus its arguments; sets RC and OUT
# (stdout and stderr). No -t: fds 0-2 are pipes, a case of its own.
ep() {
    local image="$1" opts=()
    shift
    while [ "$1" != -- ]; do
        opts+=("$1")
        shift
    done
    shift
    OUT=$(docker run --rm --entrypoint claude-env-entrypoint ${opts[@]+"${opts[@]}"} "$image" "$@" 2>&1)
    RC=$?
}

# project <name> <uid> [mode]: a host directory under TMP, owned by <uid> inside
# the daemon's mapping; the path is in PROJECT.
project() {
    PROJECT="$TMP/$1"
    mkdir -p "$PROJECT"
    PROJECTS+=("$PROJECT")
    docker run --rm --user 0 --entrypoint bash -v "$PROJECT:/p" "$IMG_C" -c "chown $2:$2 /p && chmod ${3:-755} /p" >/dev/null 2>&1
}

# in_project <command>: runs a shell command as root over the project.
in_project() {
    docker run --rm --user 0 --entrypoint bash -v "$PROJECT:/p" "$IMG_C" -c "$1" 2>&1
}

IMAGE_UID=$(docker run --rm --entrypoint id "$IMG_C" -u 2>/dev/null)
if [ -z "$IMAGE_UID" ]; then
    echo "Error: image $IMG_C is not built" >&2
    exit 2
fi

# Each section_* function covers one branch of the entrypoint decision order and
# prepares its own projects, so the sections do not depend on each other.
section_unchanged() {
    project unchanged "$IMAGE_UID"
    hv "$IMAGE_UID" "$IMAGE_UID" Linux false
    ep "$IMG_C" "${HV[@]}" -v "$PROJECT:/workspace" -- bash -c 'id -u'
    check "unchanged: exit 0" test "$RC" -eq 0
    check "unchanged: branch line" out_has "claude-env-entrypoint: unchanged (uid $IMAGE_UID)"
    check "unchanged: uid" test "$(out_last)" = "$IMAGE_UID"
    check_not_remap "unchanged"

    project foreign 2000
    ep "$IMG_C" -v "$PROJECT:/workspace" -- bash -c 'id -u'
    check "no variables, unwritable /workspace: stops naming launch.sh" out_has "start this image with ./launch.sh"
    check "no variables, unwritable /workspace: exit 1" test "$RC" -eq 1
    project plainwritable "$IMAGE_UID"
    ep "$IMG_C" -v "$PROJECT:/workspace" -- bash -c 'id -u'
    check "no variables, writable /workspace: unchanged" out_has "unchanged (no launch.sh variables)"
}

check_not_remap() {
    if out_has "claude-env-entrypoint: remap"; then bad "$1: took the remap branch"; else ok; fi
}

section_remap() {
    local wk mnt before after
    project remap 1234
    wk="$PROJECT"
    hv 1234 1234 Linux false
    ep "$IMG_C" "${HV[@]}" -v "$PROJECT:/workspace" -- bash -c '
        id -u; id -g; touch /workspace/made; stat -c %u /workspace/made
        sudo true && echo sudo-ok
        echo x > /dev/stdout
        id -nG
        find / -xdev -uid '"$IMAGE_UID"' 2>/dev/null | wc -l'
    check "remap: exit 0" test "$RC" -eq 0
    check "remap: branch line names both IDs" out_has "claude-env-entrypoint: remap $IMAGE_UID -> 1234:1234"
    check "remap: new uid" out_has "1234"
    check "remap: file created in /workspace carries 1234" test "$(printf '%s\n' "$OUT" | grep -c '^1234$')" -ge 3
    check "remap: sudo works" out_has sudo-ok
    check "remap: dialout and plugdev kept" out_has dialout
    check "remap: nothing left owned by the old uid" test "$(out_last)" = 0
    check "remap: duration under 1 s (c image)" remap_fast

    project thirdowner 2000 777
    mnt="$PROJECT"
    in_project 'echo seed > /p/seed && chown 2000:2000 /p/seed' >/dev/null
    before=$(in_project 'stat -c %u /p /p/seed')
    check "remap: the third-owner mount starts as 2000 for the directory and its file" test "$before" = "$(printf '2000\n2000')"
    ep "$IMG_C" "${HV[@]}" -v "$wk:/workspace" -v "$mnt:/data" -- stat -c %u /data /data/seed
    after=$(printf '%s\n' "$OUT" | tail -n 2)
    check "remap: a bind mount owned by another uid keeps its owner and its files' owners" test "$after" = "$before"

    hv 1234 1234 Linux false
    ep "$IMG_C" "${HV[@]}" -v "$wk:/workspace" -- bash -c 'printf "%s|" "$@"' _ "a b" "" 'c'
    check "remap: arguments forwarded unchanged" test "$(out_last)" = "a b||c|"
}

# remap_fast: the branch line's seconds are below 1.
remap_fast() {
    local secs
    secs=$(printf '%s\n' "$OUT" | sed -n 's/.*files, \([0-9.]*\)s$/\1/p' | head -n 1)
    [ -n "$secs" ] && awk -v s="$secs" 'BEGIN { exit !(s < 1) }'
}

section_root_mode() {
    project root 0
    hv 1000 1000 Linux true
    ep "$IMG_C" "${HV[@]}" -v "$PROJECT:/workspace" -- bash -c 'id -u; echo "HOME=$HOME USER=$USER IS_SANDBOX=${IS_SANDBOX-}"'
    check "root mode: branch line" out_has "root mode (rootless daemon)"
    check "root mode: uid 0" test "$(printf '%s\n' "$OUT" | grep -cx 0)" -ge 1
    check "root mode: HOME and USER" out_has "HOME=/home/codeuser USER=codeuser"
    if [ "$HARNESS" = claude ]; then
        check "root mode: IS_SANDBOX for claude" out_has "IS_SANDBOX=1"
    fi
    ep "$IMG_C" "${HV[@]}" -- /nonexistent/start-dockerd.sh
    check "root mode: image-dev and java-docker refused" out_has "need a rootful Docker daemon"
    check "root mode: refusal exit 1" test "$RC" -eq 1
}

section_environment() {
    local before after drop
    # Dropped from the comparison: the entrypoint's own lines, the identity
    # variables, the host IDs (they differ by construction) and the ld.so
    # notice setuid sudo prints for a bare-name LD_PRELOAD.
    drop='^(claude-env-entrypoint:|ERROR: ld\.so:|(USER|LOGNAME|HOME|SHELL|_|SHLVL|OLDPWD|CLAUDE_ENV_HOST_UID|CLAUDE_ENV_HOST_GID)=)'
    project env 1234 777
    hv 1234 1234 Linux false
    ep "$IMG_C" "${HV[@]}" --hostname remap-env -e LD_PRELOAD=libm.so.6 -v "$PROJECT:/workspace" -- bash -c 'env | sort'
    after=$(printf '%s\n' "$OUT" | grep -vE "$drop")
    hv "$IMAGE_UID" "$IMAGE_UID" Linux false
    ep "$IMG_C" "${HV[@]}" --hostname remap-env -e LD_PRELOAD=libm.so.6 -v "$PROJECT:/workspace" -- bash -c 'env | sort'
    before=$(printf '%s\n' "$OUT" | grep -vE "$drop")
    check "environment: equal across the hop apart from the identity variables" test "$before" = "$after"
    check "environment: LD_PRELOAD survives the hop" test "$(printf '%s\n' "$after" | grep -c '^LD_PRELOAD=libm.so.6$')" -eq 1
    check "environment: no SUDO_ variables" test "$(printf '%s\n' "$after" | grep -c '^SUDO_')" -eq 0
}

section_decision_order() {
    project order 1234 777
    hv 1234 1234 Linux true
    ep "$IMG_C" "${HV[@]}" -v "$PROJECT:/workspace" -- bash -c 'id -u'
    check "order: the rootless flag wins over a writable project" test "$(out_last)" = 0
    hv 4321 4321 Linux false
    ep "$IMG_C" "${HV[@]}" -v "$PROJECT:/workspace" -- bash -c 'id -u'
    check "order: a world-writable project with a foreign host UID remaps" test "$(out_last)" = 4321

    project shared 2000
    in_project "mkdir /p/.${HARNESS}project && chown 2000:2000 /p/.${HARNESS}project && chmod 755 /p/.${HARNESS}project" >/dev/null
    hv 1234 1234 Linux false
    ep "$IMG_C" "${HV[@]}" -v "$PROJECT:/workspace" -- bash -c 'id -u'
    check "order: a state folder of another user stops with its owner named" out_has "belongs to uid 2000"
    check "order: shared state folder exit 1" test "$RC" -eq 1
}

section_darwin() {
    local nonce=0123456789abcdef0123456789abcdef
    project darwin 1234 777
    in_project "mkdir /p/.${HARNESS}project && chmod 777 /p/.${HARNESS}project" >/dev/null
    hv 1234 1234 Darwin false
    ep "$IMG_C" "${HV[@]}" -e CLAUDE_ENV_HOST_RUNTIME=colima -e "CLAUDE_ENV_LAUNCH_NONCE=$nonce" \
        -v "$PROJECT:/workspace" -v "$PROJECT/.${HARNESS}project:/home/codeuser/.serena" -- bash -c 'id -u'
    check "darwin: missing nonce stops" out_has "not shared into the Colima VM"
    check "darwin: missing nonce exit 1" test "$RC" -eq 1
    in_project "echo wrong > /p/.${HARNESS}project/.launch-nonce" >/dev/null
    ep "$IMG_C" "${HV[@]}" -e CLAUDE_ENV_HOST_RUNTIME=docker-desktop -e "CLAUDE_ENV_LAUNCH_NONCE=$nonce" \
        -v "$PROJECT:/workspace" -v "$PROJECT/.${HARNESS}project:/home/codeuser/.serena" -- bash -c 'id -u'
    check "darwin: mismatching nonce stops" out_has "File sharing"
    in_project "echo $nonce > /p/.${HARNESS}project/.launch-nonce" >/dev/null
    ep "$IMG_C" "${HV[@]}" -e "CLAUDE_ENV_LAUNCH_NONCE=$nonce" \
        -v "$PROJECT:/workspace" -v "$PROJECT/.${HARNESS}project:/home/codeuser/.serena" -- bash -c 'echo "id=$(id -u) nonce=${CLAUDE_ENV_LAUNCH_NONCE-unset}"'
    check "darwin: matching nonce passes, unchanged on writable mounts" out_has "unchanged (uid $IMAGE_UID, writable mounts)"
    check "darwin: the nonce is not inherited by the session" out_has "nonce=unset"
}

section_errors() {
    project errors 1234 777
    hv 33 33 Linux false
    ep "$IMG_C" "${HV[@]}" -v "$PROJECT:/workspace" -- bash -c 'id -u'
    check "error: colliding UID 33" out_has "already belongs to the account"
    check "error: colliding UID exit 1" test "$RC" -eq 1
    hv 0 0 Linux false
    ep "$IMG_C" "${HV[@]}" -v "$PROJECT:/workspace" -- bash -c 'id -u'
    check "error: host UID 0 on a rootful daemon" out_has "cannot be mapped; root mode is only used on a rootless daemon"
    hv abc 1234 Linux false
    ep "$IMG_C" "${HV[@]}" -v "$PROJECT:/workspace" -- bash -c 'id -u'
    check "error: non-numeric host UID stops in stage 1" out_has "cannot be mapped"
    check "error: non-numeric host UID leaves no remap line" test "$(printf '%s\n' "$OUT" | grep -c 'claude-env-entrypoint: remap')" -eq 0

    hv 1234 1234 Linux false
    ep "$IMG_C" "${HV[@]}" -v "$PROJECT:/workspace" -- bash -c 'sudo rm /etc/sudoers.d/codeuser; CLAUDE_ENV_HOST_UID=4321 CLAUDE_ENV_HOST_GID=4321 claude-env-entrypoint bash -c true; echo "rc=$?"; ls /dev/shm | grep -c claude-env-hop'
    check "error: failing sudo -n true is reported" out_has "sudo is unavailable; cannot remap"
    check "error: failing sudo -n true leaves no file in /dev/shm" test "$(out_last)" = 0
}

section_git() {
    local mode
    for mode in "$IMAGE_UID:false" "1234:false" "1000:true"; do
        project "git-${mode%%:*}-${mode##*:}" "${mode%%:*}" 755
        # Created inside a container: the project already belongs to a subuid
        # the host user cannot write.
        in_project "git init -q /p && git init -q /p/nested && chown -R ${mode%%:*}:${mode%%:*} /p" >/dev/null
        hv "${mode%%:*}" "${mode%%:*}" Linux "${mode##*:}"
        ep "$IMG_C" "${HV[@]}" -v "$PROJECT:/workspace" -- bash -c 'git -C /workspace status --short >/dev/null && git -C /workspace/nested status --short >/dev/null && echo git-ok'
        check "git status in /workspace and a nested repository ($mode)" out_has git-ok
    done
}

# layer_mb <image> <env-vars...>: container-layer growth after a remap, in MB.
layer_mb() {
    local image="$1" name="remap-size-$$" size
    shift
    project "layer" 1234
    docker run --name "$name" --entrypoint claude-env-entrypoint "$@" -v "$PROJECT:/workspace" "$image" bash -c true >/dev/null 2>&1
    size=$(docker ps -a --size --filter "name=$name" --format '{{.Size}}' | awk '{ print $1 }')
    docker rm -f "$name" >/dev/null 2>&1
    printf '%s\n' "$size" | awk '{ v = $0 + 0; u = $0; sub(/^[0-9.]+/, "", u); if (u == "GB") v *= 1000; else if (u == "kB") v /= 1000; else if (u == "B") v /= 1000000; print v }'
}

section_performance() {
    local img mb
    for img in "$IMG_C" "${HARNESS}-env-java:latest"; do
        if ! docker image inspect "$img" >/dev/null 2>&1; then
            echo "SKIP: performance for $img (not built)" >&2
            continue
        fi
        hv 1234 1234 Linux false
        mb=$(layer_mb "$img" "${HV[@]}")
        check "performance: $img container layer under 50 MB after the remap ($mb MB)" awk -v m="$mb" 'BEGIN { exit !(m < 50) }'
        project perf 1234
        ep "$img" "${HV[@]}" -v "$PROJECT:/workspace" -- bash -c true
        check "performance: $img remap under 1 s" remap_fast
    done
}

section_builds() {
    local pair uid gid tag
    for pair in 1001:100 1001:1000 501:20; do
        uid=${pair%%:*}
        gid=${pair##*:}
        tag="entrypoint-test-$uid-$gid"
        if docker build -q -f "$REPO/Dockerfile.base" --build-arg "USER_UID=$uid" --build-arg "USER_GID=$gid" -t "agent-env-common:$tag" "$REPO" >/dev/null 2>"$TMP/build.err"; then ok; else bad "builds: $pair builds"; continue; fi
        check "builds: $pair user ids" test "$(docker run --rm --entrypoint bash "agent-env-common:$tag" -c 'echo $(id -u):$(id -g)')" = "$uid:$gid"
    done
    check "builds: an image built with 501 runs unchanged for host UID 501" ep_unchanged_501
    hv 1000 1000 Linux false
    project buildsremap 1000
    ep "agent-env-common:entrypoint-test-1001-100" "${HV[@]}" -v "$PROJECT:/workspace" -- bash -c 'id -u'
    check "builds: an image built with 1001 remaps to 1000" out_has "remap 1001 -> 1000:1000"
    if docker build -q -f "$REPO/Dockerfile.base" --build-arg USER_UID=33 --build-arg USER_GID=33 -t "agent-env-common:entrypoint-test-33" "$REPO" >/dev/null 2>"$TMP/build.err"; then
        bad "builds: a colliding builder UID must fail the build"
    else
        check "builds: a colliding builder UID fails with the message" grep -q "builder UID 33 belongs to" "$TMP/build.err"
    fi
}

ep_unchanged_501() {
    hv 501 20 Darwin false
    project builds501 501
    ep "agent-env-common:entrypoint-test-501-20" "${HV[@]}" -v "$PROJECT:/workspace" -- bash -c 'id -u'
    out_has "unchanged (uid 501)"
}

# in_image <command>: runs a shell command in the c image as its default user,
# without the entrypoint; sets RC and OUT.
in_image() {
    OUT=$(docker run --rm --entrypoint bash "$IMG_C" -c "$1" 2>&1)
    RC=$?
}

# What the harness Dockerfile's final stage puts on the variant image. The
# destination directory and missing parents of a COPY --from are root-owned
# and a link given as its source becomes a regular file, and neither shows in
# root mode, so the owners and the link are read directly.
section_layout() {
    local uid variant_layers image_layers
    uid=$(docker run --rm --entrypoint id "$IMG_C" -u 2>/dev/null)
    in_image '$HARNESS_CMD --version >/dev/null && echo version-ok'
    check "layout: \$HARNESS_CMD --version runs as the image user" out_has version-ok
    in_image 'echo "harness=$HARNESS"'
    check "layout: HARNESS names the harness" out_has "harness=$HARNESS"
    case "$HARNESS" in
        claude)
            in_image 'stat -c "%u %n" ~/.local ~/.local/bin ~/.local/share ~/.local/state'
            check "layout: ~/.local and its three directories belong to the image user" test \
                "$(printf '%s\n' "$OUT" | grep -c "^$uid ")" -eq 4
            in_image 'l=~/.local/bin/claude; test -L "$l" && t=$(readlink -f "$l") && test -f "$t" && stat -c "target-owner=%u" "$t"'
            check "layout: ~/.local/bin/claude is a link to a root-owned binary" out_has "target-owner=0"
            in_image 'find ~/.local/share/claude ! -uid 0 | wc -l'
            check "layout: nothing under ~/.local/share/claude belongs to the image user" test "$(out_last)" = 0
            in_image 'find ~/.local -type f -size +100M | wc -l'
            check "layout: the binary is present once" test "$(out_last)" = 1
            ;;
        pi|codex)
            in_image 'l=/usr/local/bin/$HARNESS_CMD; test -L "$l" && t=$(readlink -f "$l") && case "$t" in /usr/local/lib/node_modules/*) stat -c "target-owner=%u" "$t" ;; esac'
            check "layout: /usr/local/bin/$HARNESS is a link into the root-owned package" out_has "target-owner=0"
            ;;
        opencode)
            in_image 'stat -c "%F %u" /usr/local/bin/opencode'
            check "layout: /usr/local/bin/opencode is a root-owned regular file" test "$(out_last)" = "regular file 0"
            in_image 'stat -c "%u %n" /etc/opencode ~/.config ~/.config/opencode ~/.local ~/.local/share ~/.local/share/opencode ~/.local/state ~/.local/state/opencode'
            check "layout: /etc/opencode, the mount targets and their parents belong to the image user" test \
                "$(printf '%s\n' "$OUT" | grep -c "^$uid ")" -eq 8
            ;;
    esac
    if [ "$HARNESS" = codex ]; then
        in_image 'stat -c "%u" /etc/codex; echo "file=$CODEX_REQUIREMENTS_FILE"'
        check "layout: /etc/codex belongs to the image user" test "$(printf '%s\n' "$OUT" | head -n 1)" = "$uid"
        check "layout: CODEX_REQUIREMENTS_FILE is under /etc/codex" out_has "file=/etc/codex/requirements.toml"
    fi
    # The variant layers are stored once for all harnesses only while the
    # harness image sits on the current agent-env-c; after a variant rebuild
    # the harness has to be rebuilt too (docs/building.md).
    if ! docker image inspect agent-env-c:latest >/dev/null 2>&1; then
        echo "SKIP: layout: shared variant layers (agent-env-c:latest not built)" >&2
        return
    fi
    variant_layers=$(docker image inspect --format '{{range .RootFS.Layers}}{{println .}}{{end}}' agent-env-c:latest)
    image_layers=$(docker image inspect --format '{{range .RootFS.Layers}}{{println .}}{{end}}' "$IMG_C" | head -n "$(printf '%s\n' "$variant_layers" | wc -l)")
    check "layout: $IMG_C starts with every layer of agent-env-c:latest" test "$variant_layers" = "$image_layers"
}

section_java() {
    local img="${HARNESS}-env-java:latest"
    project java 1234
    hv 1234 1234 Linux false
    ep "$img" "${HV[@]}" -v "$PROJECT:/workspace" -- bash -c 'test -r /opt/jdtls/plugins && ls /opt/lombok/*.jar >/dev/null && serena --help >/dev/null && echo java-ok'
    check "java: root-owned /opt/jdtls, /opt/lombok and the Serena tree are readable after the remap" out_has java-ok
}

section_image_dev() {
    local img="${HARNESS}-env-image-dev:latest" name="remap-dind-$$"
    project dind 1234
    hv 1234 1234 Linux false
    docker run -d --name "$name" --entrypoint claude-env-entrypoint "${HV[@]}" -v "$PROJECT:/workspace" \
        --cap-add SYS_ADMIN --security-opt seccomp=unconfined --security-opt apparmor=unconfined \
        --security-opt systempaths=unconfined --device /dev/fuse --device /dev/net/tun \
        "$img" /home/codeuser/start-dockerd.sh sleep 600 >/dev/null 2>&1
    for _ in $(seq 1 40); do
        if docker exec "$name" docker info >/dev/null 2>&1; then break; fi
        sleep 2
    done
    check "image-dev: the inner daemon answers from docker exec after a remap" docker exec "$name" docker info
    docker rm -f "$name" >/dev/null 2>&1
}

section_unchanged
section_remap
section_root_mode
section_environment
section_decision_order
section_darwin
section_errors
section_git
section_performance
section_layout
if [ "$DO_BUILDS" = true ]; then section_builds; fi
if [ "$DO_JAVA" = true ]; then section_java; fi
if [ "$DO_IMAGE_DEV" = true ]; then section_image_dev; fi

echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
