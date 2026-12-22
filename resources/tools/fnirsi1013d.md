# claude-env container toolchain: fnirsi1013d

## Tools (fnirsi1013d)

| Tool | What | Use when |
| --- | --- | --- |
| `fdisk` `sfdisk` `parted` | Partition tables | Reading or rewriting the disk layout |
| `mdir` `mcopy` `fsck.fat` `mkfs.fat` | mtools, dosfstools | FAT access on a raw node or image (no mount) |
| `binwalk` `unsquashfs` `dumpimage` `mkimage` `dtc` `xxd` | Firmware unpackers | Carving an image, U-Boot, device trees, squashfs |
| `sunxi-bootinfo` `sunxi-fexc` | sunxi-tools (offline) | Reading an Allwinner boot header or FEX/script.bin |
| `arm-none-eabi-gcc` `arm-none-eabi-objdump` `gdb-multiarch` `r2` | ARM toolchain, radare2 | Disassembling ARM926EJ-S code, building payloads |
| `clangd` | Serena's C/C++ language server | Checking a translation unit (`clangd --check`) |

## Environment (fnirsi1013d)

| Variable | What |
| --- | --- |
| `VARIANT` | Container variant name (`fnirsi1013d`) |

## Notes (fnirsi1013d)

- A `--usb-disk` launch passes one host USB disk as `/dev/usbdisk` (`/dev/usbdisk1`...); `CLAUDE_ENV_USB_DISK` is then non-empty. Read `/usr/local/share/claude-env/tools/fnirsi1013d-notes.md` before writing to it.
- No mount, no loop devices, no USB bus (`sunxi-fel` reaches nothing).
