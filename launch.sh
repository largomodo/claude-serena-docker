#!/bin/bash
# Container launch script for all claude-env variants.
# Usage: ./launch.sh [--harness <name>] [--provider <name>] [--raw-io] [--kmod] [--pci-device <bdf>] [--usb-disk <vid:pid>] <variant> <host_path> [image_tag]
#   variant:   java | c | c-pico | c-kmod | x86 | snes | 68k | image-dev | java-docker | java-angular | gowin | kicad | arduino | android | fnirsi1013d
#   host_path: host directory mounted to /workspace in the container
#   image_tag: image tag (default: latest)
#   --harness <name>: agent harness (default: claude); selects the image family <name>-env-<variant> and the
#              state folder .<name>project; command-line only, like --raw-io
#   --provider <name>: model provider the session talks to (harness/<name>/providers/<provider>.sh); default per
#              harness, required for harnesses without one; command-line only, like --harness, because it
#              decides which company receives the session's content
#   --raw-io:  adds CAP_SYS_RAWIO for direct port I/O (e.g. a parallel port); off by default
#              accepted in any position; `--` ends options. Command-line only: .env is sourced, so an env switch could stay on unnoticed
#   --pci-device <bdf>: c-kmod only; passes the V4L2 and ALSA nodes of that one PCI device (e.g. 0000:01:00.0)
#   --kmod:    c-kmod only; adds CAP_SYS_MODULE and CAP_SYSLOG and a writable /sys/module so modules can be
#              loaded into the HOST kernel (root-equivalent on the host); off by default, command-line only
#   --usb-disk <vid:pid>: fnirsi1013d only; passes the one USB mass-storage disk with that USB ID (e.g. 0483:5720) as
#              /dev/usbdisk, read/write; refuses to launch while the host has it mounted or otherwise in use
#   android: devices are reached only through the host's adb server (no device passthrough)

set -e

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)

TAG="latest"

# Version of the contract between the host and container halves of the provider
# files. Raise it whenever either half of any provider file changes in a way the
# other cannot tolerate. It must equal the claude-env.provider-api LABEL in
# every harness Dockerfile; check_image_provider_api compares the two.
PROVIDER_API=1

# usage() is the single exit path for every misuse branch (too few arguments,
# unknown option, unknown variant or harness) and for -h/--help; exiting 1 keeps
# the exit status stable. It sits above the .env handling because the harness
# pre-scan below can already reject. The usage line is hand-copied in four
# places that change together: the launch.sh header, usage() below, README.md
# and CLAUDE.md. The variant list is a hand-maintained copy of the
# docker-compose.yml service names (also hand-listed in CLAUDE.md and
# README.md); generating it from the compose file is deferred (issue-5). The
# option lines for --harness, --provider, --kmod, --pci-device and --usb-disk change with the same four
# places. The harness list and the provider lines are generated from harness/*/, not copied.
usage() {
    local d h p names="" plist default note
    for d in "$SCRIPT_DIR"/harness/*/host.sh; do
        [ -f "$d" ] || continue
        d="${d%/host.sh}"
        names="$names ${d##*/}"
    done
    echo "Usage: $0 [--harness <name>] [--provider <name>] [--raw-io] [--kmod] [--pci-device <bdf>] [--usb-disk <vid:pid>] <variant> <host_path> [image_tag]" >&2
    echo "  harness:   One of:${names:- (none found)} (default: claude); command-line only" >&2
    echo "  --provider <name>: model provider; command-line only; per harness:" >&2
    for d in "$SCRIPT_DIR"/harness/*/host.sh; do
        [ -f "$d" ] || continue
        h="${d%/host.sh}"
        h="${h##*/}"
        plist=""
        for p in "$SCRIPT_DIR/harness/$h/providers/"*.sh; do
            [ -f "$p" ] || continue
            p="${p##*/}"
            p="${p%.sh}"
            if [[ "$p" =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
                plist="$plist $p"
            fi
        done
        # A subshell keeps the sourced host.sh from replacing the real hooks.
        # shellcheck source=/dev/null
        default=$( . "$d" >/dev/null 2>&1; if declare -F harness_host_default_provider >/dev/null; then harness_host_default_provider; fi ) || default=""
        if [ -n "$default" ]; then
            note="(default: $default)"
        else
            note="(--provider required)"
        fi
        echo "      $h:${plist:- (none)} $note" >&2
    done
    echo "  variant:   One of: java, c, c-pico, c-kmod, x86, snes, 68k, image-dev, java-docker, java-angular, gowin, kicad, arduino, android, fnirsi1013d" >&2
    echo "  host_path: Path on host to mount to /workspace in container" >&2
    echo "  image_tag: Optional image tag (default: latest)" >&2
    echo "  --raw-io:  Grant CAP_SYS_RAWIO (direct port I/O, e.g. a parallel port); off by default" >&2
    echo "  --pci-device <bdf>: c-kmod only: pass the V4L2/ALSA nodes of one PCI device (e.g. 0000:01:00.0)" >&2
    echo "  --usb-disk <vid:pid>: fnirsi1013d only: pass one USB disk, found by USB ID (e.g. 0483:5720), as /dev/usbdisk (raw read/write)" >&2
    echo "  --kmod:    c-kmod only: allow loading modules into the HOST kernel (root-equivalent); off by default" >&2
    exit 1
}

# early_option_value <seen-var> <option> "$@": the shared part of the --harness
# and --provider branches of scan_early_options. Refuses a repeated option
# (setting the caller's seen variable on first use), then stores the value of
# `--<option> <value>` or `--<option>=<value>` in EARLY_VALUE and the number of
# extra arguments the caller must shift in EARLY_SHIFT (1 or 0).
early_option_value() {
    local -n seen_ref="$1"
    local opt="$2"
    shift 2
    if [ "$seen_ref" = true ]; then
        echo "Error: --$opt given more than once" >&2
        usage
    fi
    seen_ref=true
    if [ "$1" = "--$opt" ]; then
        if [ $# -lt 2 ]; then
            echo "Error: --$opt needs a name" >&2
            usage
        fi
        EARLY_VALUE="$2"
        EARLY_SHIFT=1
    else
        EARLY_VALUE="${1#--"$opt"=}"
        EARLY_SHIFT=0
    fi
}

# scan_early_options "$@": reads --harness and --provider from the arguments
# and stores the validated names in HARNESS_NAME (default claude) and
# PROVIDER_ARG (empty when absent). Both must be known before .env is read,
# because the provider's source names decide which variables .env may not
# override, but every other switch is initialised after .env so .env cannot
# turn them on. -h and --help leave through usage() here so help works with a
# broken .env. Each option may appear once. The scan stops at `--`, skips the
# value of --pci-device and --usb-disk (a value that looks like --harness is
# that option's business), and never shifts the real arguments.
scan_early_options() {
    # shellcheck disable=SC2034 # set through the early_option_value nameref
    local harness_seen=false provider_seen=false
    HARNESS_NAME="claude"
    PROVIDER_ARG=""
    while [ $# -gt 0 ]; do
        case "$1" in
            --)
                break
                ;;
            -h|--help)
                usage
                ;;
            --pci-device|--usb-disk)
                if [ $# -ge 2 ]; then
                    shift
                fi
                ;;
            --harness|--harness=*)
                early_option_value harness_seen harness "$@"
                shift "$EARLY_SHIFT"
                if ! [[ "$EARLY_VALUE" =~ ^[a-z0-9][a-z0-9-]*$ ]] || [ ! -f "$SCRIPT_DIR/harness/$EARLY_VALUE/host.sh" ]; then
                    echo "Error: unknown harness '$EARLY_VALUE'" >&2
                    usage
                fi
                HARNESS_NAME="$EARLY_VALUE"
                ;;
            --provider|--provider=*)
                early_option_value provider_seen provider "$@"
                shift "$EARLY_SHIFT"
                if ! [[ "$EARLY_VALUE" =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
                    echo "Error: --provider needs a name" >&2
                    usage
                fi
                PROVIDER_ARG="$EARLY_VALUE"
                ;;
        esac
        shift
    done
}

# resolve_provider: sets PROVIDER and PROVIDER_EXPLICIT from PROVIDER_ARG, else
# the harness's default (harness_host_default_provider, optional), else
# refuses: a harness without a default must never start unrouted. The name is
# the file name under harness/<harness>/providers/, so no table maps names.
resolve_provider() {
    PROVIDER_EXPLICIT=false
    if [ -n "$PROVIDER_ARG" ]; then
        PROVIDER="$PROVIDER_ARG"
        PROVIDER_EXPLICIT=true
    elif declare -F harness_host_default_provider >/dev/null; then
        PROVIDER=$(harness_host_default_provider)
    else
        echo "Error: --provider is required for harness '$HARNESS'" >&2
        usage
    fi
    if [ ! -f "$SCRIPT_DIR/harness/$HARNESS/providers/$PROVIDER.sh" ]; then
        echo "Error: unknown provider '$PROVIDER' for harness '$HARNESS'" >&2
        usage
    fi
}

# load_provider: the provider file defines up to three optional functions;
# unsetting them first keeps a previously sourced provider's definitions from
# surviving into this one.
load_provider() {
    unset -f provider_host_source_names provider_host_setup provider_container_provision
    # shellcheck source=/dev/null
    . "$SCRIPT_DIR/harness/$HARNESS/providers/$PROVIDER.sh"
}

# Helpers for provider_host_setup. Provider files are sourced into this script,
# so these two are part of the provider contract. Both exit 1 on failure and
# never print a value, only the variable name and the rule: the gateway URL
# is private and must not reach any script output.

# provider_require_vars <NAME>...: the first name with an empty value fails.
provider_require_vars() {
    local name
    for name in "$@"; do
        if [ -z "${!name:-}" ]; then
            echo "Error: $name is empty; set it in .env next to launch.sh or export it (provider $PROVIDER)" >&2
            exit 1
        fi
    done
    return 0
}

# provider_check_root_url <NAME>: each harness appends its own suffix (none for
# Anthropic Messages, /v1 for the OpenAI routes), so the value is the bare root.
provider_check_root_url() {
    local name="$1" value="${!1:-}"
    if [[ "$value" != http://* && "$value" != https://* ]] || [[ "$value" == */ ]] || [[ "$value" == */v1 ]]; then
        echo "Error: $name must be the gateway root URL without a trailing slash or /v1" >&2
        exit 1
    fi
    return 0
}

scan_early_options "$@"
HARNESS="$HARNESS_NAME"
# host.sh defines functions only; it is sourced before .env because the
# provider choice depends on its default hook.
# shellcheck source=harness/claude/host.sh
. "$SCRIPT_DIR/harness/$HARNESS/host.sh"
resolve_provider
load_provider

# Shell-exported values take precedence over .env values for every variable the
# provider reads (its key, URL and model variables): snapshot the non-empty
# shell values, source .env, restore them. SNAPSHOT_NAMES only decides which
# values are protected; FORWARD_NAMES, filled by provider_host_setup, decides
# what reaches the container.
SNAPSHOT_NAMES=()
if declare -F provider_host_source_names >/dev/null; then
    while IFS= read -r _name; do
        if [ -n "$_name" ]; then
            SNAPSHOT_NAMES+=("$_name")
        fi
    done < <(provider_host_source_names)
fi
unset _name
declare -A _SHELL_VALUES=()
for _name in "${SNAPSHOT_NAMES[@]}"; do
    if [ -n "${!_name:-}" ]; then
        _SHELL_VALUES[$_name]="${!_name}"
    fi
done
if [ -f "$SCRIPT_DIR/.env" ]; then
    # shellcheck source=/dev/null
    . "$SCRIPT_DIR/.env"
fi
for _name in "${!_SHELL_VALUES[@]}"; do
    printf -v "$_name" '%s' "${_SHELL_VALUES[$_name]}"
done
unset _name _SHELL_VALUES
# .env is bash: it may define functions, arrays and HARNESS, PROVIDER or
# PROVIDER_ARG lines. Only the command line and the repository files choose
# routing, so every hook is dropped and re-derived from them. This guards data
# only: .env is sourced code of the user's own, and a function it defines
# under the name of a launch.sh helper is not defended against.
unset -f harness_host_default_provider harness_host_prepare harness_host_args \
    provider_host_source_names provider_host_setup provider_container_provision
scan_early_options "$@"
HARNESS="$HARNESS_NAME"
# shellcheck source=harness/claude/host.sh
. "$SCRIPT_DIR/harness/$HARNESS/host.sh"
resolve_provider
load_provider
FORWARD_NAMES=()

# set_pci_device <value>: validates the --pci-device value and stores it in
# PCI_DEVICE; every misuse prints its own message and leaves through usage().
# Exactly one device per launch: kmod-nodes in the container treats every
# capture node it finds as belonging to this device. A malformed address and
# an address with no sysfs entry are hard errors (typos); the sysfs lookup is
# local, like every other host probe behind these two options.
set_pci_device() {
    local value="${1,,}"
    if [ -z "$value" ]; then
        echo "Error: --pci-device needs a PCI address (e.g. 0000:01:00.0)" >&2
        usage
    fi
    case "$value" in
        -*)
            echo "Error: --pci-device needs a PCI address, got option '$value'" >&2
            usage
            ;;
    esac
    if ! [[ $value =~ ^[0-9a-f]{4}:[0-9a-f]{2}:[0-9a-f]{2}\.[0-7]$ ]]; then
        echo "Error: '$value' is not a PCI address (domain:bus:slot.function, e.g. 0000:01:00.0)" >&2
        usage
    fi
    if [ -n "$PCI_DEVICE" ]; then
        echo "Error: --pci-device given more than once; one device per launch" >&2
        usage
    fi
    if [ ! -d "/sys/bus/pci/devices/$value" ]; then
        echo "Error: no PCI device $value on this host (see lspci -D)" >&2
        usage
    fi
    PCI_DEVICE="$value"
}

# set_usb_disk <value>: validates the --usb-disk value and stores it in
# USB_DISK. Only the shape is checked here; whether such a disk is plugged in
# is enable_usb_disk's business, after the variant is known. One ID per launch:
# the container sees exactly one disk, under one fixed name.
set_usb_disk() {
    local value="${1,,}"
    if ! [[ $value =~ ^[0-9a-f]{4}:[0-9a-f]{4}$ ]]; then
        echo "Error: --usb-disk needs a USB ID (vendor:product in hex, e.g. 0483:5720), got '$1'" >&2
        usage
    fi
    if [ -n "$USB_DISK" ]; then
        echo "Error: --usb-disk given more than once; one disk per launch" >&2
        usage
    fi
    USB_DISK="$value"
}

# guard_last_provider: a launch without --provider must not move a project away
# from the provider it last used, because the default would silently send the
# session's content to another company. The marker is written by
# init-workspace.sh. Read-only.
guard_last_provider() {
    local marker="$PERSIST_DIR/.claude-env-provider" last=""
    if [ "$PROVIDER_EXPLICIT" = true ] || [ ! -f "$marker" ]; then
        return 0
    fi
    if ! last=$(head -n 1 "$marker"); then
        echo "Error: cannot read $marker; pass --provider explicitly" >&2
        exit 1
    fi
    if ! [[ "$last" =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
        echo "Error: $marker does not hold a provider name; pass --provider explicitly" >&2
        exit 1
    fi
    if [ "$last" != "$PROVIDER" ]; then
        echo "Error: this project last used '$last'; pass --provider explicitly" >&2
        exit 1
    fi
    return 0
}

# check_image_provider_api: the image's label must carry PROVIDER_API. An image
# without the label predates providers and ignores CLAUDE_ENV_PROVIDER, which
# is harmless only when the provider is the harness default. A failing inspect
# (image not built) is left for docker run to report. Read-only.
check_image_provider_api() {
    local label default=""
    if ! label=$(docker image inspect --format '{{with .Config.Labels}}{{index . "claude-env.provider-api"}}{{end}}' "$IMAGE_NAME:$TAG" 2>/dev/null); then
        return 0
    fi
    if [ "$label" = "$PROVIDER_API" ]; then
        return 0
    fi
    if [ -z "$label" ] && declare -F harness_host_default_provider >/dev/null; then
        default=$(harness_host_default_provider)
    fi
    if [ -z "$label" ] && [ "$PROVIDER" = "$default" ]; then
        return 0
    fi
    echo "Error: image ${IMAGE_NAME}:${TAG} does not support provider '$PROVIDER' (provider-api label '${label:-missing}', launch.sh needs $PROVIDER_API); rebuild with ./build.sh --harness $HARNESS $TAG $VARIANT" >&2
    exit 1
}

# Options may appear anywhere on the command line; positionals keep their
# order. `--` ends option parsing so a host path beginning with - stays
# expressible.
RAW_IO=false
KMOD=false
PCI_DEVICE=""
USB_DISK=""
POSITIONAL=()
while [ $# -gt 0 ]; do
    case "$1" in
        --raw-io)
            RAW_IO=true
            ;;
        --kmod)
            KMOD=true
            ;;
        # The two-argument form consumes its value here; the loop's trailing
        # shift then drops the option itself. The count is checked first
        # because a failing shift would end the script silently under set -e.
        --pci-device)
            if [ $# -lt 2 ]; then
                echo "Error: --pci-device needs a PCI address (e.g. 0000:01:00.0)" >&2
                usage
            fi
            set_pci_device "$2"
            shift
            ;;
        --pci-device=*)
            set_pci_device "${1#--pci-device=}"
            ;;
        --usb-disk)
            if [ $# -lt 2 ]; then
                echo "Error: --usb-disk needs a USB ID (e.g. 0483:5720)" >&2
                usage
            fi
            set_usb_disk "$2"
            shift
            ;;
        --usb-disk=*)
            set_usb_disk "${1#--usb-disk=}"
            ;;
        # Validated and consumed by scan_early_options; the value is skipped here.
        --harness|--provider)
            shift
            ;;
        --harness=*|--provider=*)
            ;;
        --)
            shift
            POSITIONAL+=("$@")
            break
            ;;
        -*)
            echo "Error: unknown option '$1'" >&2
            usage
            ;;
        *)
            POSITIONAL+=("$1")
            ;;
    esac
    shift
done
set -- "${POSITIONAL[@]}"

if [ $# -lt 2 ]; then
    usage
fi

VARIANT="$1"
HOST_PATH="$2"

if [ $# -eq 3 ]; then
    TAG="$3"
fi

IMAGE_NAME="${HARNESS}-env-${VARIANT}"

if [ ! -d "$HOST_PATH" ]; then
    echo "Error: Directory '$HOST_PATH' does not exist"
    exit 1
fi

ABSOLUTE_PATH=$(cd "$HOST_PATH" && pwd)
PROJECT_NAME=$(basename "$ABSOLUTE_PATH")

PERSIST_DIR="$ABSOLUTE_PATH/.${HARNESS}project"

# Everything up to the first mkdir is read-only: a refusal here leaves the
# project directory untouched. provider_host_setup validates, assigns every
# variable it forwards and appends to FORWARD_NAMES and PROVIDER_ARGS.
guard_last_provider
PROVIDER_ARGS=()
if declare -F provider_host_setup >/dev/null; then
    provider_host_setup
fi
check_image_provider_api

mkdir -p "$PERSIST_DIR/.serena"
touch "$PERSIST_DIR/.bash_history"
harness_host_prepare

# Variant-specific host directory setup
VARIANT_MOUNTS=()
DEVICE_ARGS=()
SECURITY_ARGS=()
PORT_ARGS=()
# NETWORK_ARGS holds host-name mappings and network-related env for the
# container; the docker run line expands it for every variant.
NETWORK_ARGS=()
# DEVICE_ARGS holds device nodes, bus mounts and cgroup rules for USB and serial
# hardware; the docker run line expands it for every variant.

# Capability functions: each variant arm below is a list of calls to these.
# They append to the arrays above, which the docker run line expands.
# One function per capability defines each mount, device set and privilege set
# once. enable_serial_devices maps a major number to its /dev glob (166 to
# ttyACM*, 188 to ttyUSB*), so a variant scans only its own device nodes.
# docker run treats option order as a set, so interleaving mount, device and
# security options across arms is behavior-neutral.

# ~/.m2 holds resolved Maven artifacts; persisting it avoids re-downloading
# dependencies on every container start.
enable_maven_cache() {
    mkdir -p "$PERSIST_DIR/.m2"
    VARIANT_MOUNTS+=(-v "$PERSIST_DIR/.m2:/home/codeuser/.m2")
}

# ~/.npm is a pure redownload cache -- persisting it makes every npm ci
# after the first fast and network-independent, mirroring .m2.
enable_npm_cache() {
    mkdir -p "$PERSIST_DIR/.npm"
    VARIANT_MOUNTS+=(-v "$PERSIST_DIR/.npm:/home/codeuser/.npm")
}

# ~/Arduino holds `arduino-cli lib install` output and persists like
# .m2/.npm.
enable_arduino_sketchbook() {
    mkdir -p "$PERSIST_DIR/Arduino"
    VARIANT_MOUNTS+=(-v "$PERSIST_DIR/Arduino:/home/codeuser/Arduino")
}

# blutter builds a multi-GB Dart SDK per target Dart version; persisting its
# cache like .m2/.npm keeps --rm launches from rebuilding it.
# The directory is created on the host first so docker does not create it
# root-owned.
enable_blutter_cache() {
    mkdir -p "$PERSIST_DIR/blutter"
    VARIANT_MOUNTS+=(-v "$PERSIST_DIR/blutter:/home/codeuser/.cache/blutter")
}

# Models fetched by kicad-3dmodels persist so a --rm relaunch does not repeat the
# 361 MB download; they are not baked because the full package is 4.77 GB.
# The directory is created on the host first so docker does not create it
# root-owned.
enable_kicad_3dmodels() {
    mkdir -p "$PERSIST_DIR/kicad-3dmodels"
    VARIANT_MOUNTS+=(-v "$PERSIST_DIR/kicad-3dmodels:/usr/share/kicad/3dmodels")
}

# The JLCPCB parts database (download about 436 MB) persists per project and
# survives a --rm relaunch, like .m2: it is never baked because a copy frozen
# at build time would present old stock as live.
# The directory is created on the host first so docker does not create it
# root-owned; the target's parent is pre-created as codeuser in Dockerfile.kicad
# so the MCP can write the database.
enable_kicad_mcp_data() {
    mkdir -p "$PERSIST_DIR/kicad-mcp"
    VARIANT_MOUNTS+=(-v "$PERSIST_DIR/kicad-mcp:/home/codeuser/.local/share/kicad-mcp")
}

# Pre-created (unlike image-dev's ephemeral storage) so Testcontainers/Dev Services image pulls
# survive a relaunch, and to avoid a subuid-ownership race where the in-container rootless
# dockerd's first mkdir/chown into the data-root would otherwise be denied.
enable_docker_storage() {
    mkdir -p "$PERSIST_DIR/docker"
    VARIANT_MOUNTS+=(-v "$PERSIST_DIR/docker:/home/codeuser/.local/share/docker")
}

# Rootless Docker-in-Docker privileges, shared by image-dev and java-docker;
# confined to those launches so plain java-variant use stays unprivileged.
# SYS_ADMIN: the inner dockerd creates user and mount namespaces and mounts
#   overlay/proc filesystems, which the default capability set denies.
# seccomp=unconfined: the default profile blocks unshare/mount/setns-class
#   syscalls the inner runtime needs.
# apparmor=unconfined: the default profile denies mount operations inside the
#   container.
# systempaths=unconfined: unmasks /proc paths that the inner runtime must
#   mount a fresh /proc over.
# /dev/fuse: fuse-overlayfs storage driver when kernel overlay is unavailable
#   in a user namespace.
# /dev/net/tun: rootless networking (slirp4netns/pasta) creates a tap device
#   for the inner daemon's containers.
enable_rootless_dind() {
    SECURITY_ARGS+=(--cap-add SYS_ADMIN --security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined --device /dev/fuse --device /dev/net/tun)
}

# publish_ports <port>...: variants expose fixed app (8080) and debug (5005)
# ports; keeping host and container numbers equal lets README instructions
# work unchanged without per-launch port translation.
publish_ports() {
    local port
    for port in "$@"; do
        PORT_ARGS+=(-p "$port:$port")
    done
}

# publish_loopback_ports <port>...: for listeners that only host-local clients
# need (android's mitmdump behind adb reverse). Unlike publish_ports it does
# not bind every host interface, so the service is not reachable from the LAN.
# A device Wi-Fi proxy aimed at the host LAN address cannot reach such a
# port; devices connect through adb reverse.
publish_loopback_ports() {
    local port
    for port in "$@"; do
        PORT_ARGS+=(-p "127.0.0.1:$port:$port")
    done
}

# 189=USB bus devices. /run/udev:ro provides udev events for openFPGALoader.
enable_usb_bus() {
    DEVICE_ARGS+=(-v /dev/bus/usb:/dev/bus/usb -v /run/udev:/run/udev:ro "--device-cgroup-rule=c 189:* rmw")
}

# enable_serial_devices <major>...: 166=ACM serial (/dev/ttyACM*), 188=ttyUSB
# serial (/dev/ttyUSB*). Each existing node is passed through and the cgroup
# rule for the major is added so a device present at start is accessible.
# A board plugged in after this point stays invisible until the next launch:
# device passthrough happens once, at container start.
enable_serial_devices() {
    local major dev
    for major in "$@"; do
        case "$major" in
            166)
                for dev in /dev/ttyACM*; do
                    if [ -e "$dev" ]; then DEVICE_ARGS+=("--device=$dev"); fi
                done
                ;;
            188)
                for dev in /dev/ttyUSB*; do
                    if [ -e "$dev" ]; then DEVICE_ARGS+=("--device=$dev"); fi
                done
                ;;
            *)
                echo "Error: enable_serial_devices: unsupported major '$major'" >&2
                exit 1
                ;;
        esac
        DEVICE_ARGS+=("--device-cgroup-rule=c $major:* rmw")
    done
}

# Host adb server access for the android variant: no devices and no
# capabilities. The container reaches the host's adb server through
# host.docker.internal, which must be mapped explicitly on Linux. The host
# server has to listen on the docker bridge (README android Troubleshooting).
# A server bound with -L tcp:<docker0-ip>:5037 is reachable from every
# container on the default bridge and adb has no client authentication, so
# run it only for dynamic sessions and stop it with `adb kill-server`.
# ADB_HOST_SERVER (shell export or .env) overrides the image default.
# The mapping lives in NETWORK_ARGS because it is neither a device, a
# security option nor a published port, the three things DEVICE_ARGS,
# SECURITY_ARGS and PORT_ARGS are named for. Forwarding ADB_HOST_SERVER lets
# a host whose adb server listens elsewhere override the image default
# without editing this script; unset, the image default applies.
enable_host_adb() {
    NETWORK_ARGS+=(--add-host=host.docker.internal:host-gateway)
    if [ -n "${ADB_HOST_SERVER:-}" ]; then
        NETWORK_ARGS+=(-e "ADB_HOST_SERVER=$ADB_HOST_SERVER")
    fi
}

# Opt-in through --raw-io, for every variant. SYS_RAWIO lets root in the
# container call ioperm/iopl for direct inb/outb port access (e.g. uCON64 on a
# parallel port). Docker's default seccomp profile admits iopl/ioperm once the
# capability is granted, so nothing else is relaxed. The capability lands in
# the bounding set only: codeuser reaches it through sudo, not directly.
# Anything in the container able to sudo, including an agent, can then write
# host I/O ports and hang or compromise the host, which is why no variant arm
# calls this function.
# Available to every variant, c-kmod included; --kmod and --pci-device, by
# contrast, are accepted only with c-kmod. The lockdown and rootless-daemon
# warnings are shared with --kmod (warn_grant_limits).
enable_raw_io() {
    SECURITY_ARGS+=(--cap-add SYS_RAWIO)
    warn_grant_limits --raw-io "raw port I/O will be refused" "grant host port I/O"
}

# warn_grant_limits <flag> <refused-what> <cannot-what>: the two host states
# that make a capability grant ineffective, shared by --raw-io and --kmod.
# Kernel lockdown (Secure Boot) refuses port I/O and unsigned modules to every
# process, and a rootless or userns-remapped daemon cannot confer a capability
# over the host. Both are only warned about, because DOCKER_HOST may name a
# machine other than the one this script inspects.
warn_grant_limits() {
    if [ -r /sys/kernel/security/lockdown ] \
        && ! grep -q '\[none\]' /sys/kernel/security/lockdown; then
        echo "Warning: host kernel lockdown is active ($(cat /sys/kernel/security/lockdown)); $2 despite $1" >&2
    fi
    # No timeout: the docker run that follows talks to the same daemon, so a
    # hung daemon would block that call identically.
    if docker info --format '{{.SecurityOptions}}' 2>/dev/null | grep -Eq 'rootless|userns'; then
        echo "Warning: Docker daemon is rootless or userns-remapped; $1 cannot $3" >&2
    fi
}

# c-kmod: the host's kernel headers, read-only, so an out-of-tree module
# builds against the running kernel without baking one kernel ABI into the
# image. Three paths at most: /lib/modules/<release> (modules.dep for
# modprobe, and the `build` symlink), the directory `build` resolves to, and
# the common header directory that tree's symlinks point into (Debian/Ubuntu
# split linux-headers-<abi>-<flavour> from linux-headers-<abi>; Kbuild is one
# of the symlinks). --mount, not -v: -v creates a missing source on the host
# as root, --mount fails instead. Each path is tested first for the same
# reason, and because readlink -f fails under set -e when a parent is absent.
# uname -r and these paths describe the machine running this script; a remote
# DOCKER_HOST gets a warning in the c-kmod arm and then a mount error.
enable_kernel_headers() {
    local rel moddir build common
    rel=$(uname -r)
    moddir="/lib/modules/$rel"
    if [ ! -e "$moddir/build/Kbuild" ]; then
        echo "Warning: no kernel headers at $moddir/build; install linux-headers-$rel on the host, or in the container: sudo apt-get install linux-headers-$rel" >&2
        return 0
    fi
    VARIANT_MOUNTS+=(--mount "type=bind,src=$moddir,dst=$moddir,readonly")
    build=$(readlink -f "$moddir/build")
    case "$build" in
        "$moddir"/* | "$(readlink -f "$moddir")"/*) ;;
        *) VARIANT_MOUNTS+=(--mount "type=bind,src=$build,dst=$build,readonly") ;;
    esac
    common=$(dirname "$(readlink -f "$build/Kbuild")")
    # Docker rejects a second mount on the same destination.
    case "$common" in
        "$build" | "$build"/*) ;;
        *) VARIANT_MOUNTS+=(--mount "type=bind,src=$common,dst=$common,readonly") ;;
    esac
}

# --pci-device: the character devices of one PCI device, found through its
# sysfs children, so no other capture device (a webcam, the host's sound
# cards) is exposed. No cgroup wildcard here; the nodes are a start-time
# snapshot. A device whose driver is not loaded has no children: that is the
# normal start state for a --kmod session and only worth a warning without it.
enable_pci_device() {
    local pcidev="/sys/bus/pci/devices/$PCI_DEVICE" f name found=false
    for f in "$pcidev"/video4linux/*/dev; do
        name=${f%/dev}
        name=${name##*/}
        if [ -e "$f" ] && [ -e "/dev/$name" ]; then
            DEVICE_ARGS+=("--device=/dev/$name")
            found=true
        fi
    done
    for f in "$pcidev"/sound/card*/*/dev; do
        name=${f%/dev}
        name=${name##*/}
        if [ -e "$f" ] && [ -e "/dev/snd/$name" ]; then
            DEVICE_ARGS+=("--device=/dev/snd/$name")
            found=true
        fi
    done
    if [ "$found" = false ] && [ "$KMOD" = false ]; then
        echo "Warning: PCI device $PCI_DEVICE has no V4L2 or ALSA nodes (driver not loaded?); nothing to pass through" >&2
    fi
}

# usb_ancestor <sysfs-dir>: prints the nearest ancestor that is a USB device
# (it has idVendor), or fails when the path is not behind USB at all.
usb_ancestor() {
    local d="$1"
    while [ "$d" != / ] && [ "$d" != /sys ]; do
        if [ -r "$d/idVendor" ] && [ -r "$d/idProduct" ]; then
            printf '%s\n' "$d"
            return 0
        fi
        d=$(dirname "$d")
    done
    return 1
}

# --usb-disk: the block nodes of the one USB mass-storage device with the
# given vendor:product ID, found through sysfs so the sdX letter never
# matters. The whole disk becomes /dev/usbdisk and partition <n>
# /dev/usbdisk<n>, a fixed name for whatever letter the host assigned.
# Raw read/write on the disk needs no capability: docker --device adds the
# node and a cgroup rule for exactly its major:minor, and codeuser opens it
# through the disk group (the node keeps the host's root:disk 0660; root in
# the container, one passwordless sudo away, opens it regardless).
# The nodes are passed :rw, without docker's default mknod permission: the
# container needs no second node for these numbers.
# No cgroup wildcard: `b 8:*` would let root in the container create a node
# for every SCSI/SATA disk of the host, the system disk included.
# Hard errors, because each one means the container would start without the
# disk or with a disk that is unsafe to write:
#   - no plugged-in disk has that ID (the nodes are a start-time snapshot);
#   - two different USB devices share it (0483:5720 is ST's generic
#     mass-storage ID, so that can happen) -- unplug one;
#   - one device exposes several LUNs (a card reader) and it is not exactly
#     one of them that holds a medium;
#   - the host uses the disk or a partition: mounted, held by a device-mapper
#     or md device (LUKS, LVM), or active swap.
#   - the Docker daemon is rootless or userns-remapped. A raw write underneath
#     corrupts it. The script does not unmount for the user;
#     resources/udev/99-usb-disk-noautomount.rules stops the desktop from
#     mounting the device in the first place.
# The in-use check sees this mount namespace only and cannot hold the state:
# a desktop automounter may still mount a partition after the check, in
# particular when the host's udev re-reads the partition table after a
# whole-disk write (it usually does, once the writer closes the disk). Hence the warning when the udev database carries no automount
# opt-out for the disk.
# The lookups read the machine this script runs on, like --pci-device.
# The nodes stay bound to their device numbers: after a re-plug the kernel
# may hand the same numbers to another disk, so the session must be
# relaunched (said in the summary line and in fnirsi1013d-notes.md).
enable_usb_disk() {
    local want_vid="${USB_DISK%%:*}" want_pid="${USB_DISK##*:}"
    local blk name usbdev disk="" disk_usb="" part devt mnt holder swapdev props busy=false
    local matches=() with_medium=() src partno
    case "${DOCKER_HOST:-unix://}" in
        unix://*) ;;
        *) echo "Warning: DOCKER_HOST is not a local socket; the --usb-disk lookup describes this machine, not the daemon's" >&2 ;;
    esac
    # A rootless or userns-remapped daemon cannot create the renamed node
    # (runc fails the container start) and would map root:disk to nobody.
    if docker info --format '{{.SecurityOptions}}' 2>/dev/null | grep -Eq 'rootless|userns'; then
        echo "Error: --usb-disk needs a rootful Docker daemon; a rootless or userns-remapped daemon cannot pass a host disk" >&2
        exit 1
    fi
    for blk in /sys/block/*; do
        [ -e "$blk/device" ] || continue
        usbdev=$(usb_ancestor "$(readlink -f "$blk/device")") || continue
        if [ "$(cat "$usbdev/idVendor")" != "$want_vid" ] || [ "$(cat "$usbdev/idProduct")" != "$want_pid" ]; then
            continue
        fi
        name=${blk##*/}
        if [ -n "$disk_usb" ] && [ "$usbdev" != "$disk_usb" ]; then
            echo "Error: two USB devices report ID $USB_DISK (${disk_usb##*/} with /dev/${matches[0]}, ${usbdev##*/} with /dev/$name); unplug all but one" >&2
            exit 1
        fi
        disk_usb="$usbdev"
        matches+=("$name")
        if [ "$(cat "$blk/size")" != 0 ]; then
            with_medium+=("$name")
        fi
    done
    if [ "${#matches[@]}" -eq 0 ]; then
        echo "Error: no USB disk with ID $USB_DISK is plugged in (see lsusb and lsblk -o NAME,TRAN,VENDOR,MODEL); connect it before launching" >&2
        exit 1
    fi
    if [ "${#matches[@]}" -eq 1 ]; then
        disk="${matches[0]}"
        if [ "${#with_medium[@]}" -eq 0 ]; then
            echo "Warning: /dev/$disk (USB ID $USB_DISK) reports no medium (size 0); reads and writes will fail until the device presents one" >&2
        fi
    elif [ "${#with_medium[@]}" -eq 1 ]; then
        disk="${with_medium[0]}"
    else
        echo "Error: USB device $USB_DISK exposes ${#matches[@]} disks (${matches[*]}), ${#with_medium[@]} of them with a medium; --usb-disk passes one disk, so exactly one must hold a medium" >&2
        exit 1
    fi
    if [ ! -b "/dev/$disk" ]; then
        echo "Error: /dev/$disk (USB ID $USB_DISK) is not a block device node" >&2
        exit 1
    fi
    if [ "$(cat "/sys/block/$disk/ro" 2>/dev/null)" = 1 ]; then
        echo "Warning: /dev/$disk (USB ID $USB_DISK) is write-protected; the container will be able to read it only" >&2
    fi
    DEVICE_ARGS+=("--device=/dev/$disk:/dev/usbdisk:rw")
    USB_DISK_NODE="/dev/$disk"
    for part in "/sys/block/$disk" "/sys/block/$disk/$disk"*; do
        [ -r "$part/dev" ] || continue
        name=${part##*/}
        devt=$(cat "$part/dev")
        # Mount state by device number, from mountinfo: /proc/mounts names
        # the source by path, which a by-id or by-label mount would hide.
        # Filesystems with an anonymous device number (btrfs, FUSE ones such
        # as ntfs-3g) are caught by the mount source after the " - " instead.
        mnt=$(awk -v d="$devt" '$3 == d { print $5; exit }' /proc/self/mountinfo)
        if [ -z "$mnt" ]; then
            while read -r src _; do
                if [ "$(readlink -f "${src%%|*}" 2>/dev/null)" = "/dev/$name" ]; then
                    mnt="${src#*|}"
                    break
                fi
            done < <(awk '{ for (i = 7; i <= NF; i++) if ($i == "-") { if ($(i + 2) ~ /^\//) print $(i + 2) "|" $5; break } }' /proc/self/mountinfo)
        fi
        if [ -n "$mnt" ]; then
            echo "Error: /dev/$name (USB ID $USB_DISK) is mounted on the host at $mnt; unmount it first: udisksctl unmount -b /dev/$name" >&2
            busy=true
        fi
        # A filesystem on LUKS/LVM/md is mounted under the holder's device
        # number, not this one. Loop devices leave no holder link and are
        # not detected.
        for holder in "$part"/holders/*; do
            [ -e "$holder" ] || continue
            echo "Error: /dev/$name (USB ID $USB_DISK) is in use by /dev/${holder##*/} on the host (LUKS, LVM or md); close that first" >&2
            busy=true
        done
        while read -r swapdev _; do
            if [ "$(readlink -f "$swapdev" 2>/dev/null)" = "/dev/$name" ]; then
                echo "Error: /dev/$name (USB ID $USB_DISK) is active swap on the host; swapoff /dev/$name first" >&2
                busy=true
            fi
        done < <(tail -n +2 /proc/swaps 2>/dev/null)
        if [ "$name" != "$disk" ]; then
            partno=$(cat "$part/partition" 2>/dev/null) || continue
            if [ -b "/dev/$name" ]; then
                DEVICE_ARGS+=("--device=/dev/$name:/dev/usbdisk$partno:rw")
            else
                echo "Warning: partition $name has no /dev node yet; the container will have no /dev/usbdisk$partno" >&2
            fi
        fi
    done
    if [ "$busy" = true ]; then
        echo "  To stop the desktop from mounting it again, install resources/udev/99-usb-disk-noautomount.rules (see resources/udev/README.md)" >&2
        exit 1
    fi
    # Without an automount opt-out the desktop can mount a partition during
    # the session (the host's udev usually re-reads the partition table when
    # a writer closes the whole disk). Skipped silently without udevadm.
    if command -v udevadm >/dev/null 2>&1; then
        props=$(udevadm info -q property -n "/dev/$disk" 2>/dev/null || true)
        if [ -n "$props" ] && ! grep -Eq '^(UDISKS_AUTO=0|UDISKS_IGNORE=1)$' <<<"$props"; then
            echo "Warning: nothing stops the host desktop from auto-mounting /dev/$disk during the session; install resources/udev/99-usb-disk-noautomount.rules (see resources/udev/README.md) and re-plug" >&2
        fi
    fi
}

# Opt-in through --kmod, c-kmod only. Root in the container can then load any
# code into the HOST kernel, unload any idle host module and write any
# module's writable parameters: host-root equivalent, and a faulty module
# hangs or panics the host. That is why it is command-line only (never .env),
# off by default and announced at every launch.
# SYS_MODULE: init_module/finit_module/delete_module; Docker's default seccomp
#   profile admits them once the capability is granted.
# SYSLOG: dmesg (the host sets kernel.dmesg_restrict=1).
# /sys/module read-write: module parameters; the directory persists across a
#   reload, which a bind of one module's directory would not.
# apparmor=unconfined: docker-default denies writes under /sys by path, which
#   applies through the bind mount too; ignored on a host without AppArmor.
# Not --privileged: the rest of /sys (power, the PCI device's remove/config),
#   /proc/sysrq-trigger and raw disks stay out of reach of a mistaken command.
# With --pci-device the cgroup rules for the V4L2 (81) and ALSA (116) majors
# let kmod-nodes recreate the card's nodes after a reload; they also allow a
# node for any other V4L2/ALSA device on the host, acceptable only because
# this container is root-equivalent already.
# The capabilities land in the bounding set: codeuser reaches them via sudo.
enable_kmod() {
    local refcnt="/sys/bus/pci/devices/$PCI_DEVICE/driver/module/refcnt"
    SECURITY_ARGS+=(--cap-add SYS_MODULE --cap-add SYSLOG --security-opt apparmor=unconfined
        --mount "type=bind,src=/sys/module,dst=/sys/module")
    if [ -n "$PCI_DEVICE" ]; then
        DEVICE_ARGS+=("--device-cgroup-rule=c 81:* rmw" "--device-cgroup-rule=c 116:* rmw")
        # Read through the device's driver link: a driver's module need not
        # share its name. Absent when no driver is bound.
        if [ -r "$refcnt" ] && [ "$(cat "$refcnt")" != 0 ]; then
            echo "Warning: the driver of $PCI_DEVICE is held open on the host (refcount $(cat "$refcnt")); rmmod will fail until the holder (e.g. PipeWire) is stopped" >&2
        fi
    fi
    warn_grant_limits --kmod "unsigned modules will be refused" "load modules into the host kernel"
}

case "$VARIANT" in
    java)
        enable_maven_cache
        ;;
    c-pico)
        enable_usb_bus
        enable_serial_devices 166
        ;;
    # Tang Nano 4K uses a BL702-based USB bridge (Sipeed VID 0x28e9 primary, FTDI VID 0x0403 variant).
    # Both ttyACM* and ttyUSB* scanned: BL702 may present as either CDC-ACM or FTDI class.
    gowin)
        enable_usb_bus
        enable_serial_devices 166 188
        ;;
    # Genuine Nano = FTDI FT232RL (0403:6001) and clones = CH340 (1a86:7523),
    # both ttyUSB (major 188); ttyACM (166) covers Nano Every / 33-class
    # boards. No /dev/bus/usb or /run/udev mount because bootloader upload is
    # a plain tty operation and ISP programmers are out of scope.
    arduino)
        enable_arduino_sketchbook
        enable_serial_devices 188 166
        ;;
    image-dev)
        enable_rootless_dind
        ;;
    java-docker)
        enable_maven_cache
        enable_docker_storage
        # Same privileges as image-dev's rootless Docker-in-Docker; confined to this variant's
        # launch so plain java-variant use stays unprivileged.
        enable_rootless_dind
        # Testcontainers reaches inner mapped ports over the dev container's own loopback and needs
        # no publishing; these two ports are published only so `mvn quarkus:dev` and an attached
        # debugger can reach the container from the host.
        publish_ports 8080 5005
        ;;
    # Fullstack variant: java toolchain + Angular CLI, named for what it contains
    # rather than its role.
    java-angular)
        enable_maven_cache
        enable_npm_cache
        # 4200: ng serve (requires --host 0.0.0.0, see README); 8080: Java backend;
        # 5005: JVM debugger (mirrors java-docker's rationale; fixed ports collide
        # across concurrent instances -- same accepted tradeoff).
        publish_ports 4200 8080 5005
        ;;
    # Android reverse engineering: devices are reached through the host's adb
    # server, never passed through. 8080 is mitmdump's listener; devices reach
    # it with `adb reverse tcp:8080 tcp:8080`, which lands on the host's
    # loopback, so the publish binds 127.0.0.1 and mitmdump is never a
    # LAN-reachable proxy. The fixed port collides across concurrent instances
    # (same tradeoff as java-docker).
    # Static analysis needs no host adb server; only dynamic sessions do.
    android)
        enable_host_adb
        enable_blutter_cache
        publish_loopback_ports 8080
        ;;
    # Kernel module development: host headers always; device nodes and
    # module loading only through --pci-device / --kmod, handled after this
    # case. Everything here reads the local machine.
    c-kmod)
        case "${DOCKER_HOST:-unix://}" in
            unix://*) ;;
            *) echo "Warning: DOCKER_HOST is not a local socket; c-kmod's header mounts and device lookups describe this machine, not the daemon's" >&2 ;;
        esac
        enable_kernel_headers
        ;;
    c|x86|snes|68k)
        ;;
    # FNIRSI-1013D (Allwinner F1C100S) firmware work: image files by default; the
    # device's disk only through --usb-disk, handled after this case.
    fnirsi1013d)
        ;;
    # Persist fetched 3D models and the MCP's JLCPCB parts database.
    kicad)
        enable_kicad_3dmodels
        enable_kicad_mcp_data
        ;;
    *)
        echo "Error: unknown variant '$VARIANT'" >&2
        usage
        ;;
esac

# After the case, so an unknown variant fails before any preflight output and
# no variant arm can enable the capability by default.
if [ "$RAW_IO" = true ]; then
    enable_raw_io
fi

# Unlike --raw-io these two serve one variant: only c-kmod has the headers
# and tools, and stacking SYS_MODULE on another variant's privileges (the
# rootless-DinD set, for one) must not happen by accident.
if [ "$VARIANT" != c-kmod ] && { [ "$KMOD" = true ] || [ -n "$PCI_DEVICE" ]; }; then
    echo "Error: --kmod and --pci-device are only valid with the c-kmod variant" >&2
    usage
fi
if [ -n "$PCI_DEVICE" ]; then
    enable_pci_device
fi
# fnirsi1013d only for the same reason: it is the variant with the disk
# tooling and the disk group, and a raw disk must not land next to another
# variant's privileges (rootless DinD's SYS_ADMIN could mount it) by accident.
if [ "$VARIANT" != fnirsi1013d ] && [ -n "$USB_DISK" ]; then
    echo "Error: --usb-disk is only valid with the fnirsi1013d variant" >&2
    usage
fi
USB_DISK_NODE=""
if [ -n "$USB_DISK" ]; then
    enable_usb_disk
fi
if [ "$KMOD" = true ]; then
    enable_kmod
fi

echo "Launching container with mounted path: $ABSOLUTE_PATH"
echo "Project name: $PROJECT_NAME"
echo "Harness: $HARNESS"
echo "Provider: $PROVIDER"
echo "Image: ${IMAGE_NAME}:${TAG}"
# Printed on every raw-I/O launch so the elevated grant is visible per session.
if [ "$RAW_IO" = true ]; then
    echo "Raw port I/O: enabled (CAP_SYS_RAWIO) -- use sudo inside the container"
fi
if [ -n "$PCI_DEVICE" ]; then
    echo "PCI device: $PCI_DEVICE (its V4L2/ALSA nodes, where present, are passed through)"
fi
if [ -n "$USB_DISK" ]; then
    echo "USB disk: $USB_DISK ($USB_DISK_NODE) as /dev/usbdisk, raw read/write -- relaunch after any re-plug; do not mount it on the host meanwhile"
fi
# Printed on every --kmod launch for the same reason as the raw-I/O line.
if [ "$KMOD" = true ]; then
    echo "Kernel modules: loading ENABLED (CAP_SYS_MODULE) -- root in this container is root on the host; a faulty module can hang it"
fi

# harness_host_args fills HARNESS_ARGS with the harness's own mounts and
# variables (for claude it also makes the single first-launch decision). It
# runs after the summary lines because it may print its own.
HARNESS_ARGS=()
harness_host_args

# Forwarded variables are exported and passed as -e NAME (never NAME=VALUE) so
# the secret stays off the docker run argument list; empty values are skipped
# so the container never sees a set-but-empty credential. The one deliberate
# exception is PROVIDER_ARGS, which may carry an empty ANTHROPIC_API_KEY
# (-e ANTHROPIC_API_KEY=) so a stored API key cannot outrank the bearer token.
FORWARD_ARGS=()
for _name in "${FORWARD_NAMES[@]}"; do
    if [ -n "${!_name:-}" ]; then
        # shellcheck disable=SC2163  # indirect: _name holds the variable to export
        export "$_name"
        FORWARD_ARGS+=(-e "$_name")
    fi
done
unset _name

# CLAUDE_ENV_RAW_IO is always passed (true or false), like CLAUDE_JSON_MOUNTED (claude):
# capabilities are fixed at container creation, so whoever is inside reads it
# to learn whether a relaunch with --raw-io is needed. Being set only at launch,
# it must never be listed in a tool-sheet "## Environment" table under
# resources/tools: it is unset at build time, so check-tools.sh would fail.
# CLAUDE_ENV_KMOD and CLAUDE_ENV_PCI_DEVICE (empty when not given) follow the
# same rule; kmod-nodes reads both. CLAUDE_ENV_USB_DISK (the USB ID, empty
# when not given) likewise. CLAUDE_ENV_PROVIDER (the provider name) is always
# passed and follows the same rule.
docker run -it --rm \
    -v "$ABSOLUTE_PATH:/workspace" \
    -v "$PERSIST_DIR/.serena:/home/codeuser/.serena" \
    -v "$PERSIST_DIR/.bash_history:/home/codeuser/.bash_history" \
    "${VARIANT_MOUNTS[@]}" \
    "${HARNESS_ARGS[@]}" \
    "${PROVIDER_ARGS[@]}" \
    "${FORWARD_ARGS[@]}" \
    -e "PROJECT_NAME=$PROJECT_NAME" \
    -e "VARIANT=$VARIANT" \
    -e "CLAUDE_ENV_RAW_IO=$RAW_IO" \
    -e "CLAUDE_ENV_KMOD=$KMOD" \
    -e "CLAUDE_ENV_PCI_DEVICE=$PCI_DEVICE" \
    -e "CLAUDE_ENV_USB_DISK=$USB_DISK" \
    -e "CLAUDE_ENV_PROVIDER=$PROVIDER" \
    -p 24282:24282 \
    --init \
    "${DEVICE_ARGS[@]}" \
    "${SECURITY_ARGS[@]}" \
    "${PORT_ARGS[@]}" \
    "${NETWORK_ARGS[@]}" \
    "${IMAGE_NAME}:${TAG}"
