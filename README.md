# Claude Code / Pi / Codex / OpenCode & Serena Environment

A containerized development environment integrating an agent CLI, Anthropic's **Claude Code** (default), the **Pi** coding agent, OpenAI's **Codex** CLI or the **OpenCode** coding agent, with the **Serena** autonomous coding agent, supporting 15 domain-specific variants. The agent CLI is the *harness*, selected at build and launch with `--harness <name>`.

This project orchestrates an ephemeral runtime that provisions tool configuration, language servers, and authentication persistence automatically, eliminating environment drift between host and agent.

## Prerequisites

*   **Docker** (tested with Docker Engine 24+; Docker Desktop also works). On macOS (Apple Silicon): Colima or Docker Desktop plus a docker CLI that has the `compose` and `buildx` plugins, a VM with at least 4 CPUs and 8 GB (`colima start --cpu 4 --memory 8`), and projects under `$HOME` (or an added Colima mount whose `mounts:` list also names `$HOME`); see [Multi-user Linux and macOS](#multi-user-linux-and-macos)
*   **Internet access** at container startup — the init script clones configuration from GitHub (`largomodo/claude-config`) on first launch and pulls updates on subsequent launches
*   **Model provider credentials** — one credential for the provider you launch with (`anthropic` for Claude Code, `openrouter` for Pi and OpenCode, by default); see [Authentication](#authentication) below

## Core Components

*   **Base:** Ubuntu 26.04
*   **Runtime:** Python 3 (managed via `uv`); Temurin JDK 25 in the java, java-docker, java-angular, x86, snes, 68k, kicad and android variants
*   **Agent Stack:**
    *   **Claude Code:** CLI interface for Anthropic's models (harness `claude`, the default).
    *   **Pi:** `pi` CLI (npm `@earendil-works/pi-coding-agent`, pinned by `PI_VERSION` in `harness/pi/Dockerfile`) that reaches models through the provider chosen at launch, OpenRouter by default (harness `pi`).
    *   **Codex:** `codex` CLI (npm package, pinned by `CODEX_VERSION` in `harness/codex/Dockerfile`) that reaches models through the provider chosen at launch; `--provider` is required (harness `codex`).
    *   **OpenCode:** `opencode` binary from the GitHub release tarball, pinned by `OPENCODE_VERSION` and per-architecture SHA-256 values in `harness/opencode/Dockerfile`; it reaches models through the provider chosen at launch, OpenRouter by default (harness `opencode`).
    *   **Serena:** Autonomous agent acting as an MCP (Model Context Protocol) server.

## Variants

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

Default FQBN targets Optiboot-bootloader boards (most genuine Nanos); ATmegaBOOT
clones need the `cpu=atmega328old` variant -- see Troubleshooting's "arduino:
upload fails" entry.

Each image also ships a tool sheet (`resources/tools/`) delivered to every agent session inside the container by the harness (Claude Code imports it through `@claude-env.md`; Pi appends it to its system prompt; OpenCode reads it as `~/.config/opencode/AGENTS.md`).

## Usage

### 1. Authentication

The credential belongs to the selected provider (see `--provider` under Launch): `CLAUDE_CODE_OAUTH_TOKEN` for `anthropic`, `OPENROUTER_API_KEY` for `openrouter`.

Create a `.env` file in the project root (it is gitignored):

```bash
# .env
CLAUDE_CODE_OAUTH_TOKEN=your-token-here
```

`launch.sh` sources this file and passes the selected provider's variables into the container. You can also export a variable in your shell — shell-exported values take precedence over `.env`.

If no token is provided, Claude Code will prompt for interactive authentication on first launch.

**Pi** authenticates with an OpenRouter key instead:

```bash
# .env
OPENROUTER_API_KEY=your-key-here
```

`launch.sh --harness pi` forwards the key into the container; a shell-exported value wins over `.env`, as for the Claude token. Never run `/login` inside the container: the key arrives through the environment, and Pi has no permission layer, so every process in the container can read it. Set a spending limit on the key. `launch.sh` warns when the key is empty.

Pi has no image default model. With only `OPENROUTER_API_KEY` set, Pi starts on the `openrouter` provider; pick the model with `/model` (or `pi --model openrouter/<id>`). The choice persists per project in `.piproject/.pi/agent/settings.json`.

Variables read from `.env` (or the shell; a shell value wins). `launch.sh` forwards only the variables of the selected provider, by name (`-e NAME`), so no value appears on the `docker run` argument list. `.env.example` lists the same names with empty values; copy it to `.env`.

| Variable | Meaning | Used by |
| --- | --- | --- |
| `CLAUDE_CODE_OAUTH_TOKEN` | Claude subscription token | claude/anthropic |
| `GATEWAY_API_KEY` | The single bearer key of the company LLM gateway | claude/gateway |
| `GATEWAY_BASE_URL` | Gateway root, no trailing slash and no `/v1`; each harness appends its own suffix. Lives in `.env` only and is never printed | claude/gateway |
| `GATEWAY_MODELS` | Comma-separated model IDs served on the Chat Completions route | pi/gateway, opencode/gateway |
| `GATEWAY_MESSAGES_MODELS` | Comma-separated model IDs served on the Messages route | pi/gateway, opencode/gateway |
| `GATEWAY_CODEX_MODEL` | Model Codex uses on the gateway | codex/gateway |
| `GATEWAY_OPENCODE_MODEL` | Startup model OpenCode uses on the gateway, as `gateway/<id>` or `gateway-messages/<id>`; defaults to the first Messages ID, else the first Chat Completions ID | opencode/gateway |
| `GATEWAY_{FABLE,OPUS,SONNET,HAIKU,SUBAGENT}_MODEL` | Model per Claude Code role | claude/gateway |
| `OPENROUTER_API_KEY` | OpenRouter key | claude/openrouter, pi/openrouter, codex/openrouter, opencode/openrouter (required) |
| `OPENROUTER_{FABLE,OPUS,SONNET,HAIKU,SUBAGENT}_MODEL` | Model per Claude Code role; defaults to the `~anthropic/claude-*-latest[1m]` aliases | claude/openrouter |
| `OPENROUTER_CODEX_MODEL` | Model Codex uses on OpenRouter; defaults to the `~openai/gpt-sol-latest` alias | codex/openrouter |
| `OPENROUTER_OPENCODE_MODEL` | Startup model OpenCode uses on OpenRouter; defaults to `openrouter/~anthropic/claude-sonnet-latest` | opencode/openrouter |

`--provider` is command-line only and one provider applies per launch: no `.env` line selects it, and a launch never mixes providers.

#### Routing invariants

The provider decides which company receives the session's content, so selection is strict and routing is checked at every step:

- I1: only the selected provider's variables are named on `docker run`; a credential of another provider never reaches the container, whether it sits in `.env` (with or without `export`) or in the host shell.
- I2: no secret value appears on the `docker run` argument list; forwarding is `-e NAME` with the value exported.
- I3: the configuration the image writes selects the chosen provider. `provider_container_provision` is fatal on failure, so a launch whose provider configuration cannot be written stops instead of starting unrouted; a container with no resolvable provider exits (codex has no default provider).
- I4: the gateway URL appears in no tracked file and in no script output. State folders may contain it; each has its own `*` `.gitignore`.
- I5 (best effort): stored credentials or settings in the state folder that could outrank the forwarded ones are refused where the marker is reliable and the precedence is known, otherwise warned about.
- I6 (best effort): project files under `/workspace` that redirect the harness (`.claude/settings*.json` with `env.ANTHROPIC_*` or `apiKeyHelper`, `.pi/settings.json` with `defaultProvider`, a trusted `.codex/config.toml` with `model`, `/workspace/opencode.json`, `opencode.jsonc` and `.opencode/`) produce a warning for every provider, including the default. They are the user's files and are never refused or edited.
- I7: a launch without `--provider` never switches a project away from the provider it last used.

Accepted tradeoffs: an unknown variant is rejected only after the state folder has been created, so a mistyped variant leaves an empty `.<harness>project/` behind; the `/model` choice and resumable sessions persist across providers (Troubleshooting); traffic that carries no session content is out of scope and listed per harness below.

#### Network contact outside the selected provider

| Harness / provider | Switched off | Remains |
| --- | --- | --- |
| claude / anthropic | nothing | Anthropic's own update, telemetry and onboarding traffic |
| pi / gateway | `PI_OFFLINE=1`: Pi's own startup network operations | Nothing outside the gateway |
| pi / openrouter | nothing: Pi keeps network access for the model catalogue refresh | Pi's own update and package checks |
| codex / gateway, openrouter | `check_for_update_on_startup = false` and `[feedback] enabled = false` in the requirements file, `[analytics] enabled = false` in the seeded `config.toml` | Traffic carrying no session content that those switches do not cover |
| opencode / gateway | `OPENCODE_DISABLE_MODELS_FETCH=1` (catalogue fetch), `OPENCODE_DISABLE_AUTOUPDATE=1` and `update: disable` (update check), `share: disabled` | Web search, which goes to the third-party search provider OpenCode selects |
| opencode / openrouter | `OPENCODE_DISABLE_AUTOUPDATE=1` and `update: disable` (update check), `share: disabled` | The `models.opencode.ai` catalogue fetch (model metadata) and web search |
| claude / gateway, openrouter | `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`: telemetry and other non-essential requests. `tests/cell-request-shape.sh` checks that the session still reaches the endpoint with the flag set | Traffic carrying no session content that the flag does not cover; under openrouter, gateway model discovery stays on (`CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY=1`) |

#### Provider matrix

| Harness | anthropic | gateway | openrouter |
| --- | --- | --- | --- |
| claude | default | yes | yes |
| pi | - | yes | default |
| codex | - | yes (`--provider` required) | yes (`--provider` required) |
| opencode | - | yes | default |

The claude/gateway cell applies the OpenRouter guide's variables to the company gateway. That is an inference, validated by the request shape the stub gateway records and by the user's real-key session.

### 2. Build
Build the image using the host's UID/GID context: `build.sh` bakes the builder's UID and GID into `codeuser` (a UID or GID of 0 becomes 1000), so the builder needs no remap at launch; other users of the same image are remapped at start (see [Multi-user Linux and macOS](#multi-user-linux-and-macos)). `build.sh` needs the docker `compose` and `buildx` plugins and refuses to start without them. A single positional is the tag, not a variant: `./build.sh java` builds every variant with tag `java`; use `./build.sh latest java` for the java variant. On macOS only the variants of `darwin-variants.sh` build (`java`, `java-angular`); `build.sh` refuses any other before the first docker call, and without a variant it builds exactly those.
```bash
# Build the common image, the harness base image, then all 15 variants
./build.sh [--harness <name>] [tag]

# Same, for a single variant
./build.sh [--harness <name>] [tag] <variant>
```

`--harness` defaults to `claude`. The build has three steps: `Dockerfile.base` builds `agent-env-common:<tag>` (no harness), `harness/<name>/Dockerfile` builds `<name>-env-base:<tag>`, and the variant Dockerfiles build `<name>-env-<variant>:<tag>` FROM it (`BASE_IMAGE` build arg). The available harnesses are the directories under `harness/` that hold a `Dockerfile`; `./build.sh -h` lists them.

> **Note:** Java/JDT-LS versions are pinned once in `docker-compose.yml` (the `x-java-toolchain` anchor) for the three Java-bearing variants (`java`, `java-docker`, `java-angular`). Building `Dockerfile.java`, `Dockerfile.java-docker` or `Dockerfile.java-angular` directly with `docker build` fails the toolchain guard; use `./build.sh` (compose-driven), which supplies the required values. JDT-LS carries a pinned sha256 in the anchor, like Lombok, because the `.sha256` file on download.eclipse.org sits on the same origin as the tarball. The other JDK-bearing variants (`x86`, `snes`, `68k`, `kicad`) keep their Temurin pins as Dockerfile ARG defaults at the same JDK 25 build: the anchor is scoped to the three variants that also pin JDT-LS and Lombok, and extending it to all seven would remove the ARG defaults that let those four Dockerfiles build with a bare `docker build`. A JDK bump therefore edits the anchor and the ARG defaults in those four Dockerfiles. apt Maven on JDK 25 prints `sun.misc.Unsafe` WARNING lines from its bundled guava; they are cosmetic. apt Maven also pulls `openjdk-25-jre-headless` into `/usr/lib/jvm`; the Temurin JDK at `/opt/java/openjdk` stays the only javac JDK because `ENV PATH` puts its `bin` first, so `java` resolves to Temurin.

> **Note:** The java-angular variant also pins `NODE_VERSION` and `ANGULAR_CLI_VERSION` in its own service args (outside the shared anchor); a bare `docker build` on `Dockerfile.java-angular` fails those guards too.

> **Note:** The arduino variant pins `ARDUINO_AVR_CORE_VERSION` in its own service args; a bare `docker build` on `Dockerfile.arduino` fails that guard too. Its `arduino-cli` comes from apt and trails the upstream release train (Ubuntu update tracking, no checksum/ARG plumbing), and the image is roughly 775 MB larger than base (pinned core with its bundled avr-gcc/avrdude plus package + library indexes ~335 MB, apt AVR toolchain/avrdude/simavr/minicom ~440 MB) so sketch compilation works offline (also stated in the Dockerfile.arduino header; edit both).

> **Note:** Version pins and digests live in `docker-compose.yml` (or a variant Dockerfile ARG default). The shared install scripts in `resources/snippets/shared/` receive them as positional arguments and own the URL templates, so a bump edits one pin and the procedure exists once. Every remote artifact a variant Dockerfile installs is sha256-verified unconditionally; an empty digest fails the build at a guard `RUN` before any download.

> **Note:** The kicad variant pins `FREEROUTING_VERSION` and `FREEROUTING_SHA256` in its own service args; a bare `docker build` on `Dockerfile.kicad` fails that guard too. Likewise the Ghidra pins (`x-ghidra-toolchain`: version, date, sha256) for x86, snes, 68k and android, the REA pins (`x-rea-toolchain`: `REA_VERSION` and `REA_NODE_VERSION`, the Node REA runs on) for x86, 68k and android, and the SNES module tags (`SNES_LOADER_REF`, `GHIDRA_65816_REF`) in the snes service args: the install scripts exit 2 on an empty argument, so a bare `docker build` on those Dockerfiles fails before any download.

> **Note:** The android variant keeps its Temurin pins as Dockerfile ARG defaults like x86 (the five ARG-default Dockerfiles are x86, snes, 68k, kicad and android; eight variants bake a JDK). Its Android pins (JADX, Apktool, SDK zips, Frida, mitmproxy, blutter, Cpp2IL, Il2CppDumper, each with a sha256 where downloaded) live in the android service args of docker-compose.yml, and a bare `docker build` on `Dockerfile.android` fails its guard. **Licensing:** the SDK zips come from dl.google.com under the Android SDK License, so `claude-env-android` images are for local use and are never pushed to a public registry. REA's Frida module is fetched by npm as a prebuilt native binding from GitHub without sha verification (pre-existing in x86/68k before its deletion, kept in android).

### 3. Launch
Mount a local project directory to the container's workspace:
```bash
./launch.sh [--harness <name>] [--provider <name>] [--raw-io] [--kmod] [--pci-device <bdf>] [--usb-disk <vid:pid>] <variant> /path/to/your/project [tag]
```

`--harness <name>` (default `claude`) selects the image family `<name>-env-<variant>` and the state folder `.<name>project/`; like `--raw-io` it is command-line only, so a `HARNESS` line in `.env` cannot redirect a launch. Pi: `./launch.sh --harness pi <variant> /path/to/your/project`.

`--provider <name>` selects the model provider for the session, independently of the harness. A provider is a file `harness/<harness>/providers/<name>.sh`; `claude` defaults to `anthropic` and `pi` to `openrouter`, and a harness without a default provider requires `--provider`. Like `--harness` it is command-line only: a `PROVIDER` line in `.env` is ignored, because the provider decides which company receives the session's content. The same reason makes provider provisioning fatal (a failed write stops the launch, never falls back to another provider) and gives codex no default provider, so it always requires `--provider`. A launch without `--provider` never switches a project away from the provider it last used: `launch.sh` compares the harness default with `<state folder>/.claude-env-provider` and refuses on a mismatch, naming the `--provider` to pass. The launch summary prints a `Provider:` line after `Harness:`.

`--raw-io` adds `CAP_SYS_RAWIO` to the container (`--cap-add SYS_RAWIO`) so tools can use `ioperm`/`iopl` and `inb`/`outb` on host I/O ports, for example uCON64 on a PCI/PCIe parallel card. It is named for the capability, not the device: `--parallel-port` would understate what `CAP_SYS_RAWIO` grants and imply `/dev/parport*` passthrough, which does not happen. It is off by default, applies to every variant, and is accepted in any position (`--` ends option parsing; a host path beginning with `-` needs it). It is a command-line flag only, with no `.env` or environment equivalent, because `launch.sh` sources `.env` and a switch there could stay on unnoticed. The capability sits in the bounding set only, so run the tool through `sudo` (`sudo ucon64 ...`); `codeuser` itself has no effective capability. Port I/O needs no `/dev` node, and Docker's default seccomp profile admits `ioperm`/`iopl` once `CAP_SYS_RAWIO` is present, so no seccomp, AppArmor or `--privileged` relaxation is added. It requires a rootful Docker daemon on the host and a host kernel without lockdown; `launch.sh` warns about either condition and still launches, because `DOCKER_HOST` may name a different machine than the one it inspects. **Security consequence:** anything in the container that can use `sudo`, including an agent, can then write host I/O ports and hang or compromise the host. Launch with the flag only for sessions that need it. The container receives `CLAUDE_ENV_RAW_IO=true|false`, set at launch only: it must not appear in a tool-sheet `## Environment` table, because `check-tools.sh` runs at build time, where it is unset, and would fail the build. The base tool sheet (`resources/tools/base.md`) deliberately omits the variable: its token cap leaves no room, so agents learn about the switch from this README and not from the sheet; do not add a bullet there. Capabilities are fixed at container creation, so enabling it later means relaunching.

#### `--kmod` and `--pci-device` (c-kmod variant)

The `c-kmod` variant builds an out-of-tree kernel module against the host's running kernel and, on request, loads it and tests it against real hardware. It was written for the [sc0710](https://github.com/Nakildias/sc0710) driver of an Elgato 4K60 Pro MK.2 capture card; the driver checkout is the project directory. Both options are accepted only with `c-kmod`, in any position, and only on the command line (never `.env`). They, the header mounts and the device lookups read the machine `launch.sh` runs on, so the Docker daemon must be local and rootful.

```bash
./launch.sh c-kmod ~/src/sc0710                                       # build only
./launch.sh --pci-device 0000:01:00.0 c-kmod ~/src/sc0710             # build + capture from the card
./launch.sh --kmod --pci-device 0000:01:00.0 c-kmod ~/src/sc0710      # build + load/unload + capture
```

- **Always (c-kmod):** `/lib/modules/$(uname -r)`, the header directory its `build` link resolves to and the common header directory are bind-mounted read-only, so the module builds against the running kernel and the image is not tied to one kernel ABI. A host without headers gets a warning at launch.
- **`--pci-device <bdf>`** (one per launch; find the address with `lspci -D`) passes the V4L2 (`/dev/video*`) and ALSA (`/dev/snd/*`) nodes that belong to that PCI device, as they exist at launch. Nothing else is exposed: no webcam, no other sound card. `codeuser` reaches them through the `video` (44) and `audio` (29) groups, which match on Debian/Ubuntu hosts.
- **`--kmod`** adds `CAP_SYS_MODULE` and `CAP_SYSLOG`, a writable bind of `/sys/module` and `--security-opt apparmor=unconfined` (Docker's AppArmor profile denies writes under `/sys` by path). With `--pci-device` it also adds cgroup rules for the V4L2 (81) and ALSA (116) character majors, so `kmod-nodes` can recreate the card's nodes after a reload. Use through `sudo`. The container is told through `CLAUDE_ENV_KMOD` and `CLAUDE_ENV_PCI_DEVICE`.

**`--kmod` makes root in the container root on the host.** It can load any code into the host kernel, unload any idle host module, write any module's writable parameters and create a node for any V4L2 or ALSA device. Compared with `--privileged` the only difference is accident prevention: the rest of `/sys` (power state, the PCI device's `remove`/`reset`/`config`), `/proc/sysrq-trigger` and raw disks stay out of reach. Anything able to `sudo` in the container, an agent included, has these powers, which is why the flag is per-launch and announced at start. Before using it:

- A faulty module hangs or panics the host and can corrupt memory. Save your work on the host first. An oops without a panic leaves the host running with a module that cannot be unloaded until reboot. Unless the host has a crash kernel loaded (`kdump-config status`), no dump is written; the evidence is `sudo dmesg` while the host still runs and `journalctl -k -b -1` afterwards (persistent journal). SysRq `s`, `u`, `b` is the keyboard way out of a hung desktop.
- The sc0710 driver writes the card's EEPROM (EDID). A bug there, or a wrong `edid=` parameter, survives a reboot. Make the first load of a session the commit matching the driver installed on the host, not newer untested code.
- An IOMMU limits the card's DMA to pages the driver mapped; it does not make a driver bug safe.
- The driver's `make load` runs `dmesg -c`, clearing the host's kernel ring buffer including the trace of an earlier oops.
- PipeWire/WirePlumber on the host holds the card's nodes open, so `rmmod` fails until it is stopped **on the host** (the container cannot do it): `systemctl --user stop pipewire.socket pipewire-pulse.socket wireplumber pipewire`, check that `cat /sys/module/sc0710/refcnt` reads 0, and start the same units again afterwards. This stops desktop audio for the duration.
- A dev load uses none of the options the host keeps in `/etc/modprobe.d/sc0710.conf`; pass them with `make load LOAD_ARGS="..."`. A host reboot (or `sudo sc0710-cli --restart` on the host) brings back the installed driver.

The reload loop inside the container is `make && make unload && make load && kmod-nodes`; `kmod-compdb` writes a `compile_commands.json` for clangd/Serena after the first `make`. Details are in `resources/tools/c-kmod-notes.md`, which mirrors this section and the `c-kmod:` Troubleshooting entries (edit both).

#### `--usb-disk` (fnirsi1013d variant)

The `fnirsi1013d` variant is for firmware work (analysis, backup, upgrade) on the FNIRSI-1013D tablet oscilloscope, an Allwinner F1C100S device that shows up as a USB mass-storage disk reporting USB ID `0483:5720` ("F1C100S XiaoTaoQi Disk", about 922 MiB, one FAT partition). `--usb-disk <vid:pid>` hands that one disk to the container for raw read/write. It is accepted only with `fnirsi1013d`, in any position, and only on the command line (never `.env`). The lookup reads the machine `launch.sh` runs on, so the Docker daemon must be local and rootful.

```bash
./launch.sh fnirsi1013d ~/re/fnirsi-1013d                      # image files only
./launch.sh --usb-disk 0483:5720 fnirsi1013d ~/re/fnirsi-1013d # plus the device's disk as /dev/usbdisk
```

- **How the disk is found:** by USB vendor:product ID through sysfs, never by `sdX` letter. Inside the container the whole disk is always `/dev/usbdisk` and partition *n* is `/dev/usbdisk<n>`. Plug the device in before launching; the nodes are a snapshot taken at container start.
- **What is granted:** `--device` for the disk and each of its partitions, which adds a cgroup rule for exactly those device numbers. No capability, no `--privileged`, no wildcard over the `sd` major, so no other disk of the host can be reached or have a node created for it. The nodes are passed `:rw`, without `mknod` permission. `codeuser` opens them through the `disk` group (GID 6 on Debian/Ubuntu hosts and in the image); `sudo` is not needed, and the group is a convenience rather than a barrier, since root in the container opens them regardless.
- **Refusals:** the launch stops when no disk with that ID is plugged in, when two USB devices report it (`0483:5720` is ST's generic mass-storage ID; unplug one), when one device exposes several disks (a multi-slot card reader) and it is not exactly one of them that holds a medium, or when the host uses the disk or one of its partitions: mounted, held by LUKS/LVM/md, or active swap. A rootless or userns-remapped Docker daemon is refused too: it cannot pass a host disk. The last group matters most: a raw write under a mounted filesystem corrupts it, and desktop sessions auto-mount the FAT partition on plug-in. Unmount with `udisksctl unmount -b /dev/sdX1`.
- **Install the udev rule:** the check is a snapshot. It sees only the mount namespace `launch.sh` runs in (not a mount made inside a toolbox or sandbox), does not notice a loop device set up on the disk, and cannot stop a later mount. The host's udev usually re-reads the partition table when a writer closes the whole disk, and a desktop automounter may then mount the partition while the container is still working. `resources/udev/99-usb-disk-noautomount.rules` (install once, see `resources/udev/README.md`) marks the device as not to be auto-mounted, which udisks2 clients such as GNOME's gvfs honour; `launch.sh` warns when the disk carries no such opt-out.
- **During the session:** do not mount the disk on the host, and relaunch after any unplug, re-plug or device reset. The container's nodes stay bound to the kernel's device numbers, which after a re-plug belong to nothing or, if another disk was plugged in meanwhile, to that disk.
- **Limits:** the container cannot `mount` or use loop devices (no `CAP_SYS_ADMIN`); FAT is read and written with mtools on the raw node. For the same reason the container cannot re-read a rewritten partition table; the host usually does it once the writer closes the disk, after which the partition nodes may be stale: re-plug and relaunch. The whole disk and a partition have separate kernel caches and `sync` does not reconcile them: after writing through one node, read through the other only with direct I/O (`dd iflag=direct`), or stay on one node. Vendor SCSI commands (SG_IO beyond the standard set) additionally need `--raw-io`, `sudo` and `sg3-utils`, which is not in the image. The USB bus is not passed, so `sunxi-fel` cannot reach a device in FEL mode.

Anything in the container, an agent included, can overwrite the whole disk. Take an image first (`dd if=/dev/usbdisk of=disk-orig.img bs=4M status=progress`, then `sha256sum` it) and keep an untouched copy. `echo $CLAUDE_ENV_USB_DISK` inside the container prints the ID it was launched with. Recipes are in `resources/tools/fnirsi1013d-notes.md`, which mirrors this section and the `fnirsi1013d:` Troubleshooting entries (edit both).

On startup, the container:
1. Runs the harness's provisioning (claude: pulls claude-config from GitHub; pi: creates `~/.pi/agent`)
2. Configures Serena with sensible defaults
3. Auto-detects your project language (varies by variant) and indexes it
4. Registers Serena as an MCP tool through the harness
5. Delivers the container tool sheet (claude: `~/.claude/claude-env.md`; pi: `~/.pi/agent/APPEND_SYSTEM.md`)

Once ready, you can interact via:
*   **Interactive Shell:** The container drops you into `bash`.
*   **Agent CLI:** Run `claude` (or `pi` under `--harness pi`, `codex` under `--harness codex`, `opencode` under `--harness opencode`) to start a session. Serena is already registered as an MCP tool.

The Serena web dashboard is available at the host loopback port printed at launch (`http://localhost:24282/dashboard/` when 24282 is free). It listens on 0.0.0.0 inside the container (`launch.sh` publishes it on host loopback at the first free port from 24282, printed at launch together with the URL; `CLAUDE_ENV_PORT_24282` pins it) and Serena runs with the REPL agent interface, so it exposes exactly two tools, `mcp__serena__serena_repl` and `mcp__serena__initial_instructions`; every operation is a facade method inside REPL code (`s.lsp.find_symbol`, `s.edit.replace_content`, ...), and per-operation names such as `mcp__serena__find_symbol` do not exist. The claude-config agents and conventions are written for this interface.

> **Important:** Inside a claude-harness container, `claude` is aliased to `claude --dangerously-skip-permissions`, which skips all tool permission prompts. This is intentional for unattended agent workflows but means Claude Code will execute file edits, shell commands, and other tools without asking for confirmation.

> **Important:** Always stop the container with `docker stop`, not `docker kill`. On first launch, session credentials are saved via an EXIT trap that only fires on graceful shutdown. Using `docker kill` (SIGKILL) bypasses the trap and your credentials won't be persisted.

> **Note:** One container per project at a time. Concurrent bind mounts to the same `.<harness>project/` directory can corrupt state, and every container publishes the Serena dashboard on host loopback, taking the next free port when 24282 is busy, so a second launch gets a different port (the launch summary prints it). Different harnesses use different state folders (`.claudeproject`, `.piproject`) but still share `.ghidra-projects` (work product, not harness state).

> **Note:** Published ports bind `127.0.0.1` and take the first free host port from the nominal one upward (probed on the IPv4 and IPv6 loopback). `CLAUDE_ENV_PORT_<container-port>` (24282, 8080, 4200, 5005; shell or `.env`, the shell wins) pins a host port; an invalid pin refuses the launch. `CLAUDE_ENV_PUBLISH_ADDRESS` (an IP literal) replaces `127.0.0.1` for the app ports 8080 and 4200 only, with a warning when it is not loopback; the dashboard and JDWP 5005 stay on loopback, and `0.0.0.0` is the only LAN value that works on Colima. android's 8080 is fixed on `127.0.0.1` (adb reverse pairs it): it is never shifted and a busy host 8080 stops the launch. Inside the container `CLAUDE_ENV_HOST_PORTS` lists the mappings (`24282=24283 8080=8081`); it is launch-time only. Two launches that probe the same port at the same moment can collide: docker run then exits 125 and the launcher prints a relaunch hint.

> **Note:** The java-docker variant publishes host ports `8080` and `5005` (Quarkus dev mode and the Java debugger) on host loopback. A busy port is replaced by a free one, so two java-docker instances at once do not collide; the launch summary and `CLAUDE_ENV_HOST_PORTS` list the mappings, and `CLAUDE_ENV_PORT_<n>` pins a host port.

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

## Supported Languages

Each variant auto-detects source files on startup and initializes the Serena project index. Detection uses first-match-wins — in a multi-language project, only the first detected language is indexed. Binary analysis variants (x86, snes, android) skip Serena project creation. The java-angular variant is an exception: it collects every detected language into one polyglot Serena project instead of stopping at the first match.

Detection order varies by variant — see the Variants table above.

If no source files are detected, or you need a different language than the one auto-detected, create the project manually:
```bash
serena project create --language <lang> --index
```
> **Note:** For java/c/c-pico/c-kmod/68k/arduino/fnirsi1013d variants, if indexing fails with a timeout error on first use, run `serena project index` again — LSP servers require a warm-up period on first launch.

> **Note:** For the gowin variant, Serena detects Python helper/testbench scripts only. No Verilog LSP is available; use Gowin EDA or Yosys directly for HDL synthesis and simulation.

> **Note:** For the java-angular variant, Serena detects all present languages (java, angular, python) and creates a single polyglot project (`.<harness>project/serena/project.yml` lists all of them, never listing typescript alongside angular). A warning prints at init if Angular source is present without `node_modules`.

## Persistence

All mutable state lives in one state folder per harness at the workspace root: `.claudeproject/` for claude, `.piproject/` for pi, `.codexproject/` for codex, `.opencodeproject/` for opencode (`.<harness>project/` in general; gitignored). Every cache below is per folder, so the same project launched under both harnesses keeps two independent sets. `.ghidra-projects/` is shared across harnesses on purpose: it holds Ghidra analysis work product (the project's own artifacts), not harness state, so it sits outside `.<name>project/`. Configs, credentials, and caches survive container restarts as long as the same host directory is mounted.

What is persisted:
- **Claude Code config** (`~/.claude/`, claude harness; `.claudeproject/.claude`) — settings, prompts, MCP registrations. Note: `settings.json` here is per-project and not part of the pulled config repo; container-wide defaults live in the image's managed settings file instead (see Configuration below).
  `~/.claude/claude-env.md` is regenerated from the image on each launch and is not part of the pulled config repo.
- **Serena data** (`~/.serena/`, `$SERENA_HOME`) — configuration, logs, language-server downloads and global memories; downloads happen once per project checkout, not once per launch. `serena_config.yml` is regenerated from the image on each launch, so dashboard edits do not persist
- **Serena project data** (`.<harness>project/serena/`) — project.yml, memories and cache for the mounted project; a project that already has a `.serena/` directory keeps using it. Memories kept here are not shared through the project's repository. `init-workspace.sh` writes `.<harness>project/.gitignore` (`*`) whenever it is missing, and moves the `.serena/logs` directory that Serena's indexing step creates in the project root under `.<harness>project/serena/` unless a legacy `.serena/project.yml` exists
- **Maven cache** (`~/.m2/`) — downloaded dependencies (java, java-docker, and java-angular variants)
- **npm cache** (`~/.npm/`) — downloaded packages (java-angular variant), makes `npm ci` after the first fast and network-independent
- **Arduino sketchbook** (`~/Arduino/`) — libraries from `arduino-cli lib install` (arduino variant)
- **blutter cache** (`~/.cache/blutter`) — Dart SDK builds per target Dart version (android variant), multi-GB; delete `.<harness>project/blutter` to reclaim
- **KiCad 3D models** (`/usr/share/kicad/3dmodels`) — kicad variant; models fetched by `kicad-3dmodels`; delete `.<harness>project/kicad-3dmodels` to reclaim
- **KiCad MCP data** (`~/.local/share/kicad-mcp`) — kicad variant; JLCPCB parts database (download about 436 MB; converted `jlcpcb_parts.db` measures 436 MB, 607,566 parts), never baked; delete `.<harness>project/kicad-mcp` to reclaim or force a fresh catalog
- **Docker image storage** (`~/.local/share/docker/`) — inner Docker daemon's data-root (java-docker variant only); persisted so Testcontainers/Dev Services image pulls (postgres, kafka, ryuk, etc.) survive a relaunch, unlike image-dev's ephemeral inner storage
- **Shell history** (`~/.bash_history`)
- **Claude Code credentials** (`~/.claude.json`, claude harness) — API tokens and onboarding state
- **Provider marker** (`.claude-env-provider` in each state folder) — the provider the last launch provisioned; `launch.sh` reads it for the last-provider guard and `init-workspace.sh` rewrites it after provisioning
- **Gateway URL** — a state folder may contain the gateway URL (for example the `models.json` of Pi); each state folder carries its own `*` `.gitignore`, so it never reaches the project repository
- **Codex state** (`~/.codex/`, codex harness; `.codexproject/.codex`) — `config.toml` is seeded once (approval policy never, sandbox danger-full-access, analytics off) and is the user's afterwards; `AGENTS.md` is regenerated from the image on each launch; the provider definition (and with it the gateway URL) is not in the state folder: under design R it is written to the container's `/etc/codex/requirements.toml` on every launch
- **OpenCode state** (`~/.config/opencode`, `~/.local/share/opencode`, `~/.local/state/opencode`, opencode harness; the three mounts under `.opencodeproject/.opencode/`) — `opencode.db` in the data directory holds sessions and saved credentials; `AGENTS.md` is regenerated from the image on each launch. The cache directory is not persisted, and the system file `/etc/opencode/opencode.json` (routing, provider policy, MCP registrations) lives in the container and is rewritten on every launch, so the gateway URL never enters the state folder
- **Pi state** (`~/.pi/`, pi harness; `.piproject/.pi`) — sessions, settings (including the persisted `/model` choice), MCP registrations and the tool sheet `agent/APPEND_SYSTEM.md`, regenerated from the image on each launch

Not persisted on purpose: the REA skill under `~/.claude/skills/reverse-engineer-anything` (`~/.pi/agent/skills/` under pi) (x86, 68k, android) is re-copied from the image on every launch so it always matches the baked REA version, and REA's own cache/state under `~/.rea` is ephemeral (every analysis session is an ephemeral Ghidra project anyway).

## Pi harness notes

- Pi reaches models through `gateway` or `openrouter` (default); see Authentication for the variables and `/model`.
- The `gateway` entry in `~/.pi/agent/models.json` is image-owned and regenerated on every launch, so edits there are overwritten. Tune models in `~/.pi/agent/gateway-model-overrides.json` instead: an object keyed by model ID, merged over each generated entry. Pi's defaults are conservative: 128k context and no reasoning until an override sets them.
- The key is never written to the state folder: `models.json` holds the literal string `$GATEWAY_API_KEY`. A broken `models.json` stops a gateway launch and only warns under openrouter; a model ID listed in both `GATEWAY_MODELS` and `GATEWAY_MESSAGES_MODELS` is an error.
- On a provider switch Pi's `settings.json` `defaultProvider`/`defaultModel` are handled so a stale default does not point at a provider the session is not using; pick the model again with `/model`.
- A5 result (stub gateway): the anthropic-messages base URL is the gateway root without `/v1` and Pi then POSTs `/v1/messages`; `authHeader` is true for both routes. The Chat Completions route sends only `Authorization`; the Messages route also sends `x-api-key` (Pi's Anthropic client sets it from the same gateway key). The gateway receives the key in both headers, so `tests/cell-request-shape.sh --model <messages ID> pi gateway` requires `Authorization` on that route and allows `x-api-key`; every other cell still requires its absence.
- Pi has no permission layer: it runs every tool call without confirmation, and the OpenRouter key is readable by every process in the container. Use a key with a spending limit.
- A trusted project's own `.pi/APPEND_SYSTEM.md` replaces the image's tool sheet, and a `serena` entry in the project's `.pi/mcp.json` replaces the registered one; `init-workspace.sh` warns at launch when either exists.
- Pi also reads a project's `CLAUDE.md` and `AGENTS.md` as context files.
- REA (x86, 68k, android) and the kicad MCP server register under Pi, but their skills and workflows were written against Claude Code; treat them as best-effort.
- The x86, 68k, android and java-angular variants put `/opt/node` (Node 24) first on PATH, so Pi runs on Node 24 there and on the apt Node 22 elsewhere. One `.piproject` shared across variants therefore sees mixed Node majors; Pi tolerates this, but native npm dependencies in its state would not.
- Serena runs with `harness/pi/serena-context.yml` (Serena ships no Pi context) and registers with direct tool exposure.

## Codex harness notes

- Start with `./launch.sh --harness codex --provider gateway <variant> /path/to/your/project` (or `--provider openrouter`); the harness has no default provider, so `--provider` is required and the image sets no `CLAUDE_ENV_DEFAULT_PROVIDER`.
- **Requirements file routing.** Verified against `CODEX_VERSION` 0.179.0 with a stub gateway in a throwaway container: Codex reads `/etc/codex/requirements.toml` on Linux, and `model_provider` and `[model_providers.*]` there are honoured by `codex exec`, `codex exec resume --last` and `env -i HOME=$HOME PATH=$PATH GATEWAY_API_KEY=x codex exec ...`, each recording `POST /v1/responses` with an `Authorization` header; with the file moved away the same command fails with "Not logged in" instead, so the file is what routes. The image makes `/etc/codex` owned by codeuser and `codex_write_provider` rewrites the file on every launch (temp file and rename), so every way of starting Codex is routed without a wrapper, `cli_auth_credentials_store = "ephemeral"` keeps a stored login out, and the gateway URL stays out of the state folder. Because the requirements file reaches every invocation, no profile file or `codex` wrapper is shipped. Every provider value written into the file passes `codex_toml_string`, which refuses a double quote, a backslash or a newline (the message names the field, never the value), so a `.env` value cannot break out of its TOML string.
- **Model default.** Codex 0.179.0 ignores a model placed in the requirements file (`[models.new_thread]` or a top-level `model`) and falls back to its built-in default, so `codex_write_provider` writes `model = "<id>"` to the system `/etc/codex/config.toml` on every launch. That layer sits below the user's `~/.codex/config.toml`, so a `model` set there, or `codex -m <id>`, wins; the provider stays enforced either way.
- **OpenRouter.** `--provider openrouter` needs `OPENROUTER_API_KEY` and uses OpenRouter's Responses route (`https://openrouter.ai/api/v1`) with the `~openai/gpt-sol-latest` alias unless `OPENROUTER_CODEX_MODEL` names another model. Checked with a real key against 0.179.0: `codex exec` answers, runs a shell tool call and `codex exec resume --last` continues the session. Codex has no metadata for alias IDs and prints "Model metadata ... not found. Defaulting to fallback metadata"; a versioned ID in `OPENROUTER_CODEX_MODEL` that Codex knows avoids it. OpenRouter answers 402 when the key's balance cannot cover the output tokens a request may use; a key limited to 1 USD hit that on an expensive model (65,536 tokens requested) and not on the default alias. There is no stub request-shape test for this cell because its URL is fixed.
- Codex runs with no sandbox of its own: the container is the sandbox. `config.toml` is seeded once with approval policy `never`, sandbox `danger-full-access` and `[analytics] enabled = false`, and is the user's afterwards; provider keys and URLs never go into it. Sandbox check: inside the unprivileged container `codex sandbox linux -- <cmd>` fails with `bwrap: No permissions to create a new namespace`, so Codex's own `workspace-write` sandbox cannot run there; a user who wants it sets `sandbox_mode` in their own `config.toml` on a host that allows user namespaces.
- Behaviour of 0.179.0 the harness relies on: `codex mcp add` replaces an existing entry (`harness/codex/container.sh` runs `codex mcp remove`, which returns 0 when nothing is registered, then `codex mcp add`) and works before any login; the global instructions file is `~/.codex/AGENTS.md` (its content reaches the request body); user skills in `~/.codex/skills` are listed to the model; `npm install -g --ignore-scripts @openai/codex` yields a working `codex --version`; `codex exec` outside a git repository refuses to run without `--skip-git-repo-check`, which `tests/cell-request-shape.sh` passes.
- Serena registers with `codex mcp add` (written into the user's `config.toml` as an `mcp_servers` table); the exposure argument has no Codex equivalent and is ignored. Bundled skills are copied to `~/.codex/skills` on every launch.
- A project's `.codex/config.toml` that sets `model` overrides the model chosen for the provider; `container.sh` warns about it.


## OpenCode harness notes

- Start with `./launch.sh --harness opencode <variant> /path/to/your/project` (provider `openrouter`, which needs `OPENROUTER_API_KEY`) or `--provider gateway`.
- **System file.** Routing, the provider policy, permissions and MCP registrations live in the container-local `/etc/opencode/opencode.json`, which OpenCode merges over the user and project layers with the highest precedence. It is owned by codeuser and rewritten on every launch, so it protects against accidents, not against the user (codeuser has sudo), the same stance as Codex's requirements file. The user's `~/.config/opencode` is never edited: the gateway URL stays out of the state folder and no provider state goes stale across a provider switch. Provision, provider and MCP steps all write through one merge helper, so each keeps the others' keys.
- **Provider policy.** The provider step denies `provider.use` for every provider and allows exactly the IDs it wrote (`gateway` and `gateway-messages` under gateway, `openrouter` under openrouter). Saved accounts of other providers in `opencode.db` become unusable without the host inspecting the database. The openrouter entry pins `https://openrouter.ai/api/v1` and `{env:OPENROUTER_API_KEY}`; the system file holds only `{env:NAME}` substitutions, never a key value.
- **Gateway routes.** `gateway` uses the OpenAI-compatible package on `GATEWAY_BASE_URL` + `/v1` for `GATEWAY_MODELS`; `gateway-messages` uses the Anthropic-compatible package for `GATEWAY_MESSAGES_MODELS`. An OpenCode provider has one package, so each route is its own provider, and the model selector prefix picks the route. An ID in both lists is an error, as for pi. Gateway models carry no context or output limits.
- **Model.** The model in the system file is the startup default; a resumed session's model wins. An explicit `GATEWAY_OPENCODE_MODEL` or `OPENROUTER_OPENCODE_MODEL` whose prefix is not an allowed provider ID stops the launch, naming the variable.
- **Shared server.** `opencode service set disabled true` runs on every launch and a failure stops it: a shared per-user server would not inherit the shell's environment, so the forwarded key would be invisible.
- **Project configuration.** A project's `opencode.json`, `opencode.jsonc` and `.opencode/` are read, and `container.sh` warns when one exists. The policy and the provider-level `settings.baseURL` and `package` keep routing intact (verified against v2.6.7). On an allowed provider a project file can still set provider-level and model-level `headers`, and a model-level `settings.baseURL` or `package`, which redirects that model's requests, key included. This is an accepted limit.
- **Permissions and search.** Every tool runs without asking, including reads of `.env` files, and web search is allowed. Unlike claude, where WebFetch is denied, search contacts a third-party provider; the container is the boundary.
- **Serena.** Serena starts with `harness/pi/serena-context.yml` and is registered with Code Mode off, so its tools are on the native tool list; the first message may go out before Serena's tools are listed.
- **Terminal.** `TERM=xterm` gives an approximate theme.
- **Verified behaviour (v2.6.7, linux release tarball, checked against `tests/stub-gateway.py`).**
  - `opencode --version` prints `opencode v2.6.7` offline and creates `~/.cache/opencode` plus files under the three mounted leaf directories; the Dockerfile removes the cache directory and empties only those leaves.
  - `opencode service set disabled true` writes `~/.config/opencode/service.json`; the TUI then starts a private child server that exits with it, and `{env:...}` keys reach that server.
  - `policies` is an array of `{action, resource, effect}` rules, the last match wins; `permissions` and `policies` in the system file append after the defaults, which overrides the default `ask` rules for `.env` reads. The built-in browser tool stays denied.
  - The `gateway-messages` provider authenticates with an `authorization` header only, at `<base>/v1/messages`.
  - A fresh state folder shows no trust, theme or onboarding prompt. Without a `model` key the TUI preselects a free catalogue model, so the system file always sets one.
  - `opencode mcp list` does not show servers defined only in the system file; use `opencode debug config` to inspect them.

## Troubleshooting

**Serena tools don't appear in the agent (Claude Code or Pi)**
The MCP registration runs on every launch (remove-then-add, so it converges after an image upgrade) but suppresses errors. Under the REPL agent interface Serena exposes only `mcp__serena__serena_repl` and `mcp__serena__initial_instructions`, so a tool list or allowlist that expects per-operation names such as `mcp__serena__find_symbol` shows none of them even when registration succeeded; `/mcp` should list the two REPL tools. If `/mcp` shows Serena as failed, run `mcp-reregister` in the container (the same registration pass the entrypoint runs, through the harness hook) and reload the session.

**launch.sh refuses: the project last ran under another provider**
A launch without `--provider` uses the harness default. When `<state folder>/.claude-env-provider` names a different provider, `launch.sh` stops before creating anything and prints the `--provider` to pass. Pass `--provider <name>` to keep the last provider, or to switch on purpose.

**launch.sh refuses: image label missing or different**
Each harness image carries `LABEL claude-env.provider-api=1` and `launch.sh` holds the same number (`PROVIDER_API`). A different value, or a missing label on a non-default provider, stops the launch with the rebuild command; images built before the provider mechanism need one rebuild (`./build.sh --harness <name>`).

**Container exits: "no model provider selected"**
The image has no default provider (codex) and the container was started without `CLAUDE_ENV_PROVIDER`, for example by plain `docker run`. Start it with `./launch.sh --harness <name> --provider <name> <variant> <dir>`.

**Container exits: "provider '<name>' is not in this image"**
The image lacks `/usr/local/share/claude-env/providers/<name>.sh`: it was built before that provider file existed. Rebuild with the command the message prints (`./build.sh --harness <name> <tag> <variant>`).

**Which provider is a running container using?**
Run `echo $CLAUDE_ENV_PROVIDER` in the container; the Workspace Ready banner prints the same value and `.claude-env-provider` in the state folder records it.

**claude/gateway or claude/openrouter refuses: a stored credential would outrank the token**
`launch.sh` refuses when `.claudeproject/.claude/.credentials.json` holds a stored login (`claudeAiOauth`), or when the stored settings (`.claudeproject/.claude/settings.json`, `settings.local.json`) set `ANTHROPIC_*` or an `apiKeyHelper`: Claude Code could send the session through that credential instead of the bearer token. Ways out: remove the stored login (`/logout` under `anthropic`, then relaunch), delete the offending settings keys, or use a fresh state folder. Project settings under `/workspace/.claude` only warn. The login refusal is kept as an error: token-only use writes no stored login, and the stub run cannot show which credential wins when both are present.

**After switching provider: model and session state**
The `/model` choice and resumable sessions persist in the state folder across providers. Pick the model again after a switch, and do not `--resume` a session started under another provider. `/fast` needs versioned model IDs.

**Onboarding with only a gateway token**
Claude Code's onboarding and the `.claude.json` first-launch handoff are expected to work unchanged when `ANTHROPIC_AUTH_TOKEN` is the only credential. Only an interactive first launch exercises them, so the stub run (`claude -p`) cannot confirm it: it is a manual check on a fresh state folder. If onboarding blocks the session, the remedy is a `provider_container_provision` in the gateway and openrouter provider files that sets `hasCompletedOnboarding` in `~/.claude.json` with `jq` when the file lacks it; the anthropic cell is unaffected.

**Recorded stub results**
`tests/cell-request-shape.sh` runs the claude cells against `tests/stub-gateway.py`, which records only the method, path and authentication header names of each request. Results of the runs against `claude-env-c`:

- A1: `claude/gateway` with `-e ANTHROPIC_API_KEY=` and with `--drop-arg ANTHROPIC_API_KEY=` sends the same requests (`POST /v1/messages` with `Authorization`, no `x-api-key`), and the paired run is not harmful, so the empty pair stays (DL-028 branch: kept).
- A3: a fresh state folder with only `CLAUDE_CODE_OAUTH_TOKEN` (anthropic, pointed at the stub) writes no `.credentials.json`, so the stored-login refusal does not block token-only users from switching providers.
- A4: with `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1` set and `CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY=1` added, a `GET /v1/models` discovery request still reaches the stub, so the openrouter cell keeps both flags.
- A9: with a fixture `claudeAiOauth` login stored in the state folder, the gateway cell still sends `Authorization` only and no `x-api-key`; the stub does not record values, so which credential the header carried is not established. The refusal therefore stays an error (the conservative option).
- A2 (onboarding with only a gateway token): the automated part passes (a fresh project reaches the stub with only `ANTHROPIC_AUTH_TOKEN`); the interactive onboarding is a pending manual check.

**Indexing is slow or fails on first launch**
LSP servers have a cold-start issue where their initial startup exceeds Serena's 10-second LSP timeout. The init script retries with 5-second delays between attempts. The number of retries is 3 for the Java-bearing variants (java, java-docker, java-angular) and 2 for every other variant that creates a Serena project. The Java and C/C++ language servers are baked into the image, so no download happens on first index; the Angular LS and other SolidLSP-managed servers still download once into `~/.serena`.

**image-dev / java-docker: Docker daemon fails to start (rootless DinD)**
Rootless DinD requires kernel user namespace support (`sysctl kernel.unprivileged_userns_clone`). If `start-dockerd.sh` times out waiting for the daemon, check kernel support. The daemon's output is not shown on the terminal: it goes to `/run/claude-env/dockerd.log` inside the container, and the script prints the last lines of that file when startup fails. Fallback: replace `SECURITY_ARGS` in `launch.sh` with `--privileged` for privileged-mode DinD (no Dockerfile changes needed).

**image-dev / java-docker: fuse-overlayfs fails (slow builds or device error)**
Requires `/dev/fuse` accessible via the `--device /dev/fuse` flag. If builds are unexpectedly slow or fail with storage driver errors, the daemon may have fallen back to `vfs`. Pass `--storage-driver vfs` explicitly in `start-dockerd.sh` to force vfs mode.

**image-dev: Inner images present after container restart**
Inner daemon storage at `/home/codeuser/.local/share/docker` is in-container only (no host volume mount). Images are discarded on container exit by design. If images persist, a volume was mounted manually — remove it to restore ephemeral behavior.

**java-docker: inner images persist across relaunch**
Unlike image-dev, java-docker bind-mounts `.<harness>project/docker` to the inner daemon's data-root so Testcontainers/Dev Services image pulls survive a relaunch. The host-side files under `.<harness>project/docker` are owned by subuids (100000+), not your host user, so removing them (e.g. to reclaim disk space or force a clean pull) requires `sudo rm -rf .<harness>project/docker`.
Mirrored in resources/tools/java-docker-notes.md (edit both)

**java-docker: switching storage drivers breaks the persisted data-root**
If the inner daemon ever falls back between `fuse-overlayfs` and `vfs` (see the fuse-overlayfs entry above), the persisted `.<harness>project/docker` data-root is not portable between storage drivers. Wipe it with `sudo rm -rf .<harness>project/docker` before relaunching under a different driver, then let the daemon repopulate it.

**java-docker: cannot reach `mvn quarkus:dev` from the host**
Quarkus dev mode binds `localhost` inside the container by default, so the host-published port 8080 (on host loopback; the host port may differ: see the launch summary and `CLAUDE_ENV_HOST_PORTS`) will not reach it even though `launch.sh` publishes it. Pass the host bind flag explicitly:
```bash
mvn quarkus:dev -Dquarkus.http.host=0.0.0.0
```

**java-docker: tests fail with opaque "container died" errors**
The combined memory footprint of JDT-LS (`-Xmx2G`), the rootless `dockerd` daemon, the Surefire test JVM, and any Dev Services containers (postgres, kafka, etc.) is roughly 6GB. If the host runs out of memory, Testcontainers/Dev Services report the symptom (a container that unexpectedly exited) rather than the cause. Give the host at least 8GB of memory when running java-docker.

**Credentials not saved after first session**
This happens if the container was killed with `docker kill` instead of `docker stop`. Re-launch and complete the onboarding flow again, then exit normally or use `docker stop`.

**Config clone fails on first launch (container exits)**
Under the claude harness the container needs to reach `github.com` to clone configuration on first launch. If the clone fails, the container exits. Configure Docker's proxy settings or pre-populate `.claudeproject/.claude/` with your config files before launching.

**init-workspace.sh failure policy**
Config copies (tool sheet, `serena_config.yml`) and the first claude-config clone are fatal: the container exits rather than present a shell that misrepresents the image. Serena project creation, indexing, MCP registration and config refresh warn and the shell still starts.

**Config update warns on subsequent launches (non-fatal)**
On subsequent launches, the init script runs `git pull` to update config. If this fails (e.g., network unavailable), the container continues with the previously cloned config and prints a warning.

**Build fails at check-tools.sh**
The sheet and the Dockerfile disagree: the message names the binary or the unset/empty variable. Edit `resources/tools/<variant>.md` or the Dockerfile — there is no skip flag by design. An "over its token budget" message means a sheet exceeds its cap (400 tokens per sheet, 800 concatenated): shorten it, or move workflow detail to the variant's notes file.

**Launch fails: container tool sheet not found**
The image predates the concat+check RUN, or a variant Dockerfile lost its sheet COPY. Rebuild with `./build.sh`.

**Agents do not mention container tools**
Check `/memory` for the `@claude-env.md` import. Run `check-tools.sh /usr/local/share/claude-env/claude-env.md` in the container to verify the sheet is self-consistent. A missing import usually means the `~/.claude` checkout predates the claude-config hook commit — run `git pull`.

**--raw-io: port I/O still fails with "Operation not permitted"**
Check in this order:
- The tool is not run through `sudo`. The capability is in the bounding set only; `codeuser` cannot use it directly.
- The container was launched without `--raw-io`. Run `echo $CLAUDE_ENV_RAW_IO`; if it prints `false`, exit and relaunch with `./launch.sh --raw-io <variant> <path>`, since capabilities cannot be added to a running container.
- Host kernel lockdown (Secure Boot) refuses port I/O to every process regardless of capability. Run `cat /sys/kernel/security/lockdown` on the host; the active mode is in brackets and must be `[none]`. There is no container-side workaround.
- The host Docker daemon is rootless or userns-remapped, which cannot confer the capability over host ports. `docker info --format '{{.SecurityOptions}}'` shows `rootless` or `userns`.
- Host `lp`/`parport_pc` drivers using the same port and interfering with the transfer. Run `lsmod | grep -E 'lp|parport_pc'` on the host; unload them (`sudo rmmod lp parport_pc`) or blacklist them while the tool runs.
- If the diagnostic below prints `1`, the `ioperm` probe still returns `EPERM`, and the other causes are ruled out, the host's seccomp profile may be stricter than Docker's default, which admits `ioperm`/`iopl` once `CAP_SYS_RAWIO` is present. To confirm, relaunch once by hand with `--security-opt seccomp=unconfined` added to the `docker run` line; if the `EPERM` clears, the host profile differs. The fallback is a small custom seccomp profile allowing those two syscalls; `--privileged` and `seccomp=unconfined` are not kept as the fix.

Diagnostics inside the container (the startup warnings from `launch.sh` cover the lockdown and rootless cases). The first prints `1` when `CAP_SYS_RAWIO`, bit 17, is in the bounding set; the second prints `0 ok` when `ioperm` succeeds:
```bash
echo $(( (0x$(awk '/CapBnd/{print $2}' /proc/self/status) >> 17) & 1 ))
sudo python3 -c 'import ctypes,os; l=ctypes.CDLL(None,use_errno=True); r=l.ioperm(0x3010,3,1); print(r, os.strerror(ctypes.get_errno()) if r else "ok")'
```

**c-kmod: `make` fails (`libdw.so.1`, missing `/lib/modules/<release>/build`, `Invalid module format`)**
- `gendwarfksyms: error while loading shared libraries: libdw.so.1` (`Error 127`): the kernel's prebuilt build tools need `libdw1t64`, which `Dockerfile.c-kmod` installs; in an older image run `sudo apt-get update && sudo apt-get install libdw1t64`.
- `No rule to make target` under `/lib/modules/<release>/build`, or the launch warning "no kernel headers": install `linux-headers-$(uname -r)` on the host and relaunch (or install the same package inside the container for that session).
- `insmod: Invalid module format`: the module was built against other headers than the running kernel, typically after a host kernel update without a reboot or with a stale `build/`. Run `make clean && make`; the first word of `modinfo -F vermagic build/<module>.ko` must equal `uname -r`.
- Mirrored in resources/tools/c-kmod-notes.md (edit both)

**c-kmod: `rmmod` fails with "Module is in use"**
- A host process holds one of the card's nodes; `fuser` inside the container only sees container processes, so its list is empty. Usually it is PipeWire/WirePlumber: stop it on the host with `systemctl --user stop pipewire.socket pipewire-pulse.socket wireplumber pipewire`, confirm `cat /sys/module/sc0710/refcnt` reads 0, and if it does not, `sudo fuser -v /dev/video0 /dev/snd/*` on the host names the holder (OBS, a browser, a portal camera session, the driver's own GUI). Start the units again afterwards.
- The driver Makefile's hint to run `sc0710-cli --unload` only works on the host.
- Mirrored in resources/tools/c-kmod-notes.md (edit both)

**c-kmod: `insmod` / `dmesg` "Operation not permitted", or a sysfs write fails**
- `echo $CLAUDE_ENV_KMOD` prints `false`: the container was launched without `--kmod`. Capabilities and mounts are fixed at creation; exit and relaunch with `./launch.sh --kmod --pci-device <bdf> c-kmod <path>`.
- With `--kmod`, `Read-only file system` on a path outside `/sys/module` is intended: per-device attributes under `/sys/bus/pci/devices/<bdf>` (`hdr_tonemap`, V4L2 `dev_debug`) are written on the host with `sudo tee`. `Permission denied` on a module parameter means it is read-only (mode 0444); set it at load time with `make load LOAD_ARGS="..."`.
- The launch warning "Docker daemon is rootless or userns-remapped" means the capability cannot reach the host kernel at all.
- Mirrored in resources/tools/c-kmod-notes.md (edit both)

**c-kmod: `/dev/video0` missing or unusable after a module reload**
- Device nodes are passed once, at container start. After every `make load` run `kmod-nodes`: it deletes the container's V4L2/ALSA nodes and recreates them from sysfs (a reload can renumber them, and a stale node with a reused number would open another host device). It needs a `--kmod --pci-device` launch; without `--kmod` there is no reload and the nodes stay as launched.
- `kmod-nodes` reporting no nodes means the driver did not bind or register: read `sudo dmesg`.
- Mirrored in resources/tools/c-kmod-notes.md (edit both)

**gowin: pragma protect / encrypted IP cores fail in OSS flow**
The `fifo_hs.v` and other IP cores using `pragma protect` (encrypted IP) only work with the proprietary Gowin EDA (`gw_sh` or IDE). The OSS Yosys/Apicula flow cannot decrypt these cores. Use Gowin EDA for designs that require encrypted IP.
Mirrored in resources/tools/gowin-notes.md (edit both)

**gowin: USB device not detected (JTAG)**
The Tang Nano 4K uses a BL702-based USB bridge. The primary VID:PID is `28e9:0189` (Sipeed); some board revisions use `0403:6010` (FTDI VID). Verify your board:
```bash
lsusb -d 28e9:0189   # Sipeed/BL702 primary
lsusb -d 0403:6010   # FTDI-VID variant
```
The host must have udev rules granting `plugdev` group access. Install the rules file from this repo:
```bash
sudo cp resources/udev/99-tangnano.rules /etc/udev/rules.d/
sudo udevadm control --reload-rules
sudo udevadm trigger
```
Verify the `plugdev` group GID matches between host and container (both should be GID 46 on Ubuntu):
```bash
getent group plugdev   # run on host and inside container
```
If GIDs differ (non-Ubuntu host), use `--privileged` as a workaround.
The container needs `/dev/bus/usb` and `/run/udev` bind-mounts (handled automatically by `launch.sh` for the gowin variant).

**gowin: Serial device not accessible after container start**
Serial device nodes (`/dev/ttyUSB*`, `/dev/ttyACM*`) are bound at container start via `--device` flags. If the board is connected after `launch.sh` runs, the serial node will not be present inside the container. Connect the Tang Nano 4K before running `launch.sh`. JTAG via `/dev/bus/usb` (directory bind-mount) handles hot-plug for libusb-based tools such as `openFPGALoader --detect`.

**kicad: only the file-based (SWIG) backend works headless**
The KiCAD-MCP-Server has two backends: SWIG (`import pcbnew`, edits `.kicad_pcb`/`.kicad_sch` files directly) and IPC (`kipy`, real-time control of a *running* KiCad). KiCad 9's IPC API requires a live GUI and offers no plot/export; a headless `api-server` only exists in KiCad 11. This container has no display, so it defaults to `KICAD_BACKEND=swig`. File-based design, DRC/ERC, and plotting work; live-UI synchronization does not. (To experiment with IPC you would need to add `xvfb`, run the KiCad GUI under it with the API server enabled, and set `KICAD_BACKEND=ipc`.)
Mirrored in resources/tools/kicad-notes.md (edit both)

**kicad: MCP tools don't appear / `No module named 'pcbnew'`**
The MCP's Python backend imports `pcbnew` from the system `kicad` package (`/usr/lib/python3/dist-packages`). The MCP venv at `/opt/kicad-mcp/.venv` is created with `--system-site-packages` so it inherits those bindings, and registration points the Node layer at that interpreter via `KICAD_PYTHON`. The image build asserts `import pcbnew` succeeds, so a runtime failure usually means the registration env was lost — re-register with `mcp-reregister` and reload the session.

**kicad: libraries**
The global `sym-lib-table` and `fp-lib-table` are the stock KiCad templates, baked into `~/.config/kicad/<major.minor>/`. kicad-cli writes `fp-lib-table` on first run but never `sym-lib-table`, and `~/.config` is not bind-mounted, so both tables are baked; the directory name follows `kicad-cli version`, so a KiCad upgrade keeps them where KiCad reads them. A project-local footprint library needs a project `fp-lib-table` with `${KIPRJMOD}` URIs.
Mirrored in resources/tools/kicad-notes.md (edit both)

**kicad: renders and 3D models**
`kicad-cli pcb render` draws a bare board until `kicad-3dmodels <board>` has fetched the models. Models persist in `.<harness>project/kicad-3dmodels`. Run it explicitly before a render: no kicad-cli wrapper and no launch-time fetch calls it, because the 361 MB download is needed only by boards with missing stock models and a launch cannot know which board will be rendered. kicad-packages3d is 4.77 GB installed and a baked subset (about 1.1 GB) still misses the next board's connector, so the helper extracts only the files a board references (kilobytes) into `/usr/share/kicad/3dmodels`, persisted per project. The first fetch needs network, downloads the `.deb` into `/tmp` and runs `sudo apt-get update` when no apt lists exist. `${KIPRJMOD}` and absolute references are skipped as project-local; `${KISYS3DMOD}` and `.wrl` references from older boards count as stock. A model the helper lists as 'unresolved (not in kicad-packages3d <version>)' is absent from the kicad-packages3d version apt serves (renamed or dropped upstream between footprint and package versions): that part renders bare; the fix is a project-local model referenced through `${KIPRJMOD}`.
Mirrored in resources/tools/kicad-notes.md (edit both)

**kicad: JLCPCB parts database**
Empty until the MCP tool `download_jlcpcb_database` runs (download about 436 MB; converted `jlcpcb_parts.db` measures 436 MB, 607,566 parts). It lives in `~/.local/share/kicad-mcp/jlcpcb_parts.db`, bind-mounted per project from `.<harness>project/kicad-mcp`. It is never baked and no start-up job refreshes it: stock figures are as of the catalog date, so a copy frozen at build time would present old stock as live, which misleads purchasing. Freshness is the agent's check: run `get_jlcpcb_database_stats` first and refresh with `force=true` when the catalog is older than a week. Web search is the fallback when the database is absent.
Mirrored in resources/tools/kicad-notes.md (edit both)

**kicad: autorouting details**
`kicad-autoroute` exports `.dsn`, routes it with `freeroute` into `.ses`, imports the result into a `-routed.kicad_pcb` copy and never modifies the original; all three files land beside the input. For a single stage, call `kicad_specctra.py export`/`import` directly with the MCP venv interpreter (`/opt/kicad-mcp/.venv/bin/python`). freerouting needs Java 25 and `-Djava.awt.headless=true` (the `freeroute` wrapper sets this); `FREEROUTING_JAR` overrides the jar path and is part of the MCP registration above. Rules (clearance, track, via) come from the `.kicad_pro` beside the board, so set them first. Zones are not refilled; refill in pcbnew afterwards.
Mirrored in resources/tools/kicad-notes.md (edit both)

**kicad: kicad-cli specifics**
kicad-cli has no 'update PCB from schematic'; the MCP `sync_schematic_to_board` and `create_board_from_schematic` tools do it and copy custom fields such as LCSC. Gerber layer names are `F.Silkscreen`/`B.Silkscreen`. `--use-drill-file-origin` is a bare flag.
Mirrored in resources/tools/kicad-notes.md (edit both)

**kicad: pcbnew scripting**
Run scripts with `/opt/kicad-mcp/.venv/bin/python`. Filter the 'Adding duplicate image handler' and 'swig/python detected a memory leak' lines with `grep -v`.
After `BOARD.Remove(item)`, a later `pcbnew.LoadBoard()` in the same process returns an unusable object (no attribute Zones, not iterable, or exit 139); use `BOARD.RemoveNative(item)` or remove in a separate process. Edit existing objects in place where possible (SetStart, SetEnd, Outline().SetPoint).
Mirrored in resources/tools/kicad-notes.md (edit both)

**x86 / 68k / android: REA tools don't appear in Claude Code**
`init-workspace.sh` registers the `rea` MCP server on every launch (remove-then-add, so a changed env block converges after an image upgrade) and copies REA's bundled `reverse-engineer-anything` skill from `/opt/rea` into `~/.claude/skills`, next to the claude-config skills. The copy is untracked in that checkout (claude-config's allowlist `.gitignore` negates `skills/**`, and a `.gitignore` negation outranks `.git/info/exclude`, so only a `skills/reverse-engineer-anything/` line in claude-config's own `.gitignore` would hide it from `git status`); `git pull --rebase` only touches tracked paths and never conflicts with it. If `/mcp` shows `rea` as failed, run `mcp-reregister` (it registers the variant's env block, including android's provider paths) and reload the session.
`rea doctor --provider ghidra --json` validates the Ghidra (12.2 or a later 12.x) + JDK pairing REA admits; `rea mcp doctor --json` starts the stdio server and checks its ~270-tool catalog. The compact input-schema profile is REA's own recommendation for Claude Code. `rea update` is unsupported inside the image (root-owned prefix); bump `REA_VERSION` in docker-compose.yml instead. REA runs on the Node at `/opt/node` (`REA_NODE_VERSION`), which PATH puts ahead of the apt `/usr/bin/node`; REA exits at startup on the apt Node, so `/usr/local/bin/rea` is a wrapper that prepends `/opt/node/bin` and works from any PATH (sudo, an MCP entry). A Node version message from REA means it was started some other way, e.g. through `/opt/rea/bin/rea` directly. `sudo npm` resolves the apt npm; use `sudo /opt/node/bin/npm`.
Mirrored in resources/tools/rea-notes.md (edit both)

**x86 / 68k / android: REA's first Ghidra query times out or a target is refused**
`open_binary` only binds the target; the first analysis call runs the Ghidra import plus auto-analysis under a 330-second deadline (`REA_GHIDRA_STARTUP_TIMEOUT_MS` raises it, `GHIDRA_HEADLESS_MAXMEM` bounds the JVM, default 2G). Change the env on the registration, then close and reopen the binary. REA admits header-detected ELF/PE/Mach-O/DOS MZ; DOS COM needs `format: "dos-com"`, and a headerless image needs `format: "raw-binary"` with `architecture` (x86, x86_64, arm, arm64, 6502, m68k) and `entry_point` (where file offset 0 is mapped, e.g. a Neo Geo P-ROM at `0x000000`). SNES/65816 ROMs are not admitted; use the snes variant's `snes-analyze`. Every session is an ephemeral, read-only Ghidra project: nothing lands in `/workspace` and annotations vanish on close, so export an evidence bundle first.
Mirrored in resources/tools/rea-notes.md (edit both)

**snes: 65816 import fails with `Compiler spec "default" is not supported`**
Ghidra 12.1 and later have no `type` attribute on `<prototype>` in the compiler-spec schema, and ghidra-65816 v0.1.0 (written for 12.0.3) still carries `type="unknown"` on its `__unknowncall` prototype, so the validator rejects `65816.cspec` at import. `Dockerfile.snes` strips the attribute at build time behind a grep guard that fails the build once an upstream release no longer needs the patch. Seeing this error at runtime means the image was built without that step.

**snes: build fails in the SnesLoader Gradle step (`Requires at least Gradle 9.1`, `method does not override or implement a method from a supertype`, or one of the `ERROR: ... drop ...` guard messages)**
ghidra-snes-loader v0.1.0 targets Ghidra 12.0.3, and `Dockerfile.snes` patches it for the pinned Ghidra inside the build `RUN`. Ghidra 12.2's `support/buildExtension.gradle` refuses a Gradle below 9.1 while the release ships a Gradle 8.5 wrapper, so the wrapper's `distributionUrl` is repointed at `SNES_GRADLE_VERSION` with `SNES_GRADLE_SHA256` as its `distributionSha256Sum`; Gradle 9.1 runs on the image's JDK 25, so no separate build JDK exists. Ghidra 12.2 also changed `Loader.supportsLoadIntoProgram()` to take a `Program`, so one `sed` adds the parameter to the loader's override. Each patch sits behind a grep guard that fails the build with a "drop this patch" message once a SnesLoader release no longer matches it; a compile error in this step after a Ghidra bump means the Loader API moved again. The `SNES_GRADLE_*` ARGs and both patches can be dropped once a SnesLoader release ships a Gradle 9.1+ wrapper and the 12.2 Loader signature.

**gowin: ftdi_sio driver conflict (FTDI VID boards only)**
If your board uses FTDI VID `0x0403`, the host kernel may autobind the `ftdi_sio` driver, which blocks libusb access from inside the container. Unload the driver on the host before running `openFPGALoader`:
```bash
sudo rmmod ftdi_sio
```
To rebind after flashing: `sudo modprobe ftdi_sio`.
This does not affect boards with Sipeed VID `0x28e9`; the BL702 chip with Sipeed VID does not trigger `ftdi_sio` autobind. On modern kernels (5.x+), `USBDEVFS_DISCONNECT` requires only device node write access, not `CAP_SYS_RAWIO`; adding that capability weakens isolation for Sipeed VID boards that do not trigger `ftdi_sio`.

**gowin: Recommended flashing tool**
Use `openFPGALoader` for flashing from inside the container. It is libusb-based, requires no GUI, and supports Tang Nano 4K directly:
```bash
openFPGALoader --cable tangnano4k --detect
openFPGALoader --cable tangnano4k --board tangnano4k bitstream.fs
```
The bundled Gowin Programmer (`/opt/gowin-eda/Programmer/bin`) is available but its USB enumeration in headless mode is untested.

**gowin: Standard edition requires Sipeed license server**
The Education edition (default) needs no license. If you override to the Standard edition with `--build-arg GOWIN_EDA_URL=...`, Gowin EDA will prompt for a license server at startup. Use Sipeed's free online server: `gowinlic.sipeed.com:10559`.

**gowin: CDN download fails at build time**
If `curl` fails with a non-200 error or the file-size guard triggers, the Gowin EDA CDN URL may have changed. Update `GOWIN_EDA_URL` in `Dockerfile.gowin` or override via `--build-arg GOWIN_EDA_URL=<new-url>`. The current default is the Education edition V1.9.11.03 on `eda.gowinsemi.cn`; the former host `cdn.gowinsemi.com.cn` answers 404 for every file.

**gowin: Referer header on Gowin downloads**
The former Gowin CDN at `cdn.gowinsemi.com.cn` required the `Referer: https://www.gowinsemi.com/` header, and the Dockerfile still sends it to `eda.gowinsemi.cn`. Without it the former CDN returned error HTML with HTTP 200 — no download error, silent extraction failure with no diagnostic trail. The Dockerfile includes this header; if you replicate the download outside Docker, include `--referer https://www.gowinsemi.com/`.

**gowin: Education vs Standard edition device support**
The Education edition (default) supports Tang Nano 1K/4K/9K/20K and Primer 20K/25K without a license server.
The Standard edition supports additional devices and IP cores but requires Sipeed's license server at `gowinlic.sipeed.com:10559`.
Override: `--build-arg GOWIN_EDA_URL=https://eda.gowinsemi.cn/Gowin_V1.9.12.04_linux.tar.gz`

**gowin: Programmer bundled in EDA tarball**
The Gowin Programmer binary is bundled inside the EDA tarball and accessible at `/opt/gowin-eda/Programmer/bin`. For Linux flashing, `openFPGALoader` is recommended. The bundled Programmer is available for edge cases requiring proprietary programming features.

**gowin: nextpnr-gowin is a transitional package**
`nextpnr-gowin` is a transitional package that maps to `nextpnr-himbaechel` in newer Ubuntu versions. If `apt-get install nextpnr-gowin` fails on a future Ubuntu release, replace it with `nextpnr-himbaechel` in `Dockerfile.gowin`.

**gowin: GW1NSR primitives may fail in OSS flow**
The GW1NSR-4C (Tang Nano 4K) has less complete Yosys/Apicula support than simpler GW1N parts. Primitives including PLLVR, OSER10, and TLVDS_OBUF may fail in the OSS flow. Verify designs using these primitives against Gowin EDA (`gw_sh`) if OSS synthesis or PnR reports unknown primitives.

**arduino: upload fails with `avrdude: stk500_recv(): programmer is not responding`**
The Nano's serial bootloader is either Optiboot (genuine boards, 115200 baud) or ATmegaBOOT (most clones, 57600 baud); nothing in the image can detect which one a board carries. Retry compile and upload with `arduino:avr:nano:cpu=atmega328old`:
```bash
arduino-cli compile -b arduino:avr:nano:cpu=atmega328old <sketch>
arduino-cli upload -p /dev/ttyUSB0 -b arduino:avr:nano:cpu=atmega328old <sketch>
```
Mirrored in resources/tools/arduino-notes.md (edit both)

**arduino: board missing from `arduino-cli board list`**
Device nodes are bound at container start, so connect the board before running `./launch.sh` — a hot-plugged board needs a relaunch. Check `dmesg` on the host for `ch341`/`ftdi_sio` messages. On Ubuntu hosts, `brltty` can claim a CH340 device (`1a86:7523`) — remove it or add a udev override. Non-Ubuntu hosts whose `dialout` GID differs from 20 need `--privileged`, the same caveat gowin documents for `plugdev`.
Mirrored in resources/tools/arduino-notes.md (edit both)

**arduino: `.ino` sketch is not indexed by Serena**
clangd only sees `.c`/`.h`/`.cpp` files, so an `.ino`-only sketch reports no source files. Generate a compile database and link it next to the sources:
```bash
arduino-cli compile -b arduino:avr:nano --only-compilation-database --build-path build <sketch>
ln -s build/compile_commands.json compile_commands.json
```
A thin `.ino` with logic in `.cpp`/`.h` files lets clangd index the project.
Mirrored in resources/tools/arduino-notes.md (edit both)

**arduino: two avr-gcc versions**
apt's `avr-gcc` (14.2) sits on PATH for bare-metal projects and ELF inspection (`avr-size`, `avr-objdump`); arduino-cli always compiles and flashes with the `arduino:avr` core's own bundled avr-gcc, shown by `arduino-cli compile -v` printing a path under `/opt/arduino15/packages/arduino/tools/avr-gcc/`.
Mirrored in resources/tools/arduino-notes.md (edit both)

**fnirsi1013d: `launch.sh` refuses with "is mounted on the host"**
- The desktop auto-mounted the device's FAT partition. `udisksctl unmount -b /dev/sdX1` (the message names the node), then launch again.
- To stop it for good, install `resources/udev/99-usb-disk-noautomount.rules` and re-plug (see `resources/udev/README.md`).
- Mirrored in resources/tools/fnirsi1013d-notes.md (edit both)

**fnirsi1013d: `/dev/usbdisk` missing, "Permission denied", or I/O errors**
- Missing, and `echo $CLAUDE_ENV_USB_DISK` prints nothing: the container was launched without `--usb-disk`. Devices are fixed at creation; exit and relaunch with `./launch.sh --usb-disk <vid:pid> fnirsi1013d <path>`.
- "Permission denied": `ls -ln /dev/usbdisk` should show group 6 (`disk`). A host that owns `/dev/sd*` with another group needs `sudo` inside the container; `launch.sh` refuses a rootless or userns-remapped Docker daemon, which cannot pass the node at all.
- I/O errors, or `blockdev --getsize64 /dev/usbdisk` no longer matches: the device was re-plugged or reset and the nodes are stale. Stop writing, exit and relaunch.
- Mirrored in resources/tools/fnirsi1013d-notes.md (edit both)

**fnirsi1013d: `fdisk`/`sfdisk` says re-reading the partition table failed**
- Expected: BLKRRPART needs `CAP_SYS_ADMIN`, which the container does not have. The table was written. The host's udev usually re-reads it once the writer closes the disk, so the `/dev/usbdisk<n>` nodes may point at partitions that moved or are gone, and new partitions have no node. Re-plug the device and relaunch.
- Mirrored in resources/tools/fnirsi1013d-notes.md (edit both)

**android: host adb server and relay**
The container has no devices and no privileges; `adb` and Frida reach devices through the host's adb server via a socat relay `127.0.0.1:5037` -> `$ADB_HOST_SERVER` (default `host.docker.internal:5037`, overridable in the host shell or `.env`) started by `init-workspace.sh`. On the host run `adb kill-server; adb -L tcp:<docker0-ip>:5037 server nodaemon &` (docker0 IP from `ip -4 addr show docker0`, usually 172.17.0.1); `adb -a` also works but binds every interface and needs a firewall rule. A server bound to docker0 is reachable, unauthenticated, from every container on the default bridge and from local processes, so start it only for dynamic sessions and `adb kill-server` afterwards; an optional host firewall rule can limit tcp/5037 on docker0. If the host server is down or not bound to the docker0 IP, socat still accepts locally and closes after its upstream connect fails, so `adb devices` shows a connection/protocol error instead of "daemon not running". Check `ss -ltn | grep 5037` on the host, `echo $ADB_HOST_SERVER` and `getent hosts host.docker.internal` in the container, and `.<harness>project/adb-relay.log`.
socat dials the host server per connection, so the relay starts cleanly even when the host server is down. The relay exists because Frida's adb client ignores `ADB_SERVER_SOCKET` and dials 127.0.0.1:5037, so setting that variable alone would leave Frida without a device path.
Mirrored in resources/tools/android-notes.md (edit both)

**android: frida-server and mitmproxy**
Push `/opt/frida-server/frida-server-17.23.2-android-{arm64,x86_64}` to `/data/local/tmp` on a rooted device or emulator, `chmod 755`, run as root; frida-server, pip frida and REA's npm frida are all 17.23.2. For traffic capture run `adb reverse tcp:8080 tcp:8080` and `mitmdump -p 8080 -w flows.mitm` with the device proxy at `127.0.0.1:8080`; launch.sh publishes 8080 on host `127.0.0.1` only, so a Wi-Fi proxy pointing at the host's LAN IP does not work. Host port 8080 is never moved (adb reverse pairs it), so a busy host 8080 refuses the launch, for example while a java-docker, java-angular or second android container holds it. Apps targeting API 24+ ignore user CA certificates unless the device is rooted or the app is patched.
Mirrored in resources/tools/android-notes.md (edit both)

**Multi-user and macOS launch errors**
- `the project is not shared into the Colima VM` or `the project path is not shared`: the VM mounts an empty directory for that path. Colima: put the project under `$HOME`, or add its path to `mounts:` in `colima.yaml` together with `$HOME`. Docker Desktop: add it under Settings > Resources > File sharing.
- `the state folder ... belongs to uid N`: a different user created `.<harness>project`; each user needs their own checkout or state folder.
- `predates the runtime user remap`: the image lacks the `claude-env.entrypoint` label; rebuild with `./build.sh --harness <h> <tag> <variant>`.
- `the Docker daemon remaps user namespaces`: a userns-remapped rootful daemon makes container root a subuid; use a daemon without `userns-remap` or rootless Docker.
- image-dev and java-docker on a rootless daemon: refused, they need a rootful daemon.
- `port is already allocated` from docker: another launch took a probed port at the same moment; relaunch.
- `EACCES` in `/workspace` on macOS: virtiofs caches the owner as whichever UID looked last; keep root out of `/workspace` during parallel installs.
- java-docker: a `.<harness>project/docker` data-root written under a different UID has to be removed before the next user's launch.

**android: blutter first run, Il2CppDumper and JADX timeouts**
blutter's first run per Dart version clones and builds the Dart SDK (network, several minutes) into `.<harness>project/blutter`; later runs reuse it. `il2cppdumper` runs the net7 release on .NET 10 through `DOTNET_ROLL_FORWARD=Major`. JADX operations have a 120 s deadline by default; `REA_JADX_OPERATION_TIMEOUT_MS` and `REA_JADX_HEAP_MIB` raise it through the registration env.
Mirrored in resources/tools/android-notes.md (edit both)

## Multi-user Linux and macOS

One image serves any host user. `claude-env-entrypoint` (the image ENTRYPOINT, `resources/scripts/entrypoint.sh`) reads `CLAUDE_ENV_HOST_UID`, `CLAUDE_ENV_HOST_GID`, `CLAUDE_ENV_HOST_OS` and `CLAUDE_ENV_DAEMON_ROOTLESS` from `launch.sh` and takes the first matching branch: (1) a rootless daemon: **root mode**, the session runs as container root, which is the host user there; (2) the host UID equals the image's: unchanged; (3) macOS with writable `/workspace` and `~/.serena`: unchanged; (4) host UID 0 or invalid: stop; (5) otherwise **remap**: `codeuser`'s UID and primary GID are rewritten in `/etc/passwd` and everything the old UID owns outside the mounts is re-owned (bind mounts are never touched), under a second of work for the c and java images. A container started without `launch.sh` runs unchanged when `/workspace` is writable. Root mode exports `/usr/local/share/claude-env/root-mode.env` (claude: `IS_SANDBOX=1`); a second shell there is `docker exec -u 0 -e HOME=/home/codeuser` (plus `-e IS_SANDBOX=1` for claude). `docker exec -u 0` needs the explicit `-e HOME=/home/codeuser` because in root mode `docker exec` resolves `codeuser` to the image UID, not the root the session runs as. A `docker exec` during a remap can land before the chown has finished. Arduino and Ghidra variants stay codeuser-owned toolchains, so a remapped launch of them copies those trees (about 775 MB for arduino, over 1 GB for Ghidra) into the container layer and is slow; this is documented, not solved. Trees that stay codeuser-owned: the `/usr/local/share/claude-env` directory (every variant's last RUN writes `claude-env.md` there), `/etc/codex`, `/etc/opencode`, home with `.cache`, `.local`, `.npm` and `.config`, plus `/opt/arduino15` and `/opt/ghidra`; the large read-only trees (JDT-LS, Lombok, the claude install) are root-owned, and root-owning must run in the last build stage touching a tree because a later chown undoes it. A new named volume takes the image directory's owner and the remap skips mounts, so a Darwin java-docker data-root volume works only for the image UID. After a remap `--init-groups` gives only `codeuser`'s own supplementary groups; secondary-group writability of host files is not solved.

**Remap mechanics.** The hop to root is `exec sudo`, so sudo stays the parent of the whole session and relays its signals, so terminal resize (SIGWINCH) and Ctrl-C (SIGINT) reach the session. The environment and the argument array reach the root stage through a mode-0600 file in `/dev/shm`, not through sudo's argument list, because `sudo -E` drops `LD_*`, `PYTHONPATH` and `BASH_FUNC_*`, replaces `PATH` and adds `SUDO_*`; `sudo -n true` runs first so a failed hop leaves no file behind. The sudoers drop-in carries `Defaults:codeuser !use_pty`: sudo would otherwise allocate its own pty and leave the original one with the old UID (the root stage re-owns the tty behind fds 0-2). `/etc/passwd` is edited directly instead of with `usermod -u`, which would re-own everything under home including bind mounts and make sudo fail for the still-running old UID. The re-own scan prunes every mount target read from `/proc/self/mountinfo` (`find -xdev` alone still visits mount points); an empty prune list or zero files owned by the old UID stops the remap. Stock `ubuntu` is deleted at build because it holds 1000/1000 and would block a UID-1000 user from remapping onto an image another user built.

**Security.** A shared rootful daemon is not a security boundary: membership of the `docker` group is root-equivalent, and the container is not a multi-user boundary either (`safe.directory = *`). Rootless Docker per user is the isolating setup, with limits: image-dev and java-docker do not run there, device variants are untested there, and the agent runs as container root, which is the host user. Each user needs their own checkout or `.env` and their own state folder; a project shared between users is not supported (the entrypoint stops and names the folder's owner). An image without the `claude-env.entrypoint` label must be rebuilt for rootless daemons and macOS (`launch.sh` refuses it there), and every `Dockerfile.base` change rebuilds all 15 variants.

**macOS (Apple Silicon).** Supported: `java` and `java-angular` (allowlist in `darwin-variants.sh`, shared by `launch.sh` and `build.sh`), on Colima and Docker Desktop, verified with the claude harness only; OrbStack is untested and Docker Desktop with Enhanced Container Isolation is not covered. `launch.sh` refuses other variants and `--raw-io`, `--kmod`, `--pci-device`, `--usb-disk` before creating anything, and warns when the VM has under about 5.5 GiB of memory. It writes a random nonce into the state folder that the container checks, which catches a project path the VM does not share: an unshared path appears as a silent empty directory, not an error. A port held by a native macOS process does not make `docker run` fail on Colima (the loopback probe in `launch.sh` exists for that), and `0.0.0.0` is the only non-loopback publish address that works there. Colima shares only `$HOME` by default and a `mounts:` list in `colima.yaml` replaces that default, so it must also name `$HOME`. Out of scope: running amd64 variants under emulation on Apple Silicon, android's host-adb mapping on macOS, and Ghidra on arm64. Deferred: image-dev and java-docker on macOS wait for the M5 gate (a working macOS run); a root-owned `/opt/ghidra` waits for the first non-builder user of a Ghidra variant. On virtiofs keep root (`sudo`, `docker exec -u 0`) out of `/workspace` during parallel installs, leave Colima's `mountInotify` off and use polling for `ng serve`.

**Host-side scripts and bash 3.2.** `launch.sh`, `build.sh`, `darwin-variants.sh`, `harness/*/host.sh` and `harness/*/providers/*.sh` run on macOS, whose `/bin/bash` is 3.2 with BSD userland: no `${x,,}`/`${x^^}`, associative arrays, namerefs, `mapfile`/`readarray`, `sed -i`, `sha256sum`, `timeout`, `xargs -r`, `case` inside `$( )` or `readlink -f` (outside the Linux-only device functions). `tests/portability-lint.sh` enforces this; run `tests/launch-providers.sh` under `bash:3.2` too.

## Architecture

For contributors and maintainers — details on how the container works internally.

### Key Directories

- `/workspace` — mounted host project directory
- `/workspace/.<harness>project/` — persisted configs, auth tokens, Maven cache (gitignored); `.claudeproject/` for claude, `.piproject/` for pi
- `harness/<name>/` (repository) — one directory per harness: `Dockerfile`, `container.sh`, `host.sh` and harness-owned files (see Harness layout)
- `/home/codeuser/serena/` — Serena installation (git clone pinned to `SERENA_VERSION` in `Dockerfile.base` + uv venv on `PATH`)
- `/home/codeuser/.serena/` — `$SERENA_HOME`: Serena config, logs, downloaded language servers and global memories; bind-mounted from `.<harness>project/.serena`
- `/opt/cli-tools/.venv/` — isolated Python venv for CLI tools (httpie, yq, csvkit, litecli, pgcli, trafilatura); separate from Serena's venv to avoid dependency conflicts
- `/opt/jdtls/` — Eclipse JDT Language Server installation (java, java-docker and java-angular variants)
- `/opt/lombok/lombok.jar` — Lombok agent that JDT-LS loads (java, java-docker and java-angular variants)
- `/opt/java/openjdk/` - JDK installation (`$JAVA_HOME`; java, java-docker, java-angular, x86, snes, 68k, kicad and android variants), installed by `resources/snippets/shared/install-jdk.sh`
- `/usr/share/kicad/3dmodels` — stock 3D models extracted on demand by `/usr/local/bin/kicad-3dmodels`, codeuser-owned, bind-mounted from `.<harness>project/kicad-3dmodels` (kicad variant)
- `~/.config/kicad/<major.minor>/` — stock `sym-lib-table` and `fp-lib-table` baked from `/usr/share/kicad/template` at build, named after the installed KiCad (kicad variant)
- `/opt/node/` — variant-local Node 24 LTS, root-owned, PATH-shadows the base image's apt Node (java-angular for the Angular CLI; x86, 68k and android for REA; all four installed by `resources/snippets/shared/install-node.sh`)
- `/opt/ghidra/` — Ghidra installation (`$GHIDRA_INSTALL_DIR` in x86, 68k and android; x86, snes, 68k and android variants), installed by `resources/snippets/shared/install-ghidra.sh` from the `x-ghidra-toolchain` pins in docker-compose.yml
- `/opt/rea/` — REA (npm `rea-agents`, pinned by `x-rea-toolchain`) MCP server and CLI, root-owned so `rea update` cannot drift from the pin; `/usr/local/bin/rea` is a wrapper that runs it on `/opt/node` (x86, 68k, android variants)
- `/opt/android-sdk/` — Android platform-tools and build-tools (`$ANDROID_HOME`; android variant); not on PATH, selected tools are symlinked into `/usr/local/bin`
- `/opt/frida-server/` — frida-server binaries for adb push (android variant)
- `/opt/jadx/`, `/opt/jadx-mcp/`, `/opt/apktool/` — JADX CLI, REA's JADX MCP JAR and Apktool (android variant)
- `/opt/mitmproxy/` — mitmproxy venv, separate from cli-tools (android variant)
- `/usr/local/bin/{apktool,blutter,il2cppdumper}` — wrappers from `resources/snippets/android/`; the repo apktool wrapper stands in for upstream's script so `REA_APKTOOL_COMMAND` has a stable absolute path and the image carries no extra pinned download; the il2cppdumper wrapper sets `DOTNET_ROLL_FORWARD=Major` because the net7 Il2CppDumper build runs on the only runtime Ubuntu 26.04 apt ships (dotnet-runtime-10.0), and its config.json has `RequireAnyKey=false` so it never waits on stdin in a headless shell (android variant)
- `/opt/blutter/`, `/opt/cpp2il/`, `/opt/il2cppdumper/` — Flutter, Unity IL2CPP tools; both Unity tools are shipped, Cpp2IL as a self-contained binary and Il2CppDumper on the .NET runtime (android variant)
- `/opt/blutter/{bin,build,dartsdk,packages}` are symlinks into the persisted `~/.cache/blutter`, so Dart SDK builds survive `--rm` launches (android variant)
- `/opt/gowin-eda/` — Gowin EDA installation (gowin variant)
- `/opt/pico-sdk/` — Raspberry Pi Pico SDK (c-pico variant)
- `/usr/local/bin/{kmod-nodes,kmod-compdb}` — helpers from `resources/snippets/c-kmod/`: recreate the capture card's device nodes after a module reload, and write clangd's compile database from kbuild's records (c-kmod variant)
- `/lib/modules/<release>`, `/usr/src/linux-headers-*` — the host's kernel headers, bind-mounted read-only by `launch.sh` (c-kmod variant; not part of the image)
- `/opt/arduino15/` — arduino-cli data dir with the pinned arduino:avr core (`$ARDUINO_DIRECTORIES_DATA`; arduino variant)
- `/usr/local/share/claude-env/` — immutable config templates baked into image, including `variant.sh` (variant case table and MCP registration functions) and `harness.sh` (the harness's `container.sh`)
- `/usr/local/bin/mcp-reregister` — re-runs the registration pass of `init-workspace.sh` through the harness hooks
- `/usr/local/share/claude-env/tools/` — per-variant tool sheets, concatenated at build time into `claude-env.md`

### Harness layout

A harness is the agent CLI in the container. Image names derive from the directory name: `agent-env-common` (no harness) -> `<name>-env-base` -> `<name>-env-<variant>`; the state folder is `.<name>project/`. Each `harness/<name>/` holds:

- `Dockerfile`: `FROM agent-env-common`, installs the CLI, stages `container.sh` as `/usr/local/share/claude-env/harness.sh`, sets `ENV HARNESS=<name> HARNESS_CMD=<binary>`, copies `providers/` into the image, sets `LABEL claude-env.provider-api=1` and, for a harness with a default provider, `ENV CLAUDE_ENV_DEFAULT_PROVIDER=<name>`, which must equal what that harness's `harness_host_default_provider` prints.
- Codex has `Dockerfile`, `container.sh`, `host.sh` and `providers/gateway.sh`; it needs no wrapper.
- OpenCode has `Dockerfile`, `container.sh`, `host.sh` and `providers/{gateway,openrouter}.sh`; it owns no other file and stages `harness/pi/serena-context.yml` as its Serena context.
- `container.sh`: container hooks, sourced by `init-workspace.sh` and `mcp-reregister`. Functions only, nothing runs at source time.
  - `harness_provision`: config setup and tool-sheet delivery; runs in the main shell and may `exit 1`.
  - `harness_mcp_register <name> <direct|deferred> [K=V ...] -- <cmd...>`: registers one MCP server.
  - `harness_install_skill <dir>`: copies a bundled skill into the harness's skills directory.
  - `harness_serena_context`: prints the value for `serena start-mcp-server --context`.
  - `harness_start_hint`: prints the command that starts a session.
- `providers/<provider>.sh`: one file per provider, sourced by `launch.sh` on the host and by `init-workspace.sh` in the container (copied to `/usr/local/share/claude-env/providers/`). Functions only; the contract is in `harness/README.md`.
- `host.sh`: host hooks, sourced by `launch.sh`.
  - `harness_host_default_provider`: prints the provider used when `--provider` is absent. A harness without it requires `--provider`.
  - `harness_host_prepare`: pre-creates state-folder directories the mounts need.
  - `harness_host_args`: appends mounts and variables to `HARNESS_ARGS`.
- Harness-owned files: claude has `managed-settings.json` and `.bash_aliases`; pi has `serena-context.yml`.

`resources/scripts/variant.sh` (sourced, never executed) holds the variant case table and the registration functions that call the harness hooks; `resources/scripts/mcp-reregister.sh` runs the same pass on demand. Details of the hook contracts are in `harness/README.md`.

#### Adding a harness

1. `harness/<name>/Dockerfile`: `FROM agent-env-common:${BASE_TAG}`; install the CLI; stage `container.sh` as `/usr/local/share/claude-env/harness.sh`; `ENV HARNESS=<name> HARNESS_CMD=<binary>`; run `$HARNESS_CMD --version` (before removing any state it creates); keep the `trafilatura-ua.sh` lines last.
2. `harness/<name>/container.sh` with the five hooks above.
3. `harness/<name>/host.sh` with the three hooks above; without `harness_host_default_provider` the harness requires `--provider`, and its Dockerfile sets no `CLAUDE_ENV_DEFAULT_PROVIDER`.
3a. `harness/<name>/providers/<provider>.sh` for each provider the harness supports, plus `COPY` and the label in the Dockerfile.
4. `.gitignore`: add `.<name>project/`.
5. Hand-kept docs: the `harness/CLAUDE.md` row, the root `CLAUDE.md` harness row and available-harnesses line, and the harness references in this README (intro, authentication, persistence).

Variant Dockerfiles, tool sheets and notes need no change: they build FROM `${HARNESS}-env-base` through the `BASE_IMAGE` arg, and `build.sh`/`launch.sh` discover the harness from the `harness/<name>/` directory.

#### Adding a provider

1. Create `harness/<harness>/providers/<provider>.sh`. The file name is the identity and must match `^[a-z0-9][a-z0-9-]*$`; no table maps names.
2. Define functions only, from `provider_host_source_names`, `provider_host_setup` and `provider_container_provision` (all optional). The rules for each are in `harness/README.md` (Providers).
3. Rebuild the harness image so the file reaches `/usr/local/share/claude-env/providers/`.
4. Raise `LABEL claude-env.provider-api` in every harness Dockerfile and `PROVIDER_API` in `launch.sh` together when the provider contract changes in a way old images cannot honour.
5. Add the provider to the hand-kept docs: the available-providers line in the root `CLAUDE.md`, the `harness/CLAUDE.md` row and the provider matrix here.

### Container Lifecycle

1. **Build time** (`Dockerfile.base`, `harness/<name>/Dockerfile`, `Dockerfile.<variant>`): `agent-env-common` installs shared infrastructure and no harness; the harness image adds the agent CLI, its hook file and `ENV HARNESS` / `HARNESS_CMD`; the variant image adds domain toolchain and copies variant-specific Serena config. `VARIANT` env var is baked in. The last `RUN` concatenates `resources/tools/base.md` with the variant's tool sheet into `/usr/local/share/claude-env/claude-env.md` and runs `check-tools.sh` against it, failing the build on a mismatch.
   - **image-dev / java-docker exception**: `start-dockerd.sh` replaces `init-workspace.sh` as the ENTRYPOINT, shared by both variants. It runs after `claude-env-entrypoint`'s remap, starts `dockerd-rootless.sh` as codeuser with its output redirected to `/run/claude-env/dockerd.log`, polls until the daemon is ready, then execs `init-workspace.sh` to complete the standard init flow. `/run/claude-env` is UID-independent, so the baked `DOCKER_HOST` and the HEALTHCHECK find the socket after a remap.
2. **Runtime entry** (`resources/scripts/init-workspace.sh`): The ENTRYPOINT script sources `harness.sh` and `variant.sh`, derives `PERSIST_DIR` from `HARNESS`, runs `harness_provision` (claude: clones/updates claude-config and copies the staged tool sheet to `~/.claude/claude-env.md`; pi: copies it to `~/.pi/agent/APPEND_SYSTEM.md`; either aborts the launch if the image has no sheet), copies Serena config templates, auto-detects project language, indexes via Serena, and registers the MCP server.
3. **Interactive session**: Drops into bash; user runs `claude` (or `pi`, `codex`, `opencode`) to start AI-assisted coding.

**java-docker startup and Testcontainers path** — the DinD exception above, extended with the Quarkus/Testcontainers path a `mvn test` takes once the container is running:

```
docker run (java-docker)
      |
      v
ENTRYPOINT start-dockerd.sh
      |-- dockerd-rootless.sh --storage-driver fuse-overlayfs   (background)
      |-- export DOCKER_HOST=unix:///run/claude-env/docker.sock (UID-independent; also baked into the ENV)
      |-- poll `docker info` for up to 30s
      |     `-- daemon never ready --> script exits non-zero --> launch fails loudly
      v
exec init-workspace.sh            (standard init: mounts, Claude/Serena config, MCP registration)
      v
interactive bash  -->  mvn quarkus:dev / mvn test
                              |
                              v
                    Testcontainers / Quarkus Dev Services
                              |
                              v
                    reads DOCKER_HOST --> talks to the rootless daemon started above
                              |
                              v
                    pulls postgres/kafka/ryuk into /home/codeuser/.local/share/docker
                              |
                              v
                    bind-mounted to host .<harness>project/docker --> image pulls survive relaunch
```

Host reachability is asymmetric: Testcontainers/Dev Services talk to the daemon over `DOCKER_HOST` and reach inner container ports over the dev container's own loopback, so no port publishing is needed for them. `mvn quarkus:dev` and an attached debugger are the only consumers of the host-published `8080`/`5005` ports (on host loopback, host numbers in the launch summary; see Troubleshooting above).

### Persistence Implementation

`launch.sh` pre-creates `.<harness>project/.serena` and the harness's own directory (`harness_host_prepare`: `.claude` for claude, `.pi` for pi) on the host and bind-mounts them to their `~/` counterparts, so changes inside the container persist directly to the host. `.m2` is mounted for the java, java-docker and java-angular variants, and `.<harness>project/Arduino` bind-mounts to `~/Arduino` for the arduino variant. java-docker additionally bind-mounts `.<harness>project/docker` to the inner Docker daemon's data-root (`~/.local/share/docker`), so pulled images persist across relaunches instead of being discarded like image-dev's ephemeral inner storage. The kicad variant bind-mounts `.<harness>project/kicad-3dmodels` to `/usr/share/kicad/3dmodels` and `.<harness>project/kicad-mcp` to `~/.local/share/kicad-mcp`.

Under the claude harness `.claude.json` uses two-mode persistence (pi persists everything under the `.pi` mount):
- **Consecutive launch:** `launch.sh` detects `"hasCompletedOnboarding": true` in `.claudeproject/.claude.json` and bind-mounts it to `~/.claude.json`. `launch.sh` makes this first-vs-consecutive decision once and passes it to the container as `CLAUDE_JSON_MOUNTED`, which `init-workspace.sh` uses instead of inspecting the file itself.
- **First launch:** `CLAUDE_JSON_MOUNTED=false` (or unset). An EXIT trap armed by `init-workspace.sh` copies `~/.claude.json` to `.claudeproject/.claude.json` when the session ends.

### Configuration

- **Serena config templates**: `resources/config/serena_config.java.yml` (java, java-docker, java-angular; upstream JDT-LS settings), `serena_config.cpp.yml` (c, c-pico, c-kmod, arduino, fnirsi1013d; clangd via `ls_path`), `serena_config.auto.yml` (every other variant). `init-workspace.sh` copies the variant's template to `~/.serena/serena_config.yml` on every launch, so template changes ship with the image
- **Claude config** (claude harness): Pulled from `github.com/largomodo/claude-config` (fork of `solatis/claude-config`)
- **REA MCP server and skill** (x86, 68k, android): `init-workspace.sh` registers `rea mcp` with the image ENV variables named by `REA_MCP_ENV_VARS` in the variant case table (`GHIDRA_INSTALL_DIR` for x86 and 68k; android adds the four `REA_*` provider paths) and `REA_MCP_INPUT_SCHEMA_PROFILE=compact` (remove-then-add on every launch, like Serena) and copies REA's bundled `reverse-engineer-anything` skill from `/opt/rea` into `~/.claude/skills`, next to the claude-config skills. The skill is not added to claude-config: that repository must stay mergeable with upstream and the copy must track the REA version baked into the image, so it is refreshed per launch and left untracked in the checkout (`git pull --rebase` never touches it; claude-config's allowlist `.gitignore` shows it under `git status` until that repository ignores `skills/reverse-engineer-anything/` itself). See Troubleshooting "x86 / 68k: REA tools don't appear"
- **Claude managed settings** (claude harness): `harness/claude/managed-settings.json` is copied to `/etc/claude-code/managed-settings.json` in the claude-env-base image. Claude Code reads this path on every startup and it outranks user/project/local settings, so these defaults apply to every variant and every mounted project regardless of the persisted `~/.claude/settings.json`. Currently: Artifact tool disabled (`enableArtifact: false` plus a `permissions.deny` rule for `Artifact`), the built-in WebFetch tool denied (`permissions.deny` rule for `WebFetch`; page fetching goes through `trafilatura` from the cli-tools venv instead, so the session receives locally extracted page text rather than a summary produced by a second model), the claude.ai session link omitted from commits (`attribution.sessionUrl: false`), and the classic terminal renderer selected (`tui: default`; the fullscreen renderer captures the mouse, which breaks native text selection, and because managed settings win, `/tui fullscreen` inside a session does not stick). WebSearch is unaffected. Verify inside a session with `/status` (the `Setting sources` line names the managed file).
- **Tool sheets**: `resources/tools/base.md` + `resources/tools/<variant>.md` are concatenated at build time and checked by `check-tools.sh`; `harness_provision` copies the result to the harness's session-context location on every launch (claude: `~/.claude/claude-env.md`; pi: `~/.pi/agent/APPEND_SYSTEM.md`), capped at 400/400/800 tokens (base/variant/concatenated, measured with tiktoken cl100k_base). claude-config's root `CLAUDE.md` imports it with `@claude-env.md`, so claude-env owns the tool content and claude-config owns only the import hook.
  `check-tools.sh` enforces the 400/400/800 caps at build time with the tiktoken encoding baked by `Dockerfile.base`; a sheet that grows past its cap fails the build. The tiktoken command in resources/tools/README.md measures a sheet while editing.

### CLI Tool Tiers

Tools are split into three tiers based on image size constraints (target: <5GB) and usage frequency.

**Tier 1 — System utilities (baked in via apt in Dockerfile.base):**
poppler-utils (needed for programmatic text extraction via pdftotext/grep; Claude Code's native PDF reading is visual-only), pandoc, sqlite3, graphviz, tesseract-ocr, shellcheck, ripgrep, fd-find, tree, unzip/zip/xz-utils, file, less, man-db, postgresql-client, imagemagick, librsvg2-bin (rsvg-convert is the SVG delegate magick calls; `dot -Tsvg` output is unreadable without it), ffmpeg, net-tools, dnsutils, iputils-ping, traceroute, strace, htop, ncdu. Note: `build-essential` in the base apt layer already provides gcc, g++, make — do not add them here.

**Tier 2 — Python CLI tools (baked in via uv, `/opt/cli-tools/.venv`):**
httpie (`http`), yq, csvkit, litecli, pgcli, trafilatura (`trafilatura -u <url> --markdown`; replaces the denied WebFetch tool). Installed unpinned so every build takes the latest release. Its default user agent is rewritten at every base build to the current Chrome stable major by `resources/scripts/trafilatura-ua.sh`, because publishers such as spiegel.de answer 403 to trafilatura's own UA and to stale browser UAs. trafilatura only honours `USER_AGENTS` from a non-default config, so the script edits one line of the installed package (`DEFAULT_HEADERS["User-Agent"]`, stable since v1.12.0) and verifies the effective header by importing the module; if upstream moves that line the base build fails with instructions, and `TRAFILATURA_UA_PATCH=skip ./build.sh` builds without the patch. `build.sh` passes an epoch build-arg so the layer never comes from cache. `resources/scripts/web-fetch.sh` (installed to `/usr/local/bin`) is the front end the web-fetch skill calls: one invocation tries the live fetch, then curl with the same Chrome UA, then the newest Internet Archive snapshot, and reports on stderr which stage produced the markdown and the snapshot date, because trafilatura's own `--archived` succeeds silently behind an ERROR line and never says which snapshot it used. Cloudflare JavaScript challenges are recognised by signature and go straight to the archive, since no user agent passes them.

These are installed in a dedicated venv separate from Serena's `~/serena/.venv` to prevent dependency conflicts. The venv bin directory is prepended to `PATH` so tools are available without activation.

> **Note:** For Java projects, the Gradle wrapper (`gradlew`) is the recommended build approach. A specific Gradle version is not baked into the image to avoid version mismatch with the wrapper's declared version.

## External References

*   **[largomodo/claude-config](https://github.com/largomodo/claude-config)** — Claude Code settings and prompts (forked from [solatis/claude-config](https://github.com/solatis/claude-config))
*   **[Pi coding agent](https://www.npmjs.com/package/@earendil-works/pi-coding-agent)** — the `pi` harness CLI, pinned by `PI_VERSION` in `harness/pi/Dockerfile`
*   **[oraios/serena](https://github.com/oraios/serena)** — Serena coding agent, pinned by the `SERENA_VERSION` build arg in `Dockerfile.base`; licensed GPL-3.0-or-later for the Serena application and MIT for SolidLSP; the image runs it unmodified
