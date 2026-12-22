#!/bin/bash
# claude-env-entrypoint: the image's ENTRYPOINT wrapper, installed by
# Dockerfile.base as /usr/local/bin/claude-env-entrypoint. The image USER is
# codeuser; this script decides, before the real entrypoint (init-workspace.sh,
# or start-dockerd.sh for image-dev and java-docker) runs, how that user
# relates to the host user that launched the container.
#
# Usage: claude-env-entrypoint <real-entrypoint> [args...]
#   (internal: --stage2 <mode> <old-uid> <new-uid> <new-gid> <env-file> as root,
#    and --final <real-entrypoint> [args...] as the final user)
#
# launch.sh passes CLAUDE_ENV_HOST_UID, CLAUDE_ENV_HOST_GID, CLAUDE_ENV_HOST_OS
# and CLAUDE_ENV_DAEMON_ROOTLESS. Decision order, first match wins:
#   1. rootless daemon           -> root mode: the host user is container root
#                                   there, and bind mounts show as 0:0
#   2. host UID == own UID       -> unchanged (the builder's own images)
#   3. Darwin, /workspace and ~/.serena writable -> unchanged (Colima and Docker
#      Desktop present mounts as writable for any container UID; their daemon
#      shows no name=rootless, so writability is the signal there)
#   4. host UID 0 or invalid     -> stop (root mode on a rootful daemon would be
#                                   host root)
#   5. otherwise                 -> remap codeuser to the host UID/GID
# Without the variables (a plain docker run): unchanged when /workspace is
# writable, else stop naming launch.sh.
# The host-user signal comes from launch.sh variables, not from mount
# ownership or writability: mkdir -p keeps the first creator as owner, owner 0
# also occurs on a rootful daemon, and a group- or world-writable project would
# let the container write as the builder UID. Only Darwin falls back to
# writability, because Colima and Docker Desktop present every mount as writable.
# Every branch hands the remaining arguments to the real entrypoint unchanged:
# tests/cell-request-shape.sh depends on init-workspace.sh ending with "$@"
# (the test passes its command through the container arguments).
# No secret is placed on an argument list: the environment and the argument
# array reach the root stage through a mode-0600 file in /dev/shm, which the
# root stage reads and unlinks first.

set -eu

SELF=/usr/local/bin/claude-env-entrypoint

# say <message>: a branch announcement on stdout, so the session log shows
# which decision the entrypoint took.
say() {
    echo "claude-env-entrypoint: $*"
}

# stop <message>: prints the message on stderr and ends the container with
# status 1; every refusal in this script goes through it.
stop() {
    echo "claude-env-entrypoint: $*" >&2
    exit 1
}

# valid_id <value>: decimal 1..4294967294 without leading zeros. The length
# guard comes before the arithmetic so a huge value never reaches [ -le ].
valid_id() {
    case "$1" in
        ''|*[!0-9]*|0*) return 1 ;;
    esac
    [ "${#1}" -le 10 ] && [ "$1" -ge 1 ] && [ "$1" -le 4294967294 ]
}

# hop <mode> <new-uid> <new-gid> <real-entrypoint> [args...]: becomes the root
# stage through sudo. sudo -n true comes first so a missing or password-asking
# sudo stops here before any file holding the environment exists. The file is
# written with umask 077 by export -p instead of sudo -E, which drops LD_*,
# PYTHONPATH and BASH_FUNC_*, replaces PATH and adds USER, LOGNAME and SUDO_*;
# the root stage must see the caller's exact environment. The argument array is saved printf %q-quoted so it
# survives the trip unchanged. exec keeps sudo as the parent of the whole
# session, relaying signals (terminal resize and Ctrl-C are manual checks).
hop() {
    local mode="$1" uid="$2" gid="$3" f
    shift 3
    if ! sudo -n true 2>/dev/null; then
        stop "sudo is unavailable; cannot $mode"
    fi
    umask 077
    f=$(mktemp /dev/shm/claude-env-hop.XXXXXX)
    {
        export -p
        printf 'CLAUDE_ENV_ARGV=('
        printf '%q ' "$@"
        printf ')\n'
    } > "$f"
    exec sudo -n "$SELF" --stage2 "$mode" "$(id -u)" "$uid" "$gid" "$f"
}

# stage1 <real-entrypoint> [args...]: the decision above.
stage1() {
    local v have_vars=false my_uid uid gid
    for v in CLAUDE_ENV_HOST_UID CLAUDE_ENV_HOST_GID CLAUDE_ENV_HOST_OS CLAUDE_ENV_DAEMON_ROOTLESS; do
        if [ -n "${!v:-}" ]; then
            have_vars=true
        fi
    done
    my_uid=$(id -u)
    if [ "$have_vars" = false ]; then
        if [ -w /workspace ]; then
            say "unchanged (no launch.sh variables)"
            final_checks
            exec "$@"
        fi
        stop "start this image with ./launch.sh; /workspace is not writable for uid $my_uid"
    fi
    uid="${CLAUDE_ENV_HOST_UID:-}"
    gid="${CLAUDE_ENV_HOST_GID:-}"
    if [ "${CLAUDE_ENV_DAEMON_ROOTLESS:-}" = true ]; then
        # A rootless daemon makes the container user container root, and
        # dockerd-rootless.sh cannot run as root, so image-dev and java-docker
        # (whose real entrypoint is start-dockerd.sh) cannot work here.
        case "${1##*/}" in
            start-dockerd.sh)
                stop "image-dev and java-docker need a rootful Docker daemon"
                ;;
        esac
        hop root 0 0 "$@"
    fi
    if valid_id "$uid" && [ "$uid" = "$my_uid" ]; then
        say "unchanged (uid $my_uid)"
        final_checks
        exec "$@"
    fi
    if [ "${CLAUDE_ENV_HOST_OS:-}" = Darwin ] && [ -w /workspace ] && [ -w /home/codeuser/.serena ]; then
        say "unchanged (uid $my_uid, writable mounts)"
        final_checks
        exec "$@"
    fi
    if ! valid_id "$uid" || ! valid_id "$gid"; then
        stop "host uid ${uid:-unset} (gid ${gid:-unset}) cannot be mapped; root mode is only used on a rootless daemon"
    fi
    hop remap "$uid" "$gid" "$@"
}

# Stage 2 runs as root: --stage2 <mode> <old-uid> <new-uid> <new-gid> <env-file>.
# The IDs are not secret; stage 1 validated them and they are validated again
# here, because this entry is reachable by anyone who may use sudo.

# remap_account <old-uid> <uid> <gid>: gives codeuser the host user's IDs.
# /etc/passwd is edited directly, not with usermod -u: usermod re-owns
# everything under home, bind mounts included, and sudo then fails for the
# still-running old UID. The GID is used by number when a group has it
# (nothing in the repo compares groups by name); otherwise codeuser's own group
# moves to it. The edit goes through cat so /etc/passwd keeps its inode and mode.
remap_account() {
    local uid="$2" gid="$3" owner tmp
    owner=$(getent passwd "$uid" | cut -d: -f1)
    if [ -n "$owner" ] && [ "$owner" != codeuser ]; then
        stop "uid $uid already belongs to the account $owner in this image; cannot remap codeuser onto it"
    fi
    if ! getent group "$gid" >/dev/null; then
        groupmod -g "$gid" codeuser
    fi
    tmp=$(mktemp /dev/shm/claude-env-passwd.XXXXXX)
    awk -F: -v OFS=: -v u="$uid" -v g="$gid" '$1 == "codeuser" { $3 = u; $4 = g } { print }' /etc/passwd > "$tmp"
    cat "$tmp" > /etc/passwd
    rm -f "$tmp"
    if [ "$(getent passwd codeuser | cut -d: -f3)" != "$uid" ]; then
        stop "could not rewrite the codeuser entry in /etc/passwd"
    fi
}

# mount_prune_args: fills PRUNE_ARGS with find tests naming every mount target
# except / from /proc/self/mountinfo. find -xdev alone still visits the mount
# points and would re-own host paths bind-mounted into the container, so every
# target is pruned. Field 5 carries octal escapes (\040 space, \011 tab, \012
# newline, \134 backslash), decoded with printf %b; the glob characters * ? [
# and backslash are escaped for find -path. An empty list is an error: the scan
# would then run unpruned.
mount_prune_args() {
    local target decoded
    PRUNE_ARGS=()
    while IFS= read -r target; do
        decoded=$(printf '%b' "$target")
        if [ "$decoded" = / ]; then
            continue
        fi
        decoded=$(printf '%s' "$decoded" | sed 's/[][*?\\]/\\&/g')
        if [ "${#PRUNE_ARGS[@]}" -gt 0 ]; then
            PRUNE_ARGS+=(-o)
        fi
        PRUNE_ARGS+=(-path "$decoded")
    done < <(awk '{ print $5 }' /proc/self/mountinfo)
    if [ "${#PRUNE_ARGS[@]}" -eq 0 ]; then
        stop "no mount targets found; refusing to scan"
    fi
}

# chown_tty_devices <uid> <gid>: the terminal behind fds 0-2 belongs to the old
# UID after the remap (sudo is configured with !use_pty, so it is the original
# pty). Each device once; a failure only costs the terminal, so errors are ignored.
chown_tty_devices() {
    local n dev seen=" "
    for n in 0 1 2; do
        if [ -t "$n" ]; then
            dev=$(readlink "/proc/self/fd/$n" 2>/dev/null || true)
            case "$seen" in
                *" $dev "*) ;;
                *)
                    seen="$seen$dev "
                    chown "$1:$2" "$dev" 2>/dev/null || true
                    ;;
            esac
        fi
    done
}

# remap_files <old-uid> <uid> <gid>: re-owns what the old UID owns outside every
# mount. Zero files means the image layout is not what the build produced, and
# is an error; a chown failure on some file only warns.
remap_files() {
    local old="$1" uid="$2" gid="$3" list count
    mount_prune_args
    # The scan writes a list file that xargs then reads: the count tested for
    # zero and the chown see the same entries, and the list sits in /dev/shm,
    # not in the layer being re-owned.
    list=$(mktemp /dev/shm/claude-env-list.XXXXXX)
    find / -xdev \( "${PRUNE_ARGS[@]}" \) -prune -o -uid "$old" -print0 > "$list"
    count=$(tr -cd '\0' < "$list" | wc -c)
    if [ "$count" -eq 0 ]; then
        rm -f "$list"
        stop "no files owned by uid $old; image layout unexpected"
    fi
    if ! xargs -0 chown -h "$uid:$gid" < "$list"; then
        echo "claude-env-entrypoint: warning: chown failed for some files owned by uid $old" >&2
    fi
    rm -f "$list"
    FILE_COUNT="$count"
}

# do_remap <old-uid> <uid> <gid>: the remap mode work: account, files, terminal
# devices, and one timing line.
do_remap() {
    local old="$1" uid="$2" gid="$3" start end
    if ! valid_id "$old" || ! valid_id "$uid" || ! valid_id "$gid"; then
        stop "invalid ids for the remap"
    fi
    start=$(date +%s.%N)
    remap_account "$old" "$uid" "$gid"
    remap_files "$old" "$uid" "$gid"
    chown_tty_devices "$uid" "$gid"
    end=$(date +%s.%N)
    say "remap $old -> $uid:$gid, $FILE_COUNT files, $(awk -v a="$start" -v b="$end" 'BEGIN { printf "%.1f", b - a }')s"
}

# load_root_env: fills S2_ROOT_ENV with the NAME=VALUE lines of root-mode.env.
load_root_env() {
    local line
    S2_ROOT_ENV=()
    [ -f /usr/local/share/claude-env/root-mode.env ] || return 0
    while IFS= read -r line || [ -n "$line" ]; do
        if [[ "$line" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
            S2_ROOT_ENV+=("$line")
        fi
    done < /usr/local/share/claude-env/root-mode.env
}

# stage2_prepare <mode> <old-uid> <new-uid> <new-gid> <env-file>: sets S2_MODE,
# S2_GID, S2_SAVED (the caller's `export -p` text and CLAUDE_ENV_ARGV) and
# S2_ROOT_ENV (root mode: the NAME=VALUE lines of root-mode.env). The file is
# read into a variable and unlinked before any other work, so a failure later
# leaves no environment on disk.
stage2_prepare() {
    local mode="$1" old="$2" uid="$3" gid="$4" file="$5"
    if ! S2_SAVED=$(cat "$file"); then
        rm -f "$file"
        stop "cannot read the saved environment"
    fi
    rm -f "$file"
    S2_MODE="$mode"
    S2_GID="$gid"
    S2_ROOT_ENV=()
    case "$mode" in
        remap)
            do_remap "$old" "$uid" "$gid"
            ;;
        root)
            load_root_env
            say "root mode (rootless daemon)"
            ;;
        *)
            stop "unknown mode '$mode'"
            ;;
    esac
}

# stage2_exec: after the saved environment is restored (the eval in the
# dispatch), sets the identity variables for codeuser,
# re-applies root-mode.env (so the caller's values cannot shadow it) and hands
# over: setpriv drops to codeuser with its supplementary groups for a remap;
# root mode stays root. Both end in --final as the final user.
stage2_exec() {
    local line
    export USER=codeuser LOGNAME=codeuser HOME=/home/codeuser SHELL=/bin/bash
    if [ "$S2_MODE" = root ]; then
        for line in ${S2_ROOT_ENV[@]+"${S2_ROOT_ENV[@]}"}; do
            export "${line?}"
        done
        exec "$SELF" --final "${CLAUDE_ENV_ARGV[@]}"
    fi
    exec setpriv --reuid codeuser --regid "$S2_GID" --init-groups "$SELF" --final "${CLAUDE_ENV_ARGV[@]}"
}

# not_shared_message: why the nonce is missing on macOS, by runtime. Colima
# shares only $HOME by default, and a mounts: list in colima.yaml replaces that
# default; a project path outside the shares is a silent empty directory, which
# the nonce check exists to catch.
not_shared_message() {
    case "${CLAUDE_ENV_HOST_RUNTIME:-}" in
        colima)
            echo "the project is not shared into the Colima VM: Colima shares only \$HOME by default; a mounts: list in colima.yaml replaces that default and must also name \$HOME"
            ;;
        docker-desktop)
            echo "the project path is not shared: add it under Settings > Resources > File sharing"
            ;;
        *)
            echo "the project path is not shared with the Docker VM; check the runtime's file sharing settings"
            ;;
    esac
}

# final_checks: runs as the final user in every branch, just before the real
# entrypoint.
# - The state folder (/workspace/.<harness>project) must be writable: it keeps
#   its first owner, so a second user launching the same project would fail
#   obscurely later. Naming the owner here gives a clear failure. A project
#   shared between users is not supported.
# - On macOS the launch nonce launch.sh wrote into the state folder must match
#   the one passed in the environment; a mismatch or a missing file means the
#   mount shows an empty or foreign directory. Not checked on Linux, where a
#   shared state folder may be unwritable for the caller.
# CLAUDE_ENV_LAUNCH_NONCE is unset afterwards so the agent session does not
# inherit it.
final_checks() {
    local state="/workspace/.${HARNESS:-claude}project" nonce=""
    if [ -d "$state" ] && [ ! -w "$state" ]; then
        stop "the state folder $state belongs to uid $(stat -c %u "$state"); each user needs their own (a project shared between users is not supported)"
    fi
    if [ "${CLAUDE_ENV_HOST_OS:-}" = Darwin ]; then
        if [ -f "$state/.launch-nonce" ]; then
            nonce=$(cat "$state/.launch-nonce")
        fi
        if [ -z "$nonce" ] || [ "$nonce" != "${CLAUDE_ENV_LAUNCH_NONCE:-}" ]; then
            stop "$(not_shared_message)"
        fi
    fi
    unset CLAUDE_ENV_LAUNCH_NONCE
}

# Dispatch: --stage2 runs as root and ends in --final as the final user; a
# plain call is stage 1. The eval of the saved environment sits here, at the
# top level of the script, because `declare -x` lines evaluated inside a
# function would only create locals.
case "${1:-}" in
    --stage2)
        shift
        stage2_prepare "$@"
        # sudo's sanitized environment (LANG, MAIL, TERM, SUDO_*, its PATH) is
        # dropped first, so the session sees exactly what the caller exported.
        for S2_VAR in $(compgen -e); do
            unset "$S2_VAR" 2>/dev/null || true
        done
        unset S2_VAR
        eval "$S2_SAVED"
        stage2_exec
        ;;
    --final)
        shift
        final_checks
        exec "$@"
        ;;
    '')
        stop "usage: claude-env-entrypoint <real-entrypoint> [args...]"
        ;;
    *)
        stage1 "$@"
        ;;
esac
