# fnirsi1013d notes

Condensed from docs/hardware-access.md > `--usb-disk` and docs/troubleshooting.md > fnirsi1013d;
edit both. Written around the FNIRSI-1013D tablet oscilloscope, an Allwinner
F1C100S device that enumerates as USB mass storage `0483:5720` (SCSI model
"F1C100S XiaoTaoQi Disk", about 922 MiB, one FAT partition).

## What this container can do

`echo $CLAUDE_ENV_USB_DISK` prints the USB ID the container was launched
with, or nothing. The disk cannot be added to a running container.

- With `--usb-disk <vid:pid>`: `/dev/usbdisk` is the whole disk and
  `/dev/usbdisk1`... its partitions, as they existed at launch, read/write.
  `codeuser` opens them through the `disk` group; `sudo` is not needed (and
  would open them just the same: the group is a convenience, not a barrier).
  The nodes cannot be re-created with `mknod`.
- Without it: everything works on image files only.
- Never available: `mount`, loop devices (no CAP_SYS_ADMIN) and the USB bus
  (no `/dev/bus/usb`, so `sunxi-fel` finds no device; `lsusb` is not
  installed, and `/sys/bus/usb` only lists the host's devices).

## Rules

- Image the disk before the first write:
  `dd if=/dev/usbdisk of=/workspace/disk-orig.img bs=4M status=progress`,
  then `sha256sum` it. Never modify that file; work on a copy of it wherever
  possible.
- The nodes are a launch-time snapshot bound to the kernel's device numbers,
  not to the device. After an unplug, a re-plug or a device reset the numbers
  may belong to nothing or to a different disk. If the size changes or I/O
  errors appear, stop writing and ask the user to relaunch; check with
  `blockdev --getsize64 /dev/usbdisk` (about 922 MiB for the device above).
- launch.sh refused to start while the host had a partition mounted, but a
  desktop can mount it again later: on a re-plug, a file manager click, or
  when the host re-reads the partition table after a whole-disk write (see
  next rule). Writing under a mounted filesystem corrupts it; the container
  cannot see host mounts, so ask the user when in doubt, above all when
  launch.sh printed the "nothing stops the host desktop" warning.
- After the partition table changed (`fdisk`, `sfdisk`, a whole-disk `dd`),
  the tools report that re-reading failed (BLKRRPART needs CAP_SYS_ADMIN).
  The host's udev usually re-reads the table itself once the writer closes
  the disk, so the `/dev/usbdisk<n>` nodes may point at partitions that moved
  or no longer exist, and new partitions have no node. Have the user re-plug
  the device and relaunch before touching a partition node again.
- `/dev/usbdisk` and `/dev/usbdisk<n>` have separate kernel caches and
  `sync` does not reconcile them. Stay on one node for a work step; after
  writing through one, read through the other only with direct I/O
  (`dd iflag=direct`).
- End every write with `conv=fsync` (dd) or `sync`.

## Launch-side facts (host, not changeable from inside)

- launch.sh found the disk by USB ID through sysfs, whatever its `sdX`
  letter, and passed only that disk's nodes: no capability, no other disk.
- It refuses to start when no disk or two devices have the ID, when a
  multi-slot reader does not hold exactly one medium, when the host has the
  disk mounted, held by LUKS/LVM/md or as swap, and with a rootless Docker
  daemon. The host-side fix for a mounted partition is
  `udisksctl unmount -b /dev/sdX1`; `resources/udev/99-usb-disk-noautomount.rules`
  in the claude-env checkout stops the automount for good.
- "Permission denied" on the node: `ls -ln /dev/usbdisk` should show group 6
  (`disk`); a host that owns its disks with another group needs `sudo` here.

## Recipes

```bash
sfdisk -d /dev/usbdisk                       # partition table dump (restorable)
dd if=/dev/usbdisk of=disk.img bs=4M conv=fsync status=progress
dd if=disk.img of=/dev/usbdisk bs=4M conv=fsync status=progress   # restore
mdir -i /dev/usbdisk1 ::                     # list the FAT root, no mount
mcopy -i /dev/usbdisk1 ::/path/file .        # copy a file out
mdir -i disk.img@@$((2048*512)) ::           # same on an image, partition at sector 2048
MTOOLS_SKIP_CHECK=1 mdir -i /dev/usbdisk1 :: # when mtools rejects a vendor-made FAT's geometry
fsck.fat -n /dev/usbdisk1                    # check only, no repair
binwalk disk.img                             # signatures; -e extracts (squashfs yes; no jffs2/ubi extractors installed)
sunxi-bootinfo boot0.bin                     # eGON/boot0 header
arm-none-eabi-objdump -D -b binary -marm -Mreg-names-std code.bin | less
r2 -a arm -b 32 code.bin                     # ARM926EJ-S is ARMv5TEJ; use -b 16 for Thumb
```

The gap between the partition table and the first partition, and the space
after the last one, are where vendor data and boot code tend to hide: compare
`sfdisk -d` with `blockdev --getsz /dev/usbdisk` and carve those ranges with
`dd skip=... count=...`.

## Out of reach

- The SoC's SPI flash and FEL mode: `sunxi-fel` needs `/dev/bus/usb`, which
  this variant does not mount.
- Vendor SCSI commands: SG_IO on the node is filtered to the standard
  command set unless the container was launched with `--raw-io` (then via
  `sudo`); `sg3-utils` is not installed (`sudo apt-get update && sudo apt-get install sg3-utils`).
