# resources/udev/

Host-side udev rules: Tang Nano 4K USB device access (gowin variant) and an automount opt-out for the fnirsi1013d variant's `--usb-disk` device.

## Why host-side only

udev runs on the host OS, not inside the container. Rules installed inside the container have no effect on device node creation or permissions. The rules file is shipped in this repo so users can install it on their host. `Dockerfile.gowin` COPYs it into the image at `/usr/local/share/claude-env/99-tangnano.rules` as a reference copy only — this does not activate the rules.

## VID:PID coverage

Two VID:PID pairs are covered:

- `28e9:0189` (Sipeed/BL702): primary VID for Tang Nano 4K default firmware. The BL702 bridge chip uses Sipeed's vendor ID; this is the common case.
- `0403:6010` (FTDI VID): present on some board revisions. Existence is based on code comments and field reports, not confirmed on every hardware revision. Including the rule is harmless if the VID does not match.

Both use `MODE=0660 GROUP=plugdev`. `MODE=0666` was rejected (world-writable USB access violates least-privilege). `plugdev` GID 46 matches between Ubuntu hosts and the container; non-Ubuntu hosts with a different GID must use `--privileged` as a workaround.

## Invariants

- The BL702 chip with Sipeed VID `0x28e9` does NOT trigger `ftdi_sio` autobind. The FTDI VID variant `0x0403` does. The rules file addresses both but the `ftdi_sio` conflict is only relevant for the FTDI VID case.
- `codeuser` is added to `dialout` and `plugdev` groups in `Dockerfile.gowin`. The udev rules grant group access to `plugdev`; `dialout` covers serial device ownership.
- Serial device nodes (`/dev/ttyUSB*`, `/dev/ttyACM*`) are static at container start. The `--device` flags in `launch.sh` bind the nodes that exist when `launch.sh` runs. Connect the board before launching the container; hot-plug for serial nodes is not supported without `--privileged`.

## USB disk automount (fnirsi1013d variant)

`99-usb-disk-noautomount.rules` is unrelated to the Tang Nano rules above: it
tells udisks2 not to auto-mount the USB mass-storage device `0483:5720`, the
disk `./launch.sh --usb-disk 0483:5720 fnirsi1013d <path>` passes into the container
for raw read/write. `launch.sh` refuses to start while a partition of that
disk is mounted on the host, because a raw write under a mounted filesystem
corrupts it; without this rule a desktop session mounts the FAT partition on
every plug and the launch has to be preceded by `udisksctl unmount -b /dev/sdX1`
each time.

```bash
sudo cp resources/udev/99-usb-disk-noautomount.rules /etc/udev/rules.d/
sudo udevadm control --reload-rules
```

Re-plug the device afterwards. `launch.sh --usb-disk` warns at every launch
while the disk's udev properties carry neither `UDISKS_AUTO=0` nor
`UDISKS_IGNORE=1`. The rule sets a udisks2 hint that its clients honour (GNOME's gvfs does;
other desktops were not checked); it does nothing about autofs, usbmount
or a systemd mount unit, and it does not prevent a manual mount. It matters
during a session too, not only at launch: the host's udev usually re-reads
the partition table when a writer closes the whole disk, which gives an automounter a
new chance to mount the partition under the container's writes. The rule sets `UDISKS_AUTO=0`, not
`UDISKS_IGNORE=1`: the disk stays visible in the file manager and can still be
mounted by hand, it is only never mounted on its own. `0483:5720` is
STMicroelectronics' generic mass-storage ID, reused by this device's vendor,
so the rule also covers any other gadget that reports it; edit the two IDs for
a different device. The rule changes nothing about permissions: the node stays
`root:disk 0660` and the container's `codeuser` reaches it through the `disk`
group (GID 6 on Debian/Ubuntu hosts and in the image).
