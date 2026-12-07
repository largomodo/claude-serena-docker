#!/bin/bash
# Container launch script for all claude-env variants.
# Usage: ./launch.sh [--harness <name>] [--raw-io] [--kmod] [--pci-device <bdf>] <variant> <host_path> [image_tag]
#   variant:   java | c | c-pico | c-kmod | x86 | snes | 68k | image-dev | java-docker | java-angular | gowin | kicad | arduino | android
#   host_path: host directory mounted to /workspace in the container
#   image_tag: image tag (default: latest)
#   --harness <name>: agent harness (default: claude); selects the image family <name>-env-<variant> and the
#              state folder .<name>project; command-line only, like --raw-io
#   --raw-io:  adds CAP_SYS_RAWIO for direct port I/O (e.g. a parallel port); off by default
#              accepted in any position; `--` ends options. Command-line only: .env is sourced, so an env switch could stay on unnoticed
#   --pci-device <bdf>: c-kmod only; passes the V4L2 and ALSA nodes of that one PCI device (e.g. 0000:01:00.0)
#   --kmod:    c-kmod only; adds CAP_SYS_MODULE and CAP_SYSLOG and a writable /sys/module so modules can be
#              loaded into the HOST kernel (root-equivalent on the host); off by default, command-line only
#   android: devices are reached only through the host's adb server (no device passthrough)

set -e

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)

TAG="latest"

# usage() is the single exit path for every misuse branch (too few arguments,
# unknown option, unknown variant or harness) and for -h/--help; exiting 1 keeps
# the exit status stable. It sits above the .env handling because the harness
# pre-scan below can already reject. The usage line is hand-copied in four
# places that change together: the launch.sh header, usage() below, README.md
# and CLAUDE.md. The variant list is a hand-maintained copy of the
# docker-compose.yml service names (also hand-listed in CLAUDE.md and
# README.md); generating it from the compose file is deferred (issue-5). The
# option lines for --harness, --kmod and --pci-device change with the same four
# places. The harness list is generated from harness/*/host.sh, not copied.
usage() {
    local d names=""
    for d in "$SCRIPT_DIR"/harness/*/host.sh; do
        [ -f "$d" ] || continue
        d="${d%/host.sh}"
        names="$names ${d##*/}"
    done
    echo "Usage: $0 [--harness <name>] [--raw-io] [--kmod] [--pci-device <bdf>] <variant> <host_path> [image_tag]" >&2
    echo "  harness:   One of:${names:- (none found)} (default: claude); command-line only" >&2
    echo "  variant:   One of: java, c, c-pico, c-kmod, x86, snes, 68k, image-dev, java-docker, java-angular, gowin, kicad, arduino, android" >&2
    echo "  host_path: Path on host to mount to /workspace in container" >&2
    echo "  image_tag: Optional image tag (default: latest)" >&2
    echo "  --raw-io:  Grant CAP_SYS_RAWIO (direct port I/O, e.g. a parallel port); off by default" >&2
    echo "  --pci-device <bdf>: c-kmod only: pass the V4L2/ALSA nodes of one PCI device (e.g. 0000:01:00.0)" >&2
    echo "  --kmod:    c-kmod only: allow loading modules into the HOST kernel (root-equivalent); off by default" >&2
    exit 1
}

# scan_harness "$@": reads only --harness from the arguments and stores the
# validated name in HARNESS_NAME (default claude). The harness must be known
# before .env is read, because its forward list decides which variables .env
# may not override, but every other switch is initialised after .env so .env
# cannot turn them on; the pre-scan resolves only the harness early.
# It stops at `--`, skips the value of --pci-device (a value that looks like
# --harness is that option's business), and never shifts the real arguments.
scan_harness() {
    local seen=false value=""
    HARNESS_NAME="claude"
    while [ $# -gt 0 ]; do
        case "$1" in
            --)
                break
                ;;
            --pci-device)
                if [ $# -ge 2 ]; then
                    shift
                fi
                ;;
            --harness|--harness=*)
                if [ "$seen" = true ]; then
                    echo "Error: --harness given more than once" >&2
                    usage
                fi
                seen=true
                if [ "$1" = "--harness" ]; then
                    if [ $# -lt 2 ]; then
                        echo "Error: --harness needs a name" >&2
                        usage
                    fi
                    value="$2"
                    shift
                else
                    value="${1#--harness=}"
                fi
                if ! [[ "$value" =~ ^[a-z0-9][a-z0-9-]*$ ]] || [ ! -f "$SCRIPT_DIR/harness/$value/host.sh" ]; then
                    echo "Error: unknown harness '$value'" >&2
                    usage
                fi
                HARNESS_NAME="$value"
                ;;
        esac
        shift
    done
}

scan_harness "$@"
HARNESS="$HARNESS_NAME"
# host.sh defines functions only; it is sourced before .env because its forward
# list names the variables that need the shell-wins rule.
# shellcheck source=harness/claude/host.sh
. "$SCRIPT_DIR/harness/$HARNESS/host.sh"

# Shell-exported values take precedence over .env values for every variable the
# harness forwards (e.g. its token or API key): snapshot the non-empty shell
# values, source .env, restore them.
FORWARD_NAMES=()
while IFS= read -r _name; do
    if [ -n "$_name" ]; then
        FORWARD_NAMES+=("$_name")
    fi
done < <(harness_host_forward_names)
unset _name
declare -A _SHELL_VALUES=()
for _name in "${FORWARD_NAMES[@]}"; do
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
# A HARNESS line in .env must not redirect the launch: re-derive it from the
# command line, the only source that is allowed to choose.
scan_harness "$@"
HARNESS="$HARNESS_NAME"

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

# Options may appear anywhere on the command line; positionals keep their
# order. `--` ends option parsing so a host path beginning with - stays
# expressible.
RAW_IO=false
KMOD=false
PCI_DEVICE=""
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
        # Validated and consumed by scan_harness; the value is skipped here.
        --harness)
            shift
            ;;
        --harness=*)
            ;;
        # Help is routed to usage(); see the exit-status note above usage().
        -h|--help)
            usage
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
if [ "$KMOD" = true ]; then
    enable_kmod
fi

echo "Launching container with mounted path: $ABSOLUTE_PATH"
echo "Project name: $PROJECT_NAME"
echo "Harness: $HARNESS"
echo "Image: ${IMAGE_NAME}:${TAG}"
# Printed on every raw-I/O launch so the elevated grant is visible per session.
if [ "$RAW_IO" = true ]; then
    echo "Raw port I/O: enabled (CAP_SYS_RAWIO) -- use sudo inside the container"
fi
if [ -n "$PCI_DEVICE" ]; then
    echo "PCI device: $PCI_DEVICE (its V4L2/ALSA nodes, where present, are passed through)"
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
# so the container never sees a set-but-empty credential.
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
# same rule; kmod-nodes reads both.
docker run -it --rm \
    -v "$ABSOLUTE_PATH:/workspace" \
    -v "$PERSIST_DIR/.serena:/home/codeuser/.serena" \
    -v "$PERSIST_DIR/.bash_history:/home/codeuser/.bash_history" \
    "${VARIANT_MOUNTS[@]}" \
    "${HARNESS_ARGS[@]}" \
    "${FORWARD_ARGS[@]}" \
    -e "PROJECT_NAME=$PROJECT_NAME" \
    -e "VARIANT=$VARIANT" \
    -e "CLAUDE_ENV_RAW_IO=$RAW_IO" \
    -e "CLAUDE_ENV_KMOD=$KMOD" \
    -e "CLAUDE_ENV_PCI_DEVICE=$PCI_DEVICE" \
    -p 24282:24282 \
    --init \
    "${DEVICE_ARGS[@]}" \
    "${SECURITY_ARGS[@]}" \
    "${PORT_ARGS[@]}" \
    "${NETWORK_ARGS[@]}" \
    "${IMAGE_NAME}:${TAG}"
