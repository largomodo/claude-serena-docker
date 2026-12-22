# CLAUDE.md

Per-variant tool sheets concatenated at build time into the image and
delivered to every agent session by the harness hook. Notes files are
harness-neutral: they name `mcp-reregister` and `.${HARNESS}project`, not a
specific agent.

## Index

| File | What | Read when |
| --- | --- | --- |
| `README.md` | Format contract, ownership split, token budget, notes-file source map | Adding or removing a sheet row, changing the format contract, a build failing at check-tools.sh |
| `base.md` | Shared toolchain sheet staged by Dockerfile.base into every variant | Changing a tool or env var common to all variants |
| `java.md` | `java`/`javac`/`jar`/`mvn` rows for the java variant | Changing the java toolchain |
| `java-docker.md` | java.md rows plus `docker` for the java-docker variant | Changing the java-docker toolchain |
| `java-angular.md` | java.md rows plus `node`/`npm`/`ng` for the java-angular variant | Changing the java-angular toolchain |
| `x86.md` | Ghidra/REA/nasm/radare2/dis16 rows, GHIDRA_INSTALL_DIR and the `rea` MCP server for the x86 variant | Changing the x86 toolchain |
| `snes.md` | x86.md rows plus `snes-analyze` and GHIDRA_* variables | Changing the snes toolchain |
| `68k.md` | vasm/vlink/mame/Ghidra/REA rows, GHIDRA_INSTALL_DIR and the `rea` MCP server for the 68k variant | Changing the 68k toolchain |
| `c.md` | `clangd` row; base gcc/g++/make notes | Changing the c variant's notes |
| `c-pico.md` | ARM/RISC-V toolchain, picotool, openocd, clangd rows | Changing the c-pico toolchain |
| `c-kmod.md` | kmod/v4l-utils/alsa-utils/pciutils/clangd rows plus the `kmod-nodes` and `kmod-compdb` helpers for the c-kmod variant | Changing the c-kmod toolchain |
| `gowin.md` | Yosys/nextpnr/Apicula/openFPGALoader rows | Changing the gowin toolchain |
| `kicad.md` | kicad-cli/kicad-3dmodels/freeroute rows plus the kicad MCP server | Changing the kicad toolchain |
| `arduino.md` | arduino-cli/avr-gcc/avrdude/simavr/clangd rows plus ARDUINO_DIRECTORIES_* variables for the arduino variant | Changing the arduino toolchain |
| `fnirsi1013d.md` | fdisk/mtools/binwalk/sunxi-tools/ARM toolchain/radare2/clangd rows for the fnirsi1013d variant | Changing the fnirsi1013d toolchain |
| `android.md` | Ghidra/REA/JADX/Apktool/SDK/Frida/mitmdump/blutter/Cpp2IL rows, GHIDRA/ANDROID/ADB_HOST_SERVER variables and the `rea` MCP server for the android variant; two-column Tools table to fit the token cap | Changing the android toolchain |
| `image-dev.md` | `docker` rows for the image-dev variant | Changing the image-dev toolchain |
| `java-docker-notes.md` | Quarkus/Testcontainers/memory detail (read on demand) | Debugging java-docker container-died errors, dev mode connectivity |
| `java-angular-notes.md` | Dev server/proxy/test-runner detail (read on demand) | Setting up the Angular dev server, proxying /api, scaffolding a major |
| `snes-notes.md` | snes-analyze pipeline and Ghidra script detail (read on demand) | Analyzing a ROM, re-seeding vectors, exporting disassembly |
| `rea-notes.md` | REA admission rules (COM, raw m68k), first-query deadline, doctor commands, the /opt/node Node and `rea` wrapper, re-registration and skill placement (read on demand; staged by x86, 68k and android) | Opening a headerless or COM target with REA, a REA timeout, a REA Node version message, `rea` missing from /mcp |
| `gowin-notes.md` | OSS vs Gowin EDA flow, USB/JTAG detail (read on demand) | Choosing a synthesis flow, flashing, debugging USB access |
| `kicad-notes.md` | Library tables, 3D models, JLCPCB DB, autoroute pipeline, kicad-cli specifics, MCP backend detail (read on demand) | Autorouting, scripting pcbnew, fixing a missing pcbnew module, a bare render, a JLCPCB lookup, an ERC library error |
| `arduino-notes.md` | FQBN/bootloader, serial, compile-database and simavr recipes (read on demand) | Uploading to a Nano, a sync error, an .ino sketch Serena does not index, running firmware without a board |
| `android-notes.md` | Host adb server and relay, frida-server, mitmproxy, blutter, Unity and REA Android tool detail (read on demand; mirrors docs/troubleshooting.md android entries) | Connecting a device, capturing traffic, running blutter or Cpp2IL |
| `fnirsi1013d-notes.md` | `/dev/usbdisk` rules (image first, stale nodes, host mounts, repartitioning), imaging/FAT/disassembly recipes, what is out of reach (read on demand; mirrors docs/hardware-access.md `--usb-disk` and fnirsi1013d Troubleshooting) | Reading or writing the USB disk, a failed partition re-read, I/O errors after a re-plug |
| `c-kmod-notes.md` | Kernel-module reload loop, `--kmod` rules and risks, host-only steps (PipeWire, per-device sysfs, recovery), compile-database recipe (read on demand; mirrors docs/hardware-access.md `--kmod` and `--pci-device` and c-kmod Troubleshooting) | Loading or unloading a module, a busy module, missing device nodes after a reload, a failing module build |
