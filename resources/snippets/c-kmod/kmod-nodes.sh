#!/bin/bash
# kmod-nodes: rebuild the /dev nodes of the --pci-device card from sysfs.
#
# Usage: kmod-nodes
#   Run after every module reload in a container launched with
#   `launch.sh --kmod --pci-device <BDF> c-kmod ...`.
#
# launch.sh passes the card's nodes with --device once, at container start. A
# reload can change the node set or its numbers (ALSA minors are dynamic), and a
# node left behind with a reused minor would address some other host device.
# So this script is stateless: the container only ever holds nodes of the one
# --pci-device card, which lets it delete every V4L2 and ALSA control/PCM
# character node and recreate what sysfs lists now. A failed load leaves no
# node rather than a stale one.
#
# It needs the `c 81:* rmw` / `c 116:* rmw` cgroup rules launch.sh adds only
# with --kmod; without them a new node exists but cannot be opened.
#
# KMOD_SYSFS_ROOT / KMOD_DEV_ROOT redirect the lookups and the node directory
# for tests; with KMOD_DEV_ROOT set the --kmod check is skipped and the BDF may
# be given as the only argument.
set -eu

SYS=${KMOD_SYSFS_ROOT:-/sys}
DEVROOT=${KMOD_DEV_ROOT:-/dev}

if [ -z "${KMOD_DEV_ROOT:-}" ]; then
    if [ "${CLAUDE_ENV_KMOD:-}" != true ]; then
        echo "kmod-nodes: this container was launched without --kmod; relaunch with" >&2
        echo "  ./launch.sh --kmod --pci-device <BDF> c-kmod <path>" >&2
        exit 2
    fi
    if [ $# -gt 0 ]; then
        echo "usage: kmod-nodes   (the device is \$CLAUDE_ENV_PCI_DEVICE)" >&2
        exit 2
    fi
fi
# An empty or relative root, or /, would aim the delete globs below at the
# wrong directory.
case "$DEVROOT" in
    /?*) ;;
    *) echo "kmod-nodes: KMOD_DEV_ROOT must be an absolute path other than /" >&2; exit 2 ;;
esac

BDF=${1:-${CLAUDE_ENV_PCI_DEVICE:-}}
if [ -z "$BDF" ]; then
    echo "kmod-nodes: no PCI device: the container was launched without --pci-device" >&2
    exit 2
fi
# Same shape launch.sh enforces; the value is joined into a sysfs path.
if ! [[ $BDF =~ ^[0-9a-f]{4}:[0-9a-f]{2}:[0-9a-f]{2}\.[0-7]$ ]]; then
    echo "kmod-nodes: '$BDF' is not a PCI address (domain:bus:slot.fn)" >&2
    exit 2
fi

# list_nodes: one "<kind> <name> <major> <minor>" line per node sysfs lists now
# (kind v = V4L2, a = ALSA).
list_nodes() {
    local d="$SYS/bus/pci/devices/$BDF" f n
    for f in "$d"/video4linux/*/dev; do
        [ -r "$f" ] || continue
        n=${f%/dev}
        echo "v ${n##*/} $(tr ':' ' ' < "$f")"
    done
    for f in "$d"/sound/card*/*/dev; do
        [ -r "$f" ] || continue
        n=${f%/dev}
        echo "a ${n##*/} $(tr ':' ' ' < "$f")"
    done
}

# insmod can return before V4L2 and ALSA registration finish: wait up to 5 s
# for both kinds, then take whatever is there.
plan=""
i=0
while [ "$i" -lt 50 ]; do
    plan=$(list_nodes)
    case "$plan" in
        *"v "*"a "* | *"a "*"v "*) break ;;
    esac
    sleep 0.1
    i=$((i + 1))
done
case "$plan" in
    "") ;;
    *"v "*"a "* | *"a "*"v "*) ;;
    *) echo "kmod-nodes: note: $BDF shows only one of V4L2/ALSA after 5 s" >&2 ;;
esac

# One privileged shell. Values arrive as positional parameters and are never
# interpolated into the script text. Its exit status is non-zero unless at
# least one node was created.
status=0
sudo sh -c '
root=$1
plan=$2
mkdir -p "$root/snd"
for f in "$root"/video* "$root"/snd/controlC* "$root"/snd/pcmC*; do
    if [ -c "$f" ]; then
        rm -f -- "$f" && echo "removed $f"
    fi
done
printf "%s\n" "$plan" | {
    created=0
    while read -r kind name maj min; do
        [ -n "$kind" ] || continue
        if [ "$kind" = v ]; then
            p="$root/$name"
            g=video
        else
            p="$root/snd/$name"
            g=audio
        fi
        if mknod -m 660 "$p" c "$maj" "$min" && chgrp "$g" "$p"; then
            echo "created $p ($maj:$min, root:$g)"
            created=$((created + 1))
        fi
    done
    [ "$created" -gt 0 ]
}
' sh "$DEVROOT" "$plan" || status=$?

if [ "$status" -ne 0 ]; then
    echo "kmod-nodes: no V4L2/ALSA nodes created for $BDF: is the driver loaded and bound? check 'sudo dmesg'" >&2
    exit 1
fi
