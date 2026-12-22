# Variant notes

Per-variant behaviour that does not fit the variant table in the [README](../README.md). Problems and fixes are in [troubleshooting.md](troubleshooting.md).

## Variant reference

| Variant   | Domain                      | Language Detection Priority          | Extra Toolchain                          |
| --------- | --------------------------- | ------------------------------------ | ---------------------------------------- |
| `java`    | Java development            | Java → Python → Go → Rust → TS       | JDK 25, JDT-LS + Lombok, Maven          |
| `c`       | C/C++ development           | C/C++ → Python → Go → Rust → TS      | clangd (apt, used by Serena)            |
| `c-pico`  | Raspberry Pi Pico firmware  | C/C++ → Python → Go → Rust → TS      | Pico SDK, RISC-V toolchain, picotool, OpenOCD, clangd |
| `c-kmod`  | Linux kernel module development | C/C++ → Python → Go → Rust → TS | clangd, kmod, v4l-utils, alsa-utils, pciutils; host kernel headers bind-mounted at launch; optional capture-card passthrough and module loading (`--pci-device`, `--kmod`) |
| `x86`     | x86/DOS binary analysis     | Binary (com/exe/asm) — no Serena project | Ghidra 12.2, REA MCP server (DOS MZ/COM, PE, ELF), nasm, radare2, capstone |
| `snes`    | SNES ROM analysis           | Binary (sfc/smc/asm) — no Serena project | Ghidra 12.2 + SNES loader, nasm, radare2 |
| `68k`     | 68000/Neo Geo development   | Python → Go → Rust → TS (no asm LSP) | MAME, VASM, VLINK, Ghidra 12.2, REA MCP server (raw m68k images) |
| `image-dev` | Variant dev and testing     | Python → Go → Rust → TS              | Docker Engine, docker compose, rootless DinD |
| `java-docker` | Java development + container workflows | Java → Python → Go → Rust → TS | JDK 25, JDT-LS + Lombok, Maven, Docker Engine, docker compose, rootless DinD |
| `java-angular` | Fullstack Java + Angular | Java → Angular → TS → Python (polyglot: all detected are indexed) | JDK 25, JDT-LS + Lombok, Maven, Angular CLI (variant-local Node 24 at /opt/node) |
| `gowin`   | Gowin FPGA development      | Python (no Verilog LSP)              | Gowin EDA, Yosys, nextpnr, Apicula, openFPGALoader, iVerilog, Verilator, GHDL |
| `kicad`   | KiCad PCB/EDA design        | Python (no KiCad LSP)                | KiCad 9, KiCAD-MCP-Server (headless SWIG backend), freerouting, on-demand 3D models (`kicad-3dmodels`) |
| `arduino` | Arduino Nano / AVR firmware | C/C++ → Python → Go → Rust → TS (.ino not detected) | arduino-cli 1.2.2 + arduino:avr 1.8.8 core, gcc-avr, avr-libc, avrdude, simavr, minicom, clangd |
| `android` | Android app reverse engineering | Binary (apk/aab/dex/so) — no Serena project | Ghidra 12.2, REA MCP server (JADX, Apktool, adb, Frida, mitmdump providers), JADX, Apktool, SDK build-tools, Frida, mitmproxy, blutter, hermes-dec, Cpp2IL, Il2CppDumper |
| `fnirsi1013d` | FNIRSI-1013D oscilloscope (Allwinner F1C100S) firmware work | C/C++ → Python → Go → Rust → TS | fdisk, parted, mtools, dosfstools, binwalk, sunxi-tools, u-boot-tools, dtc, squashfs-tools, gcc-arm-none-eabi, gdb-multiarch, radare2, clangd; optional raw read/write on one USB disk (`--usb-disk`) |

## Language detection

Each variant auto-detects source files on startup and initializes the Serena project index. Detection uses first-match-wins — in a multi-language project, only the first detected language is indexed. Binary analysis variants (x86, snes, android) skip Serena project creation. The java-angular variant is an exception: it collects every detected language into one polyglot Serena project instead of stopping at the first match.

Detection order varies by variant — see the variant table in the [README](../README.md#variants).

If no source files are detected, or you need a different language than the one auto-detected, create the project manually:
```bash
serena project create --language <lang> --index
```
> **Note:** For java/c/c-pico/c-kmod/68k/arduino/fnirsi1013d variants, if indexing fails with a timeout error on first use, run `serena project index` again — LSP servers require a warm-up period on first launch.

> **Note:** For the gowin variant, Serena detects Python helper/testbench scripts only. No Verilog LSP is available; use Gowin EDA or Yosys directly for HDL synthesis and simulation.

> **Note:** For the java-angular variant, Serena detects all present languages (java, angular, python) and creates a single polyglot project (`.<harness>project/serena/project.yml` lists all of them, never listing typescript alongside angular). A warning prints at init if Angular source is present without `node_modules`.

## arduino

Default FQBN targets Optiboot-bootloader boards (most genuine Nanos); ATmegaBOOT
clones need the `cpu=atmega328old` variant -- see [troubleshooting.md](troubleshooting.md), the "arduino:
upload fails" entry.

## java-docker

> **Note:** The java-docker variant publishes host ports `8080` and `5005` (Quarkus dev mode and the Java debugger) on host loopback. A busy port is replaced by a free one, so two java-docker instances at once do not collide; the launch summary and `CLAUDE_ENV_HOST_PORTS` list the mappings, and `CLAUDE_ENV_PORT_<n>` pins a host port.

## java-angular

> **Note:** The java-angular variant has several fullstack-specific caveats:
> - `ng serve` must bind all interfaces to be reachable through the published port — use `ng serve --host 0.0.0.0`, or set `host` in `angular.json`. The dev server isn't hardened; this is fine for a local container.
> - For a backend proxy, use a `proxy.conf.json` mapping `/api` to `http://localhost:8080` via `ng serve --proxy-config proxy.conf.json`, giving a single origin with no CORS needed in dev.
> - Unit tests are headless by construction (Vitest + jsdom). If a scaffold produces Karma, migrate to the Vitest builder rather than installing a browser.
> - Real-browser e2e is a per-project Chrome apt-repo escape hatch, not baked into the image.
> - Serena creates the project with `languages: [java, angular]`, and the Angular LS silently degrades until `npm ci` has run — the init script only warns, it never runs `npm ci` itself.
> - Host ports `4200`/`8080`/`5005` are published on host loopback and the host port may differ from the container's when it is busy; see the launch summary and `CLAUDE_ENV_HOST_PORTS`. On Colima use polling for `ng serve` (`--poll`); virtiofs does not deliver file events.
> - The global Angular CLI major and a full Node version are pinned in the java-angular service args in `docker-compose.yml`; this variant's Node (at `/opt/node`) shadows the base image's apt Node via PATH (x86, 68k and android carry their own `/opt/node` for REA, pinned separately by `REA_NODE_VERSION`; the remaining variants keep apt Node). Check https://angular.dev/reference/versions before bumping either pin, and keep `NODE_VERSION` inside the pinned Angular major's supported range.
> - Run `which node` / `which ng` inside the container to confirm resolution against `/opt/node` — `/usr/bin/node` (apt Node) remains installed but unreferenced.
> - `/opt/node` is root-owned. For a runtime global npm install, use the absolute path `sudo /opt/node/bin/npm install -g <pkg>` — a bare `sudo npm install -g` silently resolves the apt npm at `/usr/bin/npm` instead, because the codeuser sudoers entry has no `secure_path` override and sudo falls back to Ubuntu's default, which excludes `/opt/node/bin`.
> - Mirrored in resources/tools/java-angular-notes.md (edit both)
