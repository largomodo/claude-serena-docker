# claude-env

Docker images that give an AI coding agent a complete, disposable workstation for one project: the agent CLI, the [Serena](https://github.com/oraios/serena) code-navigation server and a domain toolchain, with your project mounted at `/workspace`.

Pick a **variant** for the toolchain (Java, C, firmware, reverse engineering, FPGA, PCB and more), a **harness** for the agent (Claude Code by default, or Pi, Codex, OpenCode) and launch it against a project directory. Configuration, credentials and caches persist in one folder inside the project, so the container itself can be thrown away.

> [!WARNING]
> The agent runs without permission prompts: inside the container `claude` is aliased to `claude --dangerously-skip-permissions`, and Pi, Codex and OpenCode run every tool call unasked. The container is the sandbox. It can read and change everything in the mounted project and can reach the network.

## Requirements

- Linux with Docker Engine 24 or later, including the `compose` and `buildx` plugins. macOS on Apple Silicon works for the `java` and `java-angular` variants (see [macOS](#macos-and-shared-machines)).
- Internet access when a container starts: the claude harness clones its configuration from GitHub on first launch.
- A credential for the model provider you use (see [Providers](#harnesses-and-providers)).

## Quick start

```bash
cp .env.example .env            # then set CLAUDE_CODE_OAUTH_TOKEN (optional, see below)
./build.sh latest java          # build the java variant; takes several minutes
./launch.sh java ~/src/my-project
```

The launch prints a summary (harness, provider, published ports) and drops you into a shell in `/workspace`. Start the agent there:

```bash
claude
```

Serena is already registered as an MCP server, and its dashboard is at the URL the launch summary prints (`http://localhost:24282/dashboard/` when that port is free).

<details>
<summary>What the three commands do</summary>

- `cp .env.example .env`: `.env` holds provider credentials and optional port settings. It is gitignored. Without `CLAUDE_CODE_OAUTH_TOKEN`, Claude Code asks you to log in on first launch.
- `./build.sh latest java`: builds the images in order: `agent-env-common` (shared base), `agent-env-java` (the java toolchain, no agent), `claude-env-install` (Claude Code installed once, to be copied from) and `claude-env-java` (Claude Code on top), all tagged `latest`. Your UID and GID are baked in so files in the project stay yours.
- `./launch.sh java <path>`: runs `claude-env-java` with `<path>` mounted at `/workspace` and the state folder `<path>/.claudeproject/` mounted over the agent's configuration directories.

</details>

> [!IMPORTANT]
> Stop a container with `exit` or `docker stop`, not `docker kill`. On the first launch the Claude credentials are saved when the session ends, and a kill skips that step.

## Variants

| Variant | For | Main tools |
| --- | --- | --- |
| `java` | Java development | JDK 25, JDT-LS with Lombok, Maven |
| `java-docker` | Java with container workflows (Testcontainers, Quarkus Dev Services) | `java` plus a rootless Docker daemon inside the container |
| `java-angular` | Fullstack Java and Angular | `java` plus Node 24 and the Angular CLI |
| `c` | C and C++ development | clangd |
| `c-pico` | Raspberry Pi Pico firmware | Pico SDK, RISC-V toolchain, picotool, OpenOCD |
| `c-kmod` | Linux kernel modules | host kernel headers, kmod, v4l-utils, alsa-utils |
| `arduino` | Arduino Nano / AVR firmware | arduino-cli with the arduino:avr core, avrdude, simavr |
| `fnirsi1013d` | FNIRSI-1013D oscilloscope firmware | sunxi-tools, binwalk, bare-metal ARM toolchain, radare2 |
| `x86` | x86 and DOS binary analysis | Ghidra, REA MCP server, nasm, radare2 |
| `68k` | 68000 and Neo Geo development | MAME, VASM, VLINK, Ghidra, REA MCP server |
| `snes` | SNES ROM analysis | Ghidra with a SNES loader, nasm, radare2 |
| `android` | Android app reverse engineering | Ghidra, REA, JADX, Apktool, Frida, mitmproxy |
| `gowin` | Gowin FPGA development (Tang Nano) | Gowin EDA, Yosys, nextpnr, openFPGALoader |
| `kicad` | KiCad PCB design | KiCad 9, KiCad MCP server, freerouting |
| `image-dev` | Building and testing these images | Docker Engine with a rootless daemon inside the container |

Every variant also carries the common tools (Python with `uv`, Node.js, ripgrep, jq, pandoc, sqlite and others). The full table with tool versions and the language Serena indexes per variant is in [docs/variants.md](docs/variants.md).

## Harnesses and providers

The harness is the agent CLI in the container; the provider is the service that receives the session. Both are chosen on the command line, never in `.env`.

| Harness | Start command | `anthropic` | `gateway` | `openrouter` |
| --- | --- | --- | --- | --- |
| `claude` (default) | `claude` | default | yes | yes |
| `pi` | `pi` | - | yes | default |
| `codex` | `codex` | - | yes | yes |
| `opencode` | `opencode` | - | yes | default |

`codex` has no default provider, so it always needs `--provider`. Each harness is its own image family, so build it first:

```bash
./build.sh --harness pi latest c
./launch.sh --harness pi c ~/src/my-project
```

| Provider | Credential in `.env` |
| --- | --- |
| `anthropic` | `CLAUDE_CODE_OAUTH_TOKEN` (optional; interactive login otherwise) |
| `openrouter` | `OPENROUTER_API_KEY` |
| `gateway` (a company LLM gateway) | `GATEWAY_API_KEY`, `GATEWAY_BASE_URL` and model variables per harness |

Only the selected provider's variables are passed to the container, and a project keeps the provider it last used unless you pass `--provider`. All variables, the routing rules and per-harness notes are in [docs/providers.md](docs/providers.md).

## Usage

### Build

```bash
./build.sh [--harness <name>] [tag]             # all 15 variants
./build.sh [--harness <name>] [tag] <variant>   # one variant
./build.sh --refresh [...]                      # rebuild without the build cache (apt and base-image updates)
./build.sh --refresh-harness [...]              # re-run only the harness install (updates Claude Code)
```

A single positional argument is the tag, not a variant: `./build.sh java` builds every variant with the tag `java`. Use `./build.sh latest java` for the java variant. Build steps, the build cache and refresh switches, migration from the older layout and version pins are in [docs/building.md](docs/building.md).

### Launch

```bash
./launch.sh [--harness <name>] [--provider <name>] [--raw-io] [--kmod] [--pci-device <bdf>] [--usb-disk <vid:pid>] <variant> /path/to/your/project [tag]
```

| Option | Applies to | Effect |
| --- | --- | --- |
| `--harness <name>` | all | Agent CLI and image family; default `claude` |
| `--provider <name>` | all | Model provider for this session; default depends on the harness |
| `--raw-io` | all | Adds `CAP_SYS_RAWIO` for raw I/O port access |
| `--pci-device <bdf>` | `c-kmod` | Passes the video and audio nodes of one PCI device |
| `--kmod` | `c-kmod` | Lets the container load modules into the host kernel |
| `--usb-disk <vid:pid>` | `fnirsi1013d` | Passes one USB disk as `/dev/usbdisk` for raw read and write |

> [!CAUTION]
> `--kmod` makes root in the container equivalent to root on the host, `--raw-io` allows writes to host I/O ports, and `--usb-disk` lets anything in the container overwrite the whole disk. Read [docs/hardware-access.md](docs/hardware-access.md) before using them.

Run one container per project at a time. Startup steps, the dashboard and the rules behind `--harness` and `--provider` are in [docs/launch.md](docs/launch.md).

### Ports

Published ports bind to `127.0.0.1` and move to the next free host port when the usual one is taken; the launch summary lists each mapping.

| Container port | Used by | Variants |
| --- | --- | --- |
| 24282 | Serena dashboard | all |
| 8080 | Application backend | `java-docker`, `java-angular` |
| 4200 | `ng serve` | `java-angular` |
| 5005 | Java debugger | `java-docker`, `java-angular` |
| 8080 | mitmdump, fixed (never moved) | `android` |

| Variable (`.env` or shell) | Default | Effect |
| --- | --- | --- |
| `CLAUDE_ENV_PORT_<container-port>` | first free port | Pins the host port, for example `CLAUDE_ENV_PORT_8080=9080` |
| `CLAUDE_ENV_PUBLISH_ADDRESS` | `127.0.0.1` | Address for the application ports 8080 and 4200 only, for LAN access |

### State and persistence

Everything that must survive a restart lives in `<project>/.<harness>project/` (`.claudeproject/`, `.piproject/`, `.codexproject/`, `.opencodeproject/`). It holds the agent's configuration and credentials, Serena's data and index, shell history and per-variant caches such as `~/.m2`. The folder ignores itself in git. Delete it to start from scratch. Details are in [docs/persistence.md](docs/persistence.md).

## macOS and shared machines

- **macOS (Apple Silicon):** the `java` and `java-angular` variants build and run on Colima or Docker Desktop. Give the VM at least 4 CPUs and 8 GB (`colima start --cpu 4 --memory 8`) and keep projects under `$HOME`. The hardware options are refused there.
- **Several users, one image:** an image built by one user works for others; the container adjusts its user to the caller at start.
- **Rootless Docker:** the session runs as container root, which is your own user on the host. `image-dev` and `java-docker` need a rootful daemon.

Limits and mechanics are in [docs/multi-user-macos.md](docs/multi-user-macos.md).

## Common problems

| Symptom | What to do |
| --- | --- |
| Serena shows as failed under `/mcp` | Run `mcp-reregister` in the container, then reload the session |
| Indexing times out on first launch | Run `serena project index` again; language servers need a warm-up |
| No source detected, or the wrong language indexed | `serena project create --language <lang> --index` |
| Credentials are gone after the first session | The container was killed; launch again, log in, and leave with `exit` or `docker stop` |
| `launch.sh` refuses: project last ran under another provider | Pass `--provider <name>` to keep that provider or to switch on purpose |
| `launch.sh` refuses: image label missing or different | Rebuild the image: `./build.sh --harness <name> <tag> <variant>` |

More entries, including the variant-specific ones, are in [docs/troubleshooting.md](docs/troubleshooting.md).

## Documentation

- [docs/launch.md](docs/launch.md): startup sequence, dashboard, ports in detail
- [docs/providers.md](docs/providers.md): credentials, routing rules, notes for Pi, Codex and OpenCode
- [docs/variants.md](docs/variants.md): full variant table, language detection, java-docker and java-angular notes
- [docs/hardware-access.md](docs/hardware-access.md): `--raw-io`, `--kmod` with `--pci-device`, `--usb-disk`
- [docs/building.md](docs/building.md): build steps, build cache and refresh switches, migration from the older layout, version pins
- [docs/persistence.md](docs/persistence.md): what is kept and where
- [docs/multi-user-macos.md](docs/multi-user-macos.md): shared machines, rootless Docker, macOS
- [docs/troubleshooting.md](docs/troubleshooting.md): symptoms and fixes
- [docs/architecture.md](docs/architecture.md): directories, harness layout, container lifecycle, adding a harness or provider

## Tests

```bash
./tests/launch-providers.sh             # launcher and build.sh, no Docker daemon needed
./tests/portability-lint.sh             # bash 3.2 rules for the host scripts
./tests/pi-container-providers.sh       # likewise codex- and opencode-
./tests/entrypoint-remap.sh             # needs the built claude-env-c image (and agent-env-c for the layer check)
./tests/cell-request-shape.sh <harness> <provider>   # needs built images
```

## Related projects

- [oraios/serena](https://github.com/oraios/serena): the Serena coding agent, run unmodified. The application is licensed GPL-3.0-or-later, SolidLSP MIT.
- [largomodo/claude-config](https://github.com/largomodo/claude-config): the Claude Code settings and prompts the claude harness pulls, a fork of [solatis/claude-config](https://github.com/solatis/claude-config).
- [Pi coding agent](https://www.npmjs.com/package/@earendil-works/pi-coding-agent): the `pi` harness CLI.
