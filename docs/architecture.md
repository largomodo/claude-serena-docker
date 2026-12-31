# Architecture

How the images and scripts fit together, for contributors and maintainers. Back to the [README](../README.md).

## Components

*   **Base:** Ubuntu 26.04
*   **Runtime:** Python 3 (managed via `uv`); Temurin JDK 25 in the java, java-docker, java-angular, x86, snes, 68k, kicad and android variants
*   **Agent Stack:**
    *   **Claude Code:** CLI interface for Anthropic's models (harness `claude`, the default).
    *   **Pi:** `pi` CLI (npm `@earendil-works/pi-coding-agent`, pinned by `PI_VERSION` in `harness/pi/Dockerfile`) that reaches models through the provider chosen at launch, OpenRouter by default (harness `pi`).
    *   **Codex:** `codex` CLI (npm package, pinned by `CODEX_VERSION` in `harness/codex/Dockerfile`) that reaches models through the provider chosen at launch; `--provider` is required (harness `codex`).
    *   **OpenCode:** `opencode` binary from the GitHub release tarball, pinned by `OPENCODE_VERSION` and per-architecture SHA-256 values in `harness/opencode/Dockerfile`; it reaches models through the provider chosen at launch, OpenRouter by default (harness `opencode`).
    *   **Serena:** Autonomous agent acting as an MCP (Model Context Protocol) server.

## Key Directories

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
- `/opt/ghidra/` — Ghidra installation (`$GHIDRA_INSTALL_DIR` in x86, 68k and android; x86, snes, 68k and android variants), installed by `resources/snippets/shared/install-ghidra.sh` from the `x-ghidra-toolchain` pins in docker-compose.yml; root-owned and world-readable (Ghidra keeps settings, caches and compiled scripts under the user's home and `/var/tmp`, projects in `/workspace`), except snes's `Ghidra/Scripts`, which is codeuser-owned so scripts can be added at runtime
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

## Harness layout

A harness is the agent CLI in the container. Image names derive from the directory name: `agent-env-common` (no harness) -> `agent-env-<variant>` (variant toolchain, no harness) -> `<name>-env-<variant>` (the harness as the top layers), plus the install image `<name>-env-install` the harness is copied from ([building.md](building.md)); the state folder is `.<name>project/`. Each `harness/<name>/` holds:

- `Dockerfile`: two stages. `install` (`FROM agent-env-common`) installs the CLI and is built as `<name>-env-install`; the final stage (`FROM ${VARIANT_IMAGE}`, an `agent-env-<variant>` image) copies the CLI from that image, creates the CLI link (claude, pi, codex; opencode is a single copied binary), stages `container.sh` as `/usr/local/share/claude-env/harness.sh`, sets `ENV HARNESS=<name> HARNESS_CMD=<binary>`, copies `providers/` into the image, sets `LABEL claude-env.provider-api=1` and, for a harness with a default provider, `ENV CLAUDE_ENV_DEFAULT_PROVIDER=<name>`, which must equal what that harness's `harness_host_default_provider` prints.
- Codex has `Dockerfile`, `container.sh`, `host.sh` and `providers/{gateway,openrouter}.sh`; it needs no wrapper.
- OpenCode has `Dockerfile`, `container.sh`, `host.sh` and `providers/{gateway,openrouter}.sh`; it owns no other file and stages `harness/pi/serena-context.yml` as its Serena context.
- `container.sh`: container hooks, sourced by `init-workspace.sh` and `mcp-reregister`. Functions only, nothing runs at source time.
  - `harness_provision`: config setup and tool-sheet delivery; runs in the main shell and may `exit 1`.
  - `harness_mcp_register <name> <direct|deferred> [K=V ...] -- <cmd...>`: registers one MCP server.
  - `harness_mcp_unregister <name>`: removes one MCP server's registration (the kicad or rea entry another variant left in the shared state folder).
  - `harness_install_skill <dir>`: copies a bundled skill into the harness's skills directory.
  - `harness_uninstall_skill <name>`: removes a bundled skill another variant left in the shared state folder.
  - `harness_serena_context`: prints the value for `serena start-mcp-server --context`.
  - `harness_start_hint`: prints the command that starts a session.
- `providers/<provider>.sh`: one file per provider, sourced by `launch.sh` on the host and by `init-workspace.sh` in the container (copied to `/usr/local/share/claude-env/providers/`). Functions only; the contract is in `harness/README.md`.
- `host.sh`: host hooks, sourced by `launch.sh`.
  - `harness_host_default_provider`: prints the provider used when `--provider` is absent. A harness without it requires `--provider`.
  - `harness_host_prepare`: pre-creates state-folder directories the mounts need.
  - `harness_host_args`: appends mounts and variables to `HARNESS_ARGS`.
- Harness-owned files: claude has `managed-settings.json`, `.bash_aliases` and `root-mode.env`; pi has `serena-context.yml`.

`resources/scripts/variant.sh` (sourced, never executed) holds the variant case table and the registration functions that call the harness hooks; `resources/scripts/mcp-reregister.sh` runs the same pass on demand. Details of the hook contracts are in `harness/README.md`.

### Adding a harness

1. `harness/<name>/Dockerfile`, two stages as in the existing harnesses:
   - Above the first `FROM`: `ARG BASE_TAG=latest`, `ARG VARIANT_IMAGE=agent-env-common` and `ARG INSTALL_IMAGE=<name>-env-install`; `build.sh` passes all three.
   - `FROM agent-env-common:${BASE_TAG} AS install`: install the CLI and give its tree the final owner here. The stage name is fixed: `build.sh` builds it with `--target install`.
   - `FROM ${INSTALL_IMAGE}:${BASE_TAG} AS installed` (default `<name>-env-install`), then `FROM ${VARIANT_IMAGE}:${BASE_TAG}`: `COPY --from=installed` the CLI tree; create every CLI link with `ln -s` (a copied link becomes a regular file); create and chown every directory the harness writes at runtime (a directory that arrives through the copy is root-owned); redeclare every `ARG` the stage uses; stage `container.sh` as `/usr/local/share/claude-env/harness.sh`; `ENV HARNESS=<name> HARNESS_CMD=<binary>`; run `$HARNESS_CMD --version` as codeuser (before removing any state it creates); keep the `trafilatura-ua.sh` lines last; no `HEALTHCHECK`, `ENTRYPOINT` or `CMD` (the variant's are inherited).
   - Add the harness's owner and link checks to `section_layout` in `tests/entrypoint-remap.sh`.
2. `harness/<name>/container.sh` with the seven hooks above.
3. `harness/<name>/host.sh` with the three hooks above; without `harness_host_default_provider` the harness requires `--provider`, and its Dockerfile sets no `CLAUDE_ENV_DEFAULT_PROVIDER`.
3a. `harness/<name>/providers/<provider>.sh` for each provider the harness supports, plus `COPY` and the label in the Dockerfile.
4. `.gitignore`: add `.<name>project/`.
5. Hand-kept docs: the `harness/CLAUDE.md` row, the root `CLAUDE.md` harness row and available-harnesses line, and the harness references in `README.md` and `docs/` (README intro and provider matrix, `docs/providers.md`, `docs/persistence.md`).

Variant Dockerfiles, tool sheets and notes need no change: they build FROM `agent-env-common` and carry no harness, and `build.sh`/`launch.sh` discover the harness from the `harness/<name>/` directory.

### Adding a provider

1. Create `harness/<harness>/providers/<provider>.sh`. The file name is the identity and must match `^[a-z0-9][a-z0-9-]*$`; no table maps names.
2. Define functions only, from `provider_host_source_names`, `provider_host_setup` and `provider_container_provision` (all optional). The rules for each are in `harness/README.md` (Providers).
3. Rebuild the harness image so the file reaches `/usr/local/share/claude-env/providers/`.
4. Raise `LABEL claude-env.provider-api` in every harness Dockerfile and `PROVIDER_API` in `launch.sh` together when the provider contract changes in a way old images cannot honour.
5. Add the provider to the hand-kept docs: the available-providers line in the root `CLAUDE.md`, the `harness/CLAUDE.md` row and the provider matrix here.

## Container Lifecycle

1. **Build time** (`Dockerfile.base`, `Dockerfile.<variant>`, `harness/<name>/Dockerfile`, in that order): `agent-env-common` installs shared infrastructure and no harness; the variant image (`agent-env-<variant>`) adds the domain toolchain, copies variant-specific Serena config and bakes the `VARIANT` env var. Its last `RUN` concatenates `resources/tools/base.md` with the variant's tool sheet into `/usr/local/share/claude-env/claude-env.md` and runs `check-tools.sh` against it, failing the build on a mismatch. The harness Dockerfile then adds the agent CLI, its hook file and `ENV HARNESS` / `HARNESS_CMD` as the top layers (`<name>-env-<variant>`).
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

Host reachability is asymmetric: Testcontainers/Dev Services talk to the daemon over `DOCKER_HOST` and reach inner container ports over the dev container's own loopback, so no port publishing is needed for them. `mvn quarkus:dev` and an attached debugger are the only consumers of the host-published `8080`/`5005` ports (on host loopback, host numbers in the launch summary; see [troubleshooting.md](troubleshooting.md)).

## Configuration

- **Serena config templates**: `resources/config/serena_config.java.yml` (java, java-docker, java-angular; upstream JDT-LS settings), `serena_config.cpp.yml` (c, c-pico, c-kmod, arduino, fnirsi1013d; clangd via `ls_path`), `serena_config.auto.yml` (every other variant). `init-workspace.sh` copies the variant's template to `~/.serena/serena_config.yml` on every launch, so template changes ship with the image
- **Claude config** (claude harness): Pulled from `github.com/largomodo/claude-config` (fork of `solatis/claude-config`)
- **REA MCP server and skill** (x86, 68k, android): `init-workspace.sh` registers `rea mcp` with the image ENV variables named by `REA_MCP_ENV_VARS` in the variant case table (`GHIDRA_INSTALL_DIR` for x86 and 68k; android adds the four `REA_*` provider paths) and `REA_MCP_INPUT_SCHEMA_PROFILE=compact` (remove-then-add on every launch, like Serena) and copies REA's bundled `reverse-engineer-anything` skill from `/opt/rea` into `~/.claude/skills`, next to the claude-config skills. The skill is not added to claude-config: that repository must stay mergeable with upstream and the copy must track the REA version baked into the image, so it is refreshed per launch and left untracked in the checkout (`git pull --rebase` never touches it; claude-config's allowlist `.gitignore` shows it under `git status` until that repository ignores `skills/reverse-engineer-anything/` itself). See [troubleshooting.md](troubleshooting.md), "x86 / 68k / android: REA tools don't appear"
- **Claude managed settings** (claude harness): `harness/claude/managed-settings.json` is copied to `/etc/claude-code/managed-settings.json` by the claude harness Dockerfile. Claude Code reads this path on every startup and it outranks user/project/local settings, so these defaults apply to every variant and every mounted project regardless of the persisted `~/.claude/settings.json`. Currently: Artifact tool disabled (`enableArtifact: false` plus a `permissions.deny` rule for `Artifact`), the built-in WebFetch tool denied (`permissions.deny` rule for `WebFetch`; page fetching goes through `trafilatura` from the cli-tools venv instead, so the session receives locally extracted page text rather than a summary produced by a second model), the claude.ai session link omitted from commits (`attribution.sessionUrl: false`), and the classic terminal renderer selected (`tui: default`; the fullscreen renderer captures the mouse, which breaks native text selection, and because managed settings win, `/tui fullscreen` inside a session does not stick). WebSearch is unaffected. Verify inside a session with `/status` (the `Setting sources` line names the managed file).
- **Tool sheets**: `resources/tools/base.md` + `resources/tools/<variant>.md` are concatenated at build time and checked by `check-tools.sh`; `harness_provision` copies the result to the harness's session-context location on every launch (claude: `~/.claude/claude-env.md`; pi: `~/.pi/agent/APPEND_SYSTEM.md`), capped at 400/400/800 tokens (base/variant/concatenated, measured with tiktoken cl100k_base). claude-config's root `CLAUDE.md` imports it with `@claude-env.md`, so claude-env owns the tool content and claude-config owns only the import hook.
  `check-tools.sh` enforces the 400/400/800 caps at build time with the tiktoken encoding baked by `Dockerfile.base`; a sheet that grows past its cap fails the build. The tiktoken command in resources/tools/README.md measures a sheet while editing.

## CLI Tool Tiers

Tools are split into three tiers based on image size constraints (target: <5GB) and usage frequency.

**Tier 1 — System utilities (baked in via apt in Dockerfile.base):**
poppler-utils (needed for programmatic text extraction via pdftotext/grep; Claude Code's native PDF reading is visual-only), pandoc, sqlite3, graphviz, tesseract-ocr, shellcheck, ripgrep, fd-find, tree, unzip/zip/xz-utils, file, less, man-db, postgresql-client, imagemagick, librsvg2-bin (rsvg-convert is the SVG delegate magick calls; `dot -Tsvg` output is unreadable without it), ffmpeg, net-tools, dnsutils, iputils-ping, traceroute, strace, htop, ncdu. Note: `build-essential` in the base apt layer already provides gcc, g++, make — do not add them here.

**Tier 2 — Python CLI tools (baked in via uv, `/opt/cli-tools/.venv`):**
httpie (`http`), yq, csvkit, litecli, pgcli, trafilatura (`trafilatura -u <url> --markdown`; replaces the denied WebFetch tool). Installed unpinned, so a build that does not come from the cache (`./build.sh --refresh`) takes the latest release. Its default user agent is rewritten to the current Chrome stable major by `resources/scripts/trafilatura-ua.sh`, because publishers such as spiegel.de answer 403 to trafilatura's own UA and to stale browser UAs. trafilatura only honours `USER_AGENTS` from a non-default config, so the script edits one line of the installed package (`DEFAULT_HEADERS["User-Agent"]`, stable since v1.12.0) and verifies the effective header by importing the module; if upstream moves that line the build fails with instructions, and `TRAFILATURA_UA_PATCH=skip ./build.sh` builds without the patch. The step is the last one of each harness Dockerfile; `build.sh` passes the year and month as a build arg, so the layer re-runs once a month and whenever a layer below it is rebuilt (`--refresh`, a variant rebuild, a changed harness file or install image). `resources/scripts/web-fetch.sh` (installed to `/usr/local/bin`) is the front end the web-fetch skill calls: one invocation tries the live fetch, then curl with the same Chrome UA, then the newest Internet Archive snapshot, and reports on stderr which stage produced the markdown and the snapshot date, because trafilatura's own `--archived` succeeds silently behind an ERROR line and never says which snapshot it used. Cloudflare JavaScript challenges are recognised by signature and go straight to the archive, since no user agent passes them.

These are installed in a dedicated venv separate from Serena's `~/serena/.venv` to prevent dependency conflicts. The venv bin directory is prepended to `PATH` so tools are available without activation.

> **Note:** For Java projects, the Gradle wrapper (`gradlew`) is the recommended build approach. A specific Gradle version is not baked into the image to avoid version mismatch with the wrapper's declared version.

## Tool sheets

Each image also ships a tool sheet (`resources/tools/`) delivered to every agent session inside the container by the harness (Claude Code imports it through `@claude-env.md`; Pi appends it to its system prompt; OpenCode reads it as `~/.config/opencode/AGENTS.md`).

## External references

*   **[largomodo/claude-config](https://github.com/largomodo/claude-config)** — Claude Code settings and prompts (forked from [solatis/claude-config](https://github.com/solatis/claude-config))
*   **[Pi coding agent](https://www.npmjs.com/package/@earendil-works/pi-coding-agent)** — the `pi` harness CLI, pinned by `PI_VERSION` in `harness/pi/Dockerfile`
*   **[oraios/serena](https://github.com/oraios/serena)** — Serena coding agent, pinned by the `SERENA_VERSION` build arg in `Dockerfile.base`; licensed GPL-3.0-or-later for the Serena application and MIT for SolidLSP; the image runs it unmodified
