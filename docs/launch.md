# Launching a container

Everything `launch.sh` does beyond the basic command in the [README](../README.md): harness and provider selection, what happens at startup, the dashboard and published ports. Hardware switches are in [hardware-access.md](hardware-access.md).

## Prerequisites

*   **Docker** (tested with Docker Engine 24+; Docker Desktop also works). On macOS (Apple Silicon): Colima or Docker Desktop plus a docker CLI that has the `compose` and `buildx` plugins, a VM with at least 4 CPUs and 8 GB (`colima start --cpu 4 --memory 8`), and projects under `$HOME` (or an added Colima mount whose `mounts:` list also names `$HOME`); see [multi-user-macos.md](multi-user-macos.md)
*   **Internet access** at container startup — the init script clones configuration from GitHub (`largomodo/claude-config`) on first launch and pulls updates on subsequent launches
*   **Model provider credentials** — one credential for the provider you launch with (`anthropic` for Claude Code, `openrouter` for Pi and OpenCode, by default); see [providers.md](providers.md)

## Command

Mount a local project directory to the container's workspace:
```bash
./launch.sh [--harness <name>] [--provider <name>] [--raw-io] [--kmod] [--pci-device <bdf>] [--usb-disk <vid:pid>] <variant> /path/to/your/project [tag]
```

`--harness <name>` (default `claude`) selects the image family `<name>-env-<variant>` and the state folder `.<name>project/`; like `--raw-io` it is command-line only, so a `HARNESS` line in `.env` cannot redirect a launch. Pi: `./launch.sh --harness pi <variant> /path/to/your/project`.

`--provider <name>` selects the model provider for the session, independently of the harness. A provider is a file `harness/<harness>/providers/<name>.sh`; `claude` defaults to `anthropic` and `pi` to `openrouter`, and a harness without a default provider requires `--provider`. Like `--harness` it is command-line only: a `PROVIDER` line in `.env` is ignored, because the provider decides which company receives the session's content. The same reason makes provider provisioning fatal (a failed write stops the launch, never falls back to another provider) and gives codex no default provider, so it always requires `--provider`. A launch without `--provider` never switches a project away from the provider it last used: `launch.sh` compares the harness default with `<state folder>/.claude-env-provider` and refuses on a mismatch, naming the `--provider` to pass. The launch summary prints a `Provider:` line after `Harness:`.

## Startup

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

## Published ports

> **Note:** Published ports bind `127.0.0.1` and take the first free host port from the nominal one upward (probed on the IPv4 and IPv6 loopback). `CLAUDE_ENV_PORT_<container-port>` (24282, 8080, 4200, 5005; shell or `.env`, the shell wins) pins a host port; an invalid pin refuses the launch. `CLAUDE_ENV_PUBLISH_ADDRESS` (an IP literal) replaces `127.0.0.1` for the app ports 8080 and 4200 only, with a warning when it is not loopback; the dashboard and JDWP 5005 stay on loopback, and `0.0.0.0` is the only LAN value that works on Colima. android's 8080 is fixed on `127.0.0.1` (adb reverse pairs it): it is never shifted and a busy host 8080 stops the launch. Inside the container `CLAUDE_ENV_HOST_PORTS` lists the mappings (`24282=24283 8080=8081`); it is launch-time only. Two launches that probe the same port at the same moment can collide: docker run then exits 125 and the launcher prints a relaunch hint.
