# Troubleshooting

Symptoms and fixes, grouped by the bold entry titles; variant-specific entries start with the variant name. Back to the [README](../README.md).

## Serena tools don't appear in the agent (Claude Code or Pi)
The MCP registration runs on every launch (remove-then-add, so it converges after an image upgrade) but suppresses errors. Under the REPL agent interface Serena exposes only `mcp__serena__serena_repl` and `mcp__serena__initial_instructions`, so a tool list or allowlist that expects per-operation names such as `mcp__serena__find_symbol` shows none of them even when registration succeeded; `/mcp` should list the two REPL tools. If `/mcp` shows Serena as failed, run `mcp-reregister` in the container (the same registration pass the entrypoint runs, through the harness hook) and reload the session. Under Pi, `pi mcp list` connects to every registered server and exits with status 1 when one fails, and `~/.pi/agent/mcp.log` holds the servers' log messages.

## launch.sh refuses: the project last ran under another provider
A launch without `--provider` uses the harness default. When `<state folder>/.claude-env-provider` names a different provider, `launch.sh` stops before creating anything and prints the `--provider` to pass. Pass `--provider <name>` to keep the last provider, or to switch on purpose.

## launch.sh refuses: image label missing or different
Each harness image carries `LABEL claude-env.provider-api=1` and `launch.sh` holds the same number (`PROVIDER_API`). A different value, or a missing label on a non-default provider, stops the launch with the rebuild command; images built before the provider mechanism need one rebuild (`./build.sh --harness <name>`).

## Container exits: "no agent harness in this image"

You started `agent-env-common` or `agent-env-<variant>`, which carry no harness (a `docker compose build` run by hand produces only those). Launch `<harness>-env-<variant>`; build it with `./build.sh --harness <name> <tag> <variant>`.

## Build fails: "pull access denied" for `agent-env-...` or `<name>-env-install`

These images exist only locally and `build.sh` builds them in order. A `docker build -f harness/<name>/Dockerfile` or `docker compose build` run by hand needs the lower images under the same tag. Use `./build.sh`; the order it follows is in [building.md](building.md#build-steps).

## Container exits: "no model provider selected"
The image has no default provider (codex) and the container was started without `CLAUDE_ENV_PROVIDER`, for example by plain `docker run`. Start it with `./launch.sh --harness <name> --provider <name> <variant> <dir>`.

## Container exits: "provider '<name>' is not in this image"
The image lacks `/usr/local/share/claude-env/providers/<name>.sh`: it was built before that provider file existed. Rebuild with the command the message prints (`./build.sh --harness <name> <tag> <variant>`).

## Which provider is a running container using?
Run `echo $CLAUDE_ENV_PROVIDER` in the container; the Workspace Ready banner prints the same value and `.claude-env-provider` in the state folder records it.

## claude/gateway or claude/openrouter refuses: a stored credential would outrank the token
`launch.sh` refuses when `.claudeproject/.claude/.credentials.json` holds a stored login (`claudeAiOauth`), or when the stored settings (`.claudeproject/.claude/settings.json`, `settings.local.json`) set `ANTHROPIC_*` or an `apiKeyHelper`: Claude Code could send the session through that credential instead of the bearer token. Ways out: remove the stored login (`/logout` under `anthropic`, then relaunch), delete the offending settings keys, or use a fresh state folder. Project settings under `/workspace/.claude` only warn. The login refusal is kept as an error: token-only use writes no stored login, and the stub run cannot show which credential wins when both are present.

## After switching provider: model and session state
The `/model` choice and resumable sessions persist in the state folder across providers. Pick the model again after a switch, and do not `--resume` a session started under another provider. `/fast` needs versioned model IDs.

## Onboarding with only a gateway token
Claude Code's onboarding and the `.claude.json` first-launch handoff are expected to work unchanged when `ANTHROPIC_AUTH_TOKEN` is the only credential. Only an interactive first launch exercises them, so the stub run (`claude -p`) cannot confirm it: it is a manual check on a fresh state folder. If onboarding blocks the session, the remedy is a `provider_container_provision` in the gateway and openrouter provider files that sets `hasCompletedOnboarding` in `~/.claude.json` with `jq` when the file lacks it; the anthropic cell is unaffected.

## Recorded stub results
`tests/cell-request-shape.sh` runs the claude cells against `tests/stub-gateway.py`, which records only the method, path and authentication header names of each request. Results of the runs against `claude-env-c`:

- A1: `claude/gateway` with `-e ANTHROPIC_API_KEY=` and with `--drop-arg ANTHROPIC_API_KEY=` sends the same requests (`POST /v1/messages` with `Authorization`, no `x-api-key`), and the paired run is not harmful, so the empty pair stays (DL-028 branch: kept).
- A3: a fresh state folder with only `CLAUDE_CODE_OAUTH_TOKEN` (anthropic, pointed at the stub) writes no `.credentials.json`, so the stored-login refusal does not block token-only users from switching providers.
- A4: with `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1` set and `CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY=1` added, a `GET /v1/models` discovery request still reaches the stub, so the openrouter cell keeps both flags.
- A9: with a fixture `claudeAiOauth` login stored in the state folder, the gateway cell still sends `Authorization` only and no `x-api-key`; the stub does not record values, so which credential the header carried is not established. The refusal therefore stays an error (the conservative option).
- A2 (onboarding with only a gateway token): the automated part passes (a fresh project reaches the stub with only `ANTHROPIC_AUTH_TOKEN`); the interactive onboarding is a pending manual check.

## Indexing is slow or fails on first launch
LSP servers have a cold-start issue where their initial startup exceeds Serena's 10-second LSP timeout. The init script retries with 5-second delays between attempts. The number of retries is 3 for the Java-bearing variants (java, java-docker, java-angular) and 2 for every other variant that creates a Serena project. The Java and C/C++ language servers are baked into the image, so no download happens on first index; the Angular LS and other SolidLSP-managed servers still download once into `~/.serena`.

## image-dev / java-docker: Docker daemon fails to start (rootless DinD)
Rootless DinD requires kernel user namespace support (`sysctl kernel.unprivileged_userns_clone`). If `start-dockerd.sh` times out waiting for the daemon, check kernel support. The daemon's output is not shown on the terminal: it goes to `/run/claude-env/dockerd.log` inside the container, and the script prints the last lines of that file when startup fails. Fallback: replace `SECURITY_ARGS` in `launch.sh` with `--privileged` for privileged-mode DinD (no Dockerfile changes needed).

## image-dev / java-docker: fuse-overlayfs fails (slow builds or device error)
Requires `/dev/fuse` accessible via the `--device /dev/fuse` flag. If builds are unexpectedly slow or fail with storage driver errors, the daemon may have fallen back to `vfs`. Pass `--storage-driver vfs` explicitly in `start-dockerd.sh` to force vfs mode.

## image-dev: Inner images present after container restart
Inner daemon storage at `/home/codeuser/.local/share/docker` is in-container only (no host volume mount). Images are discarded on container exit by design. If images persist, a volume was mounted manually — remove it to restore ephemeral behavior.

## java-docker: inner images persist across relaunch
Unlike image-dev, java-docker bind-mounts `.<harness>project/docker` to the inner daemon's data-root so Testcontainers/Dev Services image pulls survive a relaunch. The host-side files under `.<harness>project/docker` are owned by subuids (100000+), not your host user, so removing them (e.g. to reclaim disk space or force a clean pull) requires `sudo rm -rf .<harness>project/docker`.
Mirrored in resources/tools/java-docker-notes.md (edit both)

## java-docker: switching storage drivers breaks the persisted data-root
If the inner daemon ever falls back between `fuse-overlayfs` and `vfs` (see the fuse-overlayfs entry above), the persisted `.<harness>project/docker` data-root is not portable between storage drivers. Wipe it with `sudo rm -rf .<harness>project/docker` before relaunching under a different driver, then let the daemon repopulate it.

## java-docker: cannot reach `mvn quarkus:dev` from the host
Quarkus dev mode binds `localhost` inside the container by default, so the host-published port 8080 (on host loopback; the host port may differ: see the launch summary and `CLAUDE_ENV_HOST_PORTS`) will not reach it even though `launch.sh` publishes it. Pass the host bind flag explicitly:
```bash
mvn quarkus:dev -Dquarkus.http.host=0.0.0.0
```

## java-docker: tests fail with opaque "container died" errors
The combined memory footprint of JDT-LS (`-Xmx2G`), the rootless `dockerd` daemon, the Surefire test JVM, and any Dev Services containers (postgres, kafka, etc.) is roughly 6GB. If the host runs out of memory, Testcontainers/Dev Services report the symptom (a container that unexpectedly exited) rather than the cause. Give the host at least 8GB of memory when running java-docker.

## Credentials not saved after first session
This happens if the container was killed with `docker kill` instead of `docker stop`. Re-launch and complete the onboarding flow again, then exit normally or use `docker stop`.

## Config clone fails on first launch (container exits)
Under the claude harness the container needs to reach `github.com` to clone configuration on first launch. If the clone fails, the container exits. Configure Docker's proxy settings or pre-populate `.claudeproject/.claude/` with your config files before launching.

## init-workspace.sh failure policy
Config copies (tool sheet, `serena_config.yml`) and the first claude-config clone are fatal: the container exits rather than present a shell that misrepresents the image. Serena project creation, indexing, MCP registration and config refresh warn and the shell still starts.

## Config update warns on subsequent launches (non-fatal)
On subsequent launches, the init script runs `git pull` to update config. If this fails (e.g., network unavailable), the container continues with the previously cloned config and prints a warning.

## Build fails at check-tools.sh
The sheet and the Dockerfile disagree: the message names the binary or the unset/empty variable. Edit `resources/tools/<variant>.md` or the Dockerfile — there is no skip flag by design. An "over its token budget" message means a sheet exceeds its cap (400 tokens per sheet, 800 concatenated): shorten it, or move workflow detail to the variant's notes file.

## Launch fails: container tool sheet not found
The image predates the concat+check RUN, or a variant Dockerfile lost its sheet COPY. Rebuild with `./build.sh`.

## Agents do not mention container tools
Check `/memory` for the `@claude-env.md` import. Run `check-tools.sh /usr/local/share/claude-env/claude-env.md` in the container to verify the sheet is self-consistent. A missing import usually means the `~/.claude` checkout predates the claude-config hook commit — run `git pull`.

## --raw-io: port I/O still fails with "Operation not permitted"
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

## c-kmod: `make` fails (`libdw.so.1`, missing `/lib/modules/<release>/build`, `Invalid module format`)
- `gendwarfksyms: error while loading shared libraries: libdw.so.1` (`Error 127`): the kernel's prebuilt build tools need `libdw1t64`, which `Dockerfile.c-kmod` installs; in an older image run `sudo apt-get update && sudo apt-get install libdw1t64`.
- `No rule to make target` under `/lib/modules/<release>/build`, or the launch warning "no kernel headers": install `linux-headers-$(uname -r)` on the host and relaunch (or install the same package inside the container for that session).
- `insmod: Invalid module format`: the module was built against other headers than the running kernel, typically after a host kernel update without a reboot or with a stale `build/`. Run `make clean && make`; the first word of `modinfo -F vermagic build/<module>.ko` must equal `uname -r`.
- Mirrored in resources/tools/c-kmod-notes.md (edit both)

## c-kmod: `rmmod` fails with "Module is in use"
- A host process holds one of the card's nodes; `fuser` inside the container only sees container processes, so its list is empty. Usually it is PipeWire/WirePlumber: stop it on the host with `systemctl --user stop pipewire.socket pipewire-pulse.socket wireplumber pipewire`, confirm `cat /sys/module/sc0710/refcnt` reads 0, and if it does not, `sudo fuser -v /dev/video0 /dev/snd/*` on the host names the holder (OBS, a browser, a portal camera session, the driver's own GUI). Start the units again afterwards.
- The driver Makefile's hint to run `sc0710-cli --unload` only works on the host.
- Mirrored in resources/tools/c-kmod-notes.md (edit both)

## c-kmod: `insmod` / `dmesg` "Operation not permitted", or a sysfs write fails
- `echo $CLAUDE_ENV_KMOD` prints `false`: the container was launched without `--kmod`. Capabilities and mounts are fixed at creation; exit and relaunch with `./launch.sh --kmod --pci-device <bdf> c-kmod <path>`.
- With `--kmod`, `Read-only file system` on a path outside `/sys/module` is intended: per-device attributes under `/sys/bus/pci/devices/<bdf>` (`hdr_tonemap`, V4L2 `dev_debug`) are written on the host with `sudo tee`. `Permission denied` on a module parameter means it is read-only (mode 0444); set it at load time with `make load LOAD_ARGS="..."`.
- The launch warning "Docker daemon is rootless or userns-remapped" means the capability cannot reach the host kernel at all.
- Mirrored in resources/tools/c-kmod-notes.md (edit both)

## c-kmod: `/dev/video0` missing or unusable after a module reload
- Device nodes are passed once, at container start. After every `make load` run `kmod-nodes`: it deletes the container's V4L2/ALSA nodes and recreates them from sysfs (a reload can renumber them, and a stale node with a reused number would open another host device). It needs a `--kmod --pci-device` launch; without `--kmod` there is no reload and the nodes stay as launched.
- `kmod-nodes` reporting no nodes means the driver did not bind or register: read `sudo dmesg`.
- Mirrored in resources/tools/c-kmod-notes.md (edit both)

## gowin: pragma protect / encrypted IP cores fail in OSS flow
The `fifo_hs.v` and other IP cores using `pragma protect` (encrypted IP) only work with the proprietary Gowin EDA (`gw_sh` or IDE). The OSS Yosys/Apicula flow cannot decrypt these cores. Use Gowin EDA for designs that require encrypted IP.
Mirrored in resources/tools/gowin-notes.md (edit both)

## gowin: USB device not detected (JTAG)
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

## gowin: Serial device not accessible after container start
Serial device nodes (`/dev/ttyUSB*`, `/dev/ttyACM*`) are bound at container start via `--device` flags. If the board is connected after `launch.sh` runs, the serial node will not be present inside the container. Connect the Tang Nano 4K before running `launch.sh`. JTAG via `/dev/bus/usb` (directory bind-mount) handles hot-plug for libusb-based tools such as `openFPGALoader --detect`.

## kicad: only the file-based (SWIG) backend works headless
The KiCAD-MCP-Server has two backends: SWIG (`import pcbnew`, edits `.kicad_pcb`/`.kicad_sch` files directly) and IPC (`kipy`, real-time control of a *running* KiCad). KiCad 9's IPC API requires a live GUI and offers no plot/export; a headless `api-server` only exists in KiCad 11. This container has no display, so it defaults to `KICAD_BACKEND=swig`. File-based design, DRC/ERC, and plotting work; live-UI synchronization does not. (To experiment with IPC you would need to add `xvfb`, run the KiCad GUI under it with the API server enabled, and set `KICAD_BACKEND=ipc`.)
Mirrored in resources/tools/kicad-notes.md (edit both)

## kicad: MCP tools don't appear / `No module named 'pcbnew'`
The MCP's Python backend imports `pcbnew` from the system `kicad` package (`/usr/lib/python3/dist-packages`). The MCP venv at `/opt/kicad-mcp/.venv` is created with `--system-site-packages` so it inherits those bindings, and registration points the Node layer at that interpreter via `KICAD_PYTHON`. The image build asserts `import pcbnew` succeeds, so a runtime failure usually means the registration env was lost — re-register with `mcp-reregister` and reload the session.

## kicad: libraries
The global `sym-lib-table` and `fp-lib-table` are the stock KiCad templates, baked into `~/.config/kicad/<major.minor>/`. kicad-cli writes `fp-lib-table` on first run but never `sym-lib-table`, and `~/.config` is not bind-mounted, so both tables are baked; the directory name follows `kicad-cli version`, so a KiCad upgrade keeps them where KiCad reads them. A project-local footprint library needs a project `fp-lib-table` with `${KIPRJMOD}` URIs.
Mirrored in resources/tools/kicad-notes.md (edit both)

## kicad: renders and 3D models
`kicad-cli pcb render` draws a bare board until `kicad-3dmodels <board>` has fetched the models. Models persist in `.<harness>project/kicad-3dmodels`. Run it explicitly before a render: no kicad-cli wrapper and no launch-time fetch calls it, because the 361 MB download is needed only by boards with missing stock models and a launch cannot know which board will be rendered. kicad-packages3d is 4.77 GB installed and a baked subset (about 1.1 GB) still misses the next board's connector, so the helper extracts only the files a board references (kilobytes) into `/usr/share/kicad/3dmodels`, persisted per project. The first fetch needs network, downloads the `.deb` into `/tmp` and runs `sudo apt-get update` when no apt lists exist. `${KIPRJMOD}` and absolute references are skipped as project-local; `${KISYS3DMOD}` and `.wrl` references from older boards count as stock. A model the helper lists as 'unresolved (not in kicad-packages3d <version>)' is absent from the kicad-packages3d version apt serves (renamed or dropped upstream between footprint and package versions): that part renders bare; the fix is a project-local model referenced through `${KIPRJMOD}`.
Mirrored in resources/tools/kicad-notes.md (edit both)

## kicad: JLCPCB parts database
Empty until the MCP tool `download_jlcpcb_database` runs (download about 436 MB; converted `jlcpcb_parts.db` measures 436 MB, 607,566 parts). It lives in `~/.local/share/kicad-mcp/jlcpcb_parts.db`, bind-mounted per project from `.<harness>project/kicad-mcp`. It is never baked and no start-up job refreshes it: stock figures are as of the catalog date, so a copy frozen at build time would present old stock as live, which misleads purchasing. Freshness is the agent's check: run `get_jlcpcb_database_stats` first and refresh with `force=true` when the catalog is older than a week. Web search is the fallback when the database is absent.
Mirrored in resources/tools/kicad-notes.md (edit both)

## kicad: autorouting details
`kicad-autoroute` exports `.dsn`, routes it with `freeroute` into `.ses`, imports the result into a `-routed.kicad_pcb` copy and never modifies the original; all three files land beside the input. For a single stage, call `kicad_specctra.py export`/`import` directly with the MCP venv interpreter (`/opt/kicad-mcp/.venv/bin/python`). freerouting needs Java 25 and `-Djava.awt.headless=true` (the `freeroute` wrapper sets this); `FREEROUTING_JAR` overrides the jar path and is part of the MCP registration above. Rules (clearance, track, via) come from the `.kicad_pro` beside the board, so set them first. Zones are not refilled; refill in pcbnew afterwards.
Mirrored in resources/tools/kicad-notes.md (edit both)

## kicad: kicad-cli specifics
kicad-cli has no 'update PCB from schematic'; the MCP `sync_schematic_to_board` and `create_board_from_schematic` tools do it and copy custom fields such as LCSC. Gerber layer names are `F.Silkscreen`/`B.Silkscreen`. `--use-drill-file-origin` is a bare flag.
Mirrored in resources/tools/kicad-notes.md (edit both)

## kicad: pcbnew scripting
Run scripts with `/opt/kicad-mcp/.venv/bin/python`. Filter the 'Adding duplicate image handler' and 'swig/python detected a memory leak' lines with `grep -v`.
After `BOARD.Remove(item)`, a later `pcbnew.LoadBoard()` in the same process returns an unusable object (no attribute Zones, not iterable, or exit 139); use `BOARD.RemoveNative(item)` or remove in a separate process. Edit existing objects in place where possible (SetStart, SetEnd, Outline().SetPoint).
Mirrored in resources/tools/kicad-notes.md (edit both)

## x86 / 68k / android: REA tools don't appear in Claude Code
`init-workspace.sh` registers the `rea` MCP server on every launch (remove-then-add, so a changed env block converges after an image upgrade) and copies REA's bundled `reverse-engineer-anything` skill from `/opt/rea` into `~/.claude/skills`, next to the claude-config skills. The copy is untracked in that checkout (claude-config's allowlist `.gitignore` negates `skills/**`, and a `.gitignore` negation outranks `.git/info/exclude`, so only a `skills/reverse-engineer-anything/` line in claude-config's own `.gitignore` would hide it from `git status`); `git pull --rebase` only touches tracked paths and never conflicts with it. If `/mcp` shows `rea` as failed, run `mcp-reregister` (it registers the variant's env block, including android's provider paths) and reload the session.
`rea doctor --provider ghidra --json` validates the Ghidra (12.2 or a later 12.x) + JDK pairing REA admits; `rea mcp doctor --json` starts the stdio server and checks its ~270-tool catalog. The compact input-schema profile is REA's own recommendation for Claude Code. `rea update` is unsupported inside the image (root-owned prefix); bump `REA_VERSION` in docker-compose.yml instead. REA runs on the Node at `/opt/node` (`REA_NODE_VERSION`), which PATH puts ahead of the apt `/usr/bin/node`; REA exits at startup on the apt Node, so `/usr/local/bin/rea` is a wrapper that prepends `/opt/node/bin` and works from any PATH (sudo, an MCP entry). A Node version message from REA means it was started some other way, e.g. through `/opt/rea/bin/rea` directly. `sudo npm` resolves the apt npm; use `sudo /opt/node/bin/npm`.
Mirrored in resources/tools/rea-notes.md (edit both)

## x86 / 68k / android: REA's first Ghidra query times out or a target is refused
`open_binary` only binds the target; the first analysis call runs the Ghidra import plus auto-analysis under a 330-second deadline (`REA_GHIDRA_STARTUP_TIMEOUT_MS` raises it, `GHIDRA_HEADLESS_MAXMEM` bounds the JVM, default 2G). Change the env on the registration, then close and reopen the binary. REA admits header-detected ELF/PE/Mach-O/DOS MZ; DOS COM needs `format: "dos-com"`, and a headerless image needs `format: "raw-binary"` with `architecture` (x86, x86_64, arm, arm64, 6502, m68k) and `entry_point` (where file offset 0 is mapped, e.g. a Neo Geo P-ROM at `0x000000`). SNES/65816 ROMs are not admitted; use the snes variant's `snes-analyze`. Every session is an ephemeral, read-only Ghidra project: nothing lands in `/workspace` and annotations vanish on close, so export an evidence bundle first.
Mirrored in resources/tools/rea-notes.md (edit both)

## snes: 65816 import fails with `Compiler spec "default" is not supported`
Ghidra 12.1 and later have no `type` attribute on `<prototype>` in the compiler-spec schema, and ghidra-65816 v0.1.0 (written for 12.0.3) still carries `type="unknown"` on its `__unknowncall` prototype, so the validator rejects `65816.cspec` at import. `Dockerfile.snes` strips the attribute at build time behind a grep guard that fails the build once an upstream release no longer needs the patch. Seeing this error at runtime means the image was built without that step.

## snes: build fails in the SnesLoader Gradle step (`Requires at least Gradle 9.1`, `method does not override or implement a method from a supertype`, or one of the `ERROR: ... drop ...` guard messages)
ghidra-snes-loader v0.1.0 targets Ghidra 12.0.3, and `Dockerfile.snes` patches it for the pinned Ghidra inside the build `RUN`. Ghidra 12.2's `support/buildExtension.gradle` refuses a Gradle below 9.1 while the release ships a Gradle 8.5 wrapper, so the wrapper's `distributionUrl` is repointed at `SNES_GRADLE_VERSION` with `SNES_GRADLE_SHA256` as its `distributionSha256Sum`; Gradle 9.1 runs on the image's JDK 25, so no separate build JDK exists. Ghidra 12.2 also changed `Loader.supportsLoadIntoProgram()` to take a `Program`, so one `sed` adds the parameter to the loader's override. Each patch sits behind a grep guard that fails the build with a "drop this patch" message once a SnesLoader release no longer matches it; a compile error in this step after a Ghidra bump means the Loader API moved again. The `SNES_GRADLE_*` ARGs and both patches can be dropped once a SnesLoader release ships a Gradle 9.1+ wrapper and the 12.2 Loader signature.

## gowin: ftdi_sio driver conflict (FTDI VID boards only)
If your board uses FTDI VID `0x0403`, the host kernel may autobind the `ftdi_sio` driver, which blocks libusb access from inside the container. Unload the driver on the host before running `openFPGALoader`:
```bash
sudo rmmod ftdi_sio
```
To rebind after flashing: `sudo modprobe ftdi_sio`.
This does not affect boards with Sipeed VID `0x28e9`; the BL702 chip with Sipeed VID does not trigger `ftdi_sio` autobind. On modern kernels (5.x+), `USBDEVFS_DISCONNECT` requires only device node write access, not `CAP_SYS_RAWIO`; adding that capability weakens isolation for Sipeed VID boards that do not trigger `ftdi_sio`.

## gowin: Recommended flashing tool
Use `openFPGALoader` for flashing from inside the container. It is libusb-based, requires no GUI, and supports Tang Nano 4K directly:
```bash
openFPGALoader --cable tangnano4k --detect
openFPGALoader --cable tangnano4k --board tangnano4k bitstream.fs
```
The bundled Gowin Programmer (`/opt/gowin-eda/Programmer/bin`) is available but its USB enumeration in headless mode is untested.

## gowin: Standard edition requires Sipeed license server
The Education edition (default) needs no license. If you override to the Standard edition with `--build-arg GOWIN_EDA_URL=...`, Gowin EDA will prompt for a license server at startup. Use Sipeed's free online server: `gowinlic.sipeed.com:10559`.

## gowin: CDN download fails at build time
If `curl` fails with a non-200 error or the file-size guard triggers, the Gowin EDA CDN URL may have changed. Update `GOWIN_EDA_URL` in `Dockerfile.gowin` or override via `--build-arg GOWIN_EDA_URL=<new-url>`. The current default is the Education edition V1.9.11.03 on `eda.gowinsemi.cn`; the former host `cdn.gowinsemi.com.cn` answers 404 for every file.

## gowin: Referer header on Gowin downloads
The former Gowin CDN at `cdn.gowinsemi.com.cn` required the `Referer: https://www.gowinsemi.com/` header, and the Dockerfile still sends it to `eda.gowinsemi.cn`. Without it the former CDN returned error HTML with HTTP 200 — no download error, silent extraction failure with no diagnostic trail. The Dockerfile includes this header; if you replicate the download outside Docker, include `--referer https://www.gowinsemi.com/`.

## gowin: Education vs Standard edition device support
The Education edition (default) supports Tang Nano 1K/4K/9K/20K and Primer 20K/25K without a license server.
The Standard edition supports additional devices and IP cores but requires Sipeed's license server at `gowinlic.sipeed.com:10559`.
Override: `--build-arg GOWIN_EDA_URL=https://eda.gowinsemi.cn/Gowin_V1.9.12.04_linux.tar.gz`

## gowin: Programmer bundled in EDA tarball
The Gowin Programmer binary is bundled inside the EDA tarball and accessible at `/opt/gowin-eda/Programmer/bin`. For Linux flashing, `openFPGALoader` is recommended. The bundled Programmer is available for edge cases requiring proprietary programming features.

## gowin: nextpnr-gowin is a transitional package
`nextpnr-gowin` is a transitional package that maps to `nextpnr-himbaechel` in newer Ubuntu versions. If `apt-get install nextpnr-gowin` fails on a future Ubuntu release, replace it with `nextpnr-himbaechel` in `Dockerfile.gowin`.

## gowin: GW1NSR primitives may fail in OSS flow
The GW1NSR-4C (Tang Nano 4K) has less complete Yosys/Apicula support than simpler GW1N parts. Primitives including PLLVR, OSER10, and TLVDS_OBUF may fail in the OSS flow. Verify designs using these primitives against Gowin EDA (`gw_sh`) if OSS synthesis or PnR reports unknown primitives.

## arduino: upload fails with `avrdude: stk500_recv(): programmer is not responding`
The Nano's serial bootloader is either Optiboot (genuine boards, 115200 baud) or ATmegaBOOT (most clones, 57600 baud); nothing in the image can detect which one a board carries. Retry compile and upload with `arduino:avr:nano:cpu=atmega328old`:
```bash
arduino-cli compile -b arduino:avr:nano:cpu=atmega328old <sketch>
arduino-cli upload -p /dev/ttyUSB0 -b arduino:avr:nano:cpu=atmega328old <sketch>
```
Mirrored in resources/tools/arduino-notes.md (edit both)

## arduino: board missing from `arduino-cli board list`
Device nodes are bound at container start, so connect the board before running `./launch.sh` — a hot-plugged board needs a relaunch. Check `dmesg` on the host for `ch341`/`ftdi_sio` messages. On Ubuntu hosts, `brltty` can claim a CH340 device (`1a86:7523`) — remove it or add a udev override. Non-Ubuntu hosts whose `dialout` GID differs from 20 need `--privileged`, the same caveat gowin documents for `plugdev`.
Mirrored in resources/tools/arduino-notes.md (edit both)

## arduino: `.ino` sketch is not indexed by Serena
clangd only sees `.c`/`.h`/`.cpp` files, so an `.ino`-only sketch reports no source files. Generate a compile database and link it next to the sources:
```bash
arduino-cli compile -b arduino:avr:nano --only-compilation-database --build-path build <sketch>
ln -s build/compile_commands.json compile_commands.json
```
A thin `.ino` with logic in `.cpp`/`.h` files lets clangd index the project.
Mirrored in resources/tools/arduino-notes.md (edit both)

## arduino: two avr-gcc versions
apt's `avr-gcc` (14.2) sits on PATH for bare-metal projects and ELF inspection (`avr-size`, `avr-objdump`); arduino-cli always compiles and flashes with the `arduino:avr` core's own bundled avr-gcc, shown by `arduino-cli compile -v` printing a path under `/opt/arduino15/packages/arduino/tools/avr-gcc/`.
Mirrored in resources/tools/arduino-notes.md (edit both)

## fnirsi1013d: `launch.sh` refuses with "is mounted on the host"
- The desktop auto-mounted the device's FAT partition. `udisksctl unmount -b /dev/sdX1` (the message names the node), then launch again.
- To stop it for good, install `resources/udev/99-usb-disk-noautomount.rules` and re-plug (see `resources/udev/README.md`).
- Mirrored in resources/tools/fnirsi1013d-notes.md (edit both)

## fnirsi1013d: `/dev/usbdisk` missing, "Permission denied", or I/O errors
- Missing, and `echo $CLAUDE_ENV_USB_DISK` prints nothing: the container was launched without `--usb-disk`. Devices are fixed at creation; exit and relaunch with `./launch.sh --usb-disk <vid:pid> fnirsi1013d <path>`.
- "Permission denied": `ls -ln /dev/usbdisk` should show group 6 (`disk`). A host that owns `/dev/sd*` with another group needs `sudo` inside the container; `launch.sh` refuses a rootless or userns-remapped Docker daemon, which cannot pass the node at all.
- I/O errors, or `blockdev --getsize64 /dev/usbdisk` no longer matches: the device was re-plugged or reset and the nodes are stale. Stop writing, exit and relaunch.
- Mirrored in resources/tools/fnirsi1013d-notes.md (edit both)

## fnirsi1013d: `fdisk`/`sfdisk` says re-reading the partition table failed
- Expected: BLKRRPART needs `CAP_SYS_ADMIN`, which the container does not have. The table was written. The host's udev usually re-reads it once the writer closes the disk, so the `/dev/usbdisk<n>` nodes may point at partitions that moved or are gone, and new partitions have no node. Re-plug the device and relaunch.
- Mirrored in resources/tools/fnirsi1013d-notes.md (edit both)

## android: host adb server and relay
The container has no devices and no privileges; `adb` and Frida reach devices through the host's adb server via a socat relay `127.0.0.1:5037` -> `$ADB_HOST_SERVER` (default `host.docker.internal:5037`, overridable in the host shell or `.env`) started by `init-workspace.sh`. On the host run `adb kill-server; adb -L tcp:<docker0-ip>:5037 server nodaemon &` (docker0 IP from `ip -4 addr show docker0`, usually 172.17.0.1); `adb -a` also works but binds every interface and needs a firewall rule. A server bound to docker0 is reachable, unauthenticated, from every container on the default bridge and from local processes, so start it only for dynamic sessions and `adb kill-server` afterwards; an optional host firewall rule can limit tcp/5037 on docker0. If the host server is down or not bound to the docker0 IP, socat still accepts locally and closes after its upstream connect fails, so `adb devices` shows a connection/protocol error instead of "daemon not running". Check `ss -ltn | grep 5037` on the host, `echo $ADB_HOST_SERVER` and `getent hosts host.docker.internal` in the container, and `.<harness>project/adb-relay.log`.
socat dials the host server per connection, so the relay starts cleanly even when the host server is down. The relay exists because Frida's adb client ignores `ADB_SERVER_SOCKET` and dials 127.0.0.1:5037, so setting that variable alone would leave Frida without a device path.
Mirrored in resources/tools/android-notes.md (edit both)

## android: frida-server and mitmproxy
Push `/opt/frida-server/frida-server-17.23.2-android-{arm64,x86_64}` to `/data/local/tmp` on a rooted device or emulator, `chmod 755`, run as root; frida-server, pip frida and REA's npm frida are all 17.23.2. For traffic capture run `adb reverse tcp:8080 tcp:8080` and `mitmdump -p 8080 -w flows.mitm` with the device proxy at `127.0.0.1:8080`; launch.sh publishes 8080 on host `127.0.0.1` only, so a Wi-Fi proxy pointing at the host's LAN IP does not work. Host port 8080 is never moved (adb reverse pairs it), so a busy host 8080 refuses the launch, for example while a java-docker, java-angular or second android container holds it. Apps targeting API 24+ ignore user CA certificates unless the device is rooted or the app is patched.
Mirrored in resources/tools/android-notes.md (edit both)

## Multi-user and macOS launch errors
- `the project is not shared into the Colima VM` or `the project path is not shared`: the VM mounts an empty directory for that path. Colima: put the project under `$HOME`, or add its path to `mounts:` in `colima.yaml` together with `$HOME`. Docker Desktop: add it under Settings > Resources > File sharing.
- `the state folder ... belongs to uid N`: a different user created `.<harness>project`; each user needs their own checkout or state folder.
- `predates the runtime user remap`: the image lacks the `claude-env.entrypoint` label; rebuild with `./build.sh --harness <h> <tag> <variant>`.
- `the Docker daemon remaps user namespaces`: a userns-remapped rootful daemon makes container root a subuid; use a daemon without `userns-remap` or rootless Docker.
- image-dev and java-docker on a rootless daemon: refused, they need a rootful daemon.
- `port is already allocated` from docker: another launch took a probed port at the same moment; relaunch.
- `EACCES` in `/workspace` on macOS: virtiofs caches the owner as whichever UID looked last; keep root out of `/workspace` during parallel installs.
- java-docker: a `.<harness>project/docker` data-root written under a different UID has to be removed before the next user's launch.

## android: blutter first run, Il2CppDumper and JADX timeouts
blutter's first run per Dart version clones and builds the Dart SDK (network, several minutes) into `.<harness>project/blutter`; later runs reuse it. `il2cppdumper` runs the net7 release on .NET 10 through `DOTNET_ROLL_FORWARD=Major`. JADX operations have a 120 s deadline by default; `REA_JADX_OPERATION_TIMEOUT_MS` and `REA_JADX_HEAP_MIB` raise it through the registration env.
Mirrored in resources/tools/android-notes.md (edit both)
