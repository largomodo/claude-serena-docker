# c-kmod notes

Condensed from docs/hardware-access.md > `--kmod` and `--pci-device` and docs/troubleshooting.md >
c-kmod; edit both. Written around the sc0710 capture-card driver
(https://github.com/Nakildias/sc0710), whose checkout is the project directory.

## What this container can do

`echo $CLAUDE_ENV_KMOD $CLAUDE_ENV_PCI_DEVICE` tells how it was launched; neither
can be added to a running container.

- Always: build the module. The host's `/lib/modules/$(uname -r)` and header
  directories are mounted read-only.
- `--pci-device <BDF>`: the card's `/dev/video*` and `/dev/snd/*` nodes as they
  were at launch (capture with `v4l2-ctl`, `ffmpeg`, `arecord`).
- `--kmod`: `sudo insmod`/`rmmod`/`modprobe`, `sudo dmesg`, writable
  `/sys/module/*/parameters`. This is root on the host: any code can be loaded
  into its kernel, any idle host module unloaded, any module's writable
  parameter changed. The rest of `/sys` stays read-only.

## Rules

- A faulty module hangs or panics the host and can corrupt memory; this session
  dies with it. Run `sync` before every load. Never `rmmod -f`.
- An oops without a panic leaves the host running with a module that can no
  longer be unloaded; only a host reboot clears it. Read `sudo dmesg` after
  every load and stop at the first oops or warning.
- The driver writes the card's EEPROM (factory EDID repair, the `edid=`
  parameter). Damage there survives a reboot. Do not pass `edid=` or change
  EEPROM code paths without the user's explicit go-ahead.
- The first load of a session should be the commit matching the driver the host
  has installed (compare `cat /sys/module/sc0710/version` with the checkout's
  `version` file), not untested newer code.
- `make load` runs `sudo dmesg -c`: it empties the host's kernel ring buffer,
  including the trace of an earlier oops. Read `sudo dmesg` first.

## Build, reload, test

```bash
make                                   # build/sc0710.ko against the host headers
modinfo -F srcversion build/sc0710.ko  # identity of this build
sudo dmesg | tail -30                  # before make load clears it
sync; make unload && make load && kmod-nodes
cat /sys/module/sc0710/srcversion      # must equal the modinfo value above
v4l2-ctl --all; v4l2-compliance -d /dev/video0
cat /proc/sc0710-state
```

`/sys/module/sc0710/version` does not change between dev builds; `srcversion`
does, so it is the proof that a reload took effect. `modinfo -F vermagic`'s first
word must equal `uname -r`.

`kmod-nodes` deletes the container's V4L2 and ALSA nodes and recreates them from
sysfs. Run it after every load: a reload can change the node set or its numbers,
and a stale node with a reused number would open a different host device. It
needs `--kmod`.

`make load` also runs `sudo cp /dev/null /var/log/debug` (harmless here) and
`modprobe -a` for the dependencies (already loaded on a host that had the driver
running).

Module options: `insmod` ignores `modprobe.d`, and the container's is empty. The
host may keep options in its own `/etc/modprobe.d/sc0710.conf`; to match them ask
the user for that file and pass `make load LOAD_ARGS="name=value ..."`. Runtime
tunables: `echo 1 | sudo tee /sys/module/sc0710/parameters/<name>`.

## "Module is in use"

`make unload` failing with an empty `fuser` list means a host process holds a
node: `fuser` here sees only container processes, and the Makefile's hint to run
`sc0710-cli --unload` does not work from a container. PipeWire/WirePlumber holds
the video and ALSA nodes permanently. The user must run, on the host:

```bash
systemctl --user stop pipewire.socket pipewire-pulse.socket wireplumber pipewire
cat /sys/module/sc0710/refcnt            # must read 0
sudo fuser -v /dev/video0 /dev/snd/*     # if not: names the holder
# afterwards: systemctl --user start pipewire.socket pipewire-pulse.socket wireplumber
```

Also stop capture commands started in this container (`v4l2-ctl --stream-*`,
`ffmpeg`).

## Host-only steps

- Per-device sysfs attributes (`hdr_tonemap`, V4L2 `dev_debug`) and anything else
  under `/sys/bus/pci/devices/<BDF>`: that directory is read-only here on purpose
  (it holds `remove`, `reset` and raw config access). `color_deep` is also a
  module parameter and writable from here.
- Recovery: `sudo rmmod sc0710 && sudo modprobe sc0710` loads the host's
  installed build only if the host has one under `/lib/modules`, and without the
  host's options. The reliable path is on the host: `sudo sc0710-cli --restart`
  or a reboot, after which the host loads its own build again.
- Post-mortem after a hang: `journalctl -k -b -1` on the host (needs a persistent
  journal). SysRq `s`, `u`, `b` is the keyboard way out of a hung desktop.
- EDID profiles for `edid=` are read by the kernel from the host's
  `/lib/firmware/sc0710/edid/`, not from this container.

## clangd and Serena

After the first `make`, run `kmod-compdb` in the project root. It writes
`compile_commands.json` from kbuild's own records, mapped from the staged copies
under `build/` back to the sources in `lib/`, with gcc-only flags removed. Then
restart the language server (Serena indexed the project before the database
existed). Re-run it when files are added or flags change. `clangd --check=lib/<file>.c`
ends with a count of `tweak: SwapBinaryOperands` errors; those are noise, any other
`E[` line is a real diagnostic. Keep the generated file
and the state folder out of the driver's git status:

```bash
printf '%s\n' compile_commands.json ".${HARNESS}project/" >> .git/info/exclude
```

## Errors

- `gendwarfksyms: error while loading shared libraries: libdw.so.1` (`Error 127`):
  the image lacks `libdw1t64`; `sudo apt-get update && sudo apt-get install libdw1t64`.
- `No rule to make target ... /lib/modules/<release>/build`: the host has no
  headers for its running kernel. Ask the user to install
  `linux-headers-$(uname -r)` on the host and relaunch.
- `insmod: ERROR: could not insert module: Operation not permitted`: launched
  without `--kmod`.
- `Invalid module format`: built against other headers than the running kernel
  (host kernel updated without a reboot, or a stale `build/`); `make clean && make`
  and check vermagic.
- `tee: /sys/module/...: Read-only file system`: launched without `--kmod`.
  `Permission denied` despite `--kmod`: the parameter is read-only (mode 0444,
  set it at load time with `LOAD_ARGS`).
- `/dev/video0` missing or `Operation not permitted` on open after a reload: run
  `kmod-nodes`; without `--kmod` the nodes are fixed at launch.
