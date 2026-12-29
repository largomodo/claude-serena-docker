# Persistence

What survives a container restart and where it lives. Back to the [README](../README.md).

All mutable state lives in one state folder per harness at the workspace root: `.claudeproject/` for claude, `.piproject/` for pi, `.codexproject/` for codex, `.opencodeproject/` for opencode (`.<harness>project/` in general; gitignored). Every cache below is per folder, so the same project launched under both harnesses keeps two independent sets. `.ghidra-projects/` is shared across harnesses on purpose: it holds Ghidra analysis work product (the project's own artifacts), not harness state, so it sits outside `.<name>project/`. Configs, credentials, and caches survive container restarts as long as the same host directory is mounted.

What is persisted:
- **Claude Code config** (`~/.claude/`, claude harness; `.claudeproject/.claude`) — settings, prompts, MCP registrations. Note: `settings.json` here is per-project and not part of the pulled config repo; container-wide defaults live in the image's managed settings file instead (see Configuration in [architecture.md](architecture.md)).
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

MCP registrations follow the variant: the `kicad` and `rea` entries are registered on every launch of a variant that ships the server and removed on every launch of one that does not, so a project launched under several variants never keeps an entry for a missing binary. Servers you add yourself are not touched. The REA skill follows the same rule: copied on every launch of x86, 68k and android, removed on every launch of another variant.

Not persisted on purpose: the REA skill under `~/.claude/skills/reverse-engineer-anything` (`~/.pi/agent/skills/` under pi) (x86, 68k, android) is re-copied from the image on every launch so it always matches the baked REA version, and REA's own cache/state under `~/.rea` is ephemeral (every analysis session is an ephemeral Ghidra project anyway).

## Implementation

`launch.sh` pre-creates `.<harness>project/.serena` and the harness's own directory (`harness_host_prepare`: `.claude` for claude, `.pi` for pi) on the host and bind-mounts them to their `~/` counterparts, so changes inside the container persist directly to the host. `.m2` is mounted for the java, java-docker and java-angular variants, and `.<harness>project/Arduino` bind-mounts to `~/Arduino` for the arduino variant. java-docker additionally bind-mounts `.<harness>project/docker` to the inner Docker daemon's data-root (`~/.local/share/docker`), so pulled images persist across relaunches instead of being discarded like image-dev's ephemeral inner storage. The kicad variant bind-mounts `.<harness>project/kicad-3dmodels` to `/usr/share/kicad/3dmodels` and `.<harness>project/kicad-mcp` to `~/.local/share/kicad-mcp`.

Under the claude harness `.claude.json` uses two-mode persistence (pi persists everything under the `.pi` mount):
- **Consecutive launch:** `launch.sh` detects `"hasCompletedOnboarding": true` in `.claudeproject/.claude.json` and bind-mounts it to `~/.claude.json`. `launch.sh` makes this first-vs-consecutive decision once and passes it to the container as `CLAUDE_JSON_MOUNTED`, which `init-workspace.sh` uses instead of inspecting the file itself.
- **First launch:** `CLAUDE_JSON_MOUNTED=false` (or unset). An EXIT trap armed by `init-workspace.sh` copies `~/.claude.json` to `.claudeproject/.claude.json` when the session ends.
