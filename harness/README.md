# harness/

## Overview

A harness is the agent CLI that runs inside the container (Claude Code, Pi, Codex, OpenCode). `agent-env-common` (built from `Dockerfile.base`) carries everything harness-independent; the variant Dockerfiles build on it without a harness (`agent-env-<variant>`), and `harness/<name>/Dockerfile` adds one CLI as the top layers of a variant image. The root `README.md` covers usage; the Adding a harness checklist is in `docs/architecture.md`; this file holds the contracts a harness author needs.

## Identity

A harness is identified by its directory name alone: image prefix `<name>-env` (`<name>-env-<variant>`, and `<name>-env-install`, the image the CLI is copied from), state folder `.<name>project/`, image `ENV HARNESS=<name>`. No table in code maps names to anything. `build.sh` accepts a name when `harness/<name>/Dockerfile` exists, `launch.sh` when `harness/<name>/host.sh` exists, and both generate the harness list in their usage text from the directories. The names must match `^[a-z0-9][a-z0-9-]*$`.

## Container hooks (`container.sh`)

Staged as `/usr/local/share/claude-env/harness.sh` and sourced by `init-workspace.sh` and `mcp-reregister`. The file defines functions only; nothing runs at source time. Hooks may read `WORKSPACE_DIR`, `PERSIST_DIR`, `TEMPLATE_DIR`, `HOME_DIR`, `VARIANT`, and call `warn()` (from `variant.sh`).

| Hook | Arguments | Contract |
| --- | --- | --- |
| `harness_provision` | none | Config setup and tool-sheet delivery. Called as a plain statement in the main shell: it may `exit 1` (a missing tool sheet is fatal) and may arm an EXIT trap |
| `harness_mcp_register` | `<name> <direct\|deferred> [K=V ...] -- <cmd...>` | Registers one MCP server so repeated calls converge on the new command. Exposure applies to harnesses that distinguish it |
| `harness_mcp_unregister` | `<name>` | Removes one MCP server's registration; an absent registration is success. `variant.sh` calls it for `kicad` and `rea` on variants without them, because one state folder serves every variant |
| `harness_install_skill` | `<dir>` | Copies a bundled skill directory into the harness's skills directory on every launch |
| `harness_uninstall_skill` | `<name>` | Removes a bundled skill from the harness's skills directory; an absent skill is success. `variant.sh` calls it for the REA skill on variants without REA |
| `harness_serena_context` | none | Prints the value for `serena start-mcp-server --context`: a Serena context name or an absolute file path |
| `harness_start_hint` | none | Prints the command that starts a session |

## Host hooks (`host.sh`)

Sourced by `launch.sh` before `.env` is read, so it defines functions only: `PERSIST_DIR` and the project path are unknown at source time.

| Hook | Contract |
| --- | --- |
| `harness_host_default_provider` | Prints the provider used when `--provider` is absent. Optional: a harness without it requires `--provider` |
| `harness_host_prepare` | Pre-creates the state-folder directories the mounts need, so Docker does not create them root-owned; may warn |
| `harness_host_args` | Appends mounts and `-e` pairs to `HARNESS_ARGS` |

## Providers

`harness/<harness>/providers/<provider>.sh` holds one model provider for one harness; the name matches `^[a-z0-9][a-z0-9-]*$`. The file defines functions only. `launch.sh` sources it on the host and `init-workspace.sh` in the container (copied to `/usr/local/share/claude-env/providers/`). Both callers `unset -f` the three function names before sourcing and test `declare -F` before calling.

| Function | Where | Contract |
| --- | --- | --- |
| `provider_host_source_names` | host, before `.env` | Only echoes variable names, one per line; `launch.sh` snapshots their non-empty shell values, sources `.env` and restores the snapshots (shell wins over `.env`) |
| `provider_host_setup` | host, after `.env`, before anything is created | Read-only. Validates, assigns every forwarded variable, appends names to `FORWARD_NAMES` and non-secret `-e K=V` pairs to `PROVIDER_ARGS`; a non-zero return stops the launch |
| `provider_container_provision` | container | Drops other providers' image-owned state first (a helper in the harness's `container.sh`), then writes the provider's configuration. A plain statement under `set -e`, so a failure is fatal |

Helpers `launch.sh` provides to `provider_host_setup`: `provider_require_vars` (refuses naming each missing or empty variable, never a value) and `provider_check_root_url` (checks the root URL has no trailing slash or `/v1` without printing it).

A harness without `harness_host_default_provider` requires `--provider`, and its image sets no `CLAUDE_ENV_DEFAULT_PROVIDER`; a container started without `CLAUDE_ENV_PROVIDER` then exits 1 in `init-workspace.sh` instead of picking a provider.

Rules:

- A forwarded name is either a source name or a name `provider_host_setup` assigned itself. Derived names are assigned unconditionally (an unset role becomes the empty string, which the forward loop skips), so a host-exported derived name is never forwarded by accident.
- List variables are comma-separated and split with `IFS=, read -ra`, never by unquoted expansion: `.env` is sourced by bash and model IDs may contain glob characters such as `[1m]`.
- Host checks use plain `grep` and refuse before `docker run`; checks that need `jq` run in the container. Host warnings are `echo "Warning: ..." >&2`; container warnings use `warn()`.
- Conditionals are `if/then/fi` and helpers return non-zero explicitly on failure.
- `PROVIDER_ARGS` may deliberately pass an empty credential (`-e ANTHROPIC_API_KEY=`); this is the documented exception to the rule that the container never sees a set-but-empty credential.
- Every harness Dockerfile sets `LABEL claude-env.provider-api=1`; `launch.sh` holds the same number in `PROVIDER_API` and reads the label with `docker image inspect`. A different value is an error with the rebuild command; a missing label is an error unless the provider is the harness default. The image `ENV CLAUDE_ENV_DEFAULT_PROVIDER` equals what `harness_host_default_provider` prints, and a harness without a default sets neither. `codex_toml_string` (codex `container.sh`) refuses a double quote, a backslash or a newline in any value written into TOML.

## Image ownership and root mode

- `/usr/local/share/claude-env/root-mode.env` is optional: `NAME=VALUE` lines (blank and `#` lines ignored) that `claude-env-entrypoint` exports in root mode only, that is on a rootless daemon where the session runs as container root. claude ships `IS_SANDBOX=1` because Claude Code refuses `--dangerously-skip-permissions` as root without it. A rootless daemon implies root mode because host-owned bind mounts appear as 0:0 there and `codeuser` could not write them. The other harnesses ship none.
- Files a harness Dockerfile stages into `/usr/local/share/claude-env` are root-owned and world-readable (plain `COPY`, no `--chown`); the directory itself stays codeuser-owned because every variant's last RUN writes `claude-env.md` there.
- Trees written at runtime stay codeuser-owned (`/etc/codex`, `/etc/opencode`, home with `~/.cache`, `~/.local`, `~/.config`). A harness's large read-only install tree is root-owned in its own Dockerfile (claude: `~/.local/share/claude`) so the entrypoint's UID remap, which re-owns every file the old UID owns outside the mounts, stays cheap. The owner is set in the install stage, in the `RUN` that creates the tree: `COPY --from` keeps it, and a `chown` in a later layer or in the final stage would store the tree a second time.
- A harness whose binary stays read-only at runtime sets its updater off (claude: `DISABLE_AUTOUPDATER=1`), since root ownership would otherwise make an in-place update fail.

## Rules

- Under `set -e` in the callers, a conditional is `if/then/fi`, never a trailing `[ ... ] && ...` (a false test would abort the shell).
- The `$HARNESS_CMD --version` build step runs before the cleanup of any state it creates, and the image ships none of that state: the launch mounts supply it.
- The `trafilatura-ua.sh` step is last in the Dockerfile. Its `TRAFILATURA_UA_REFRESH` cache-buster (the year and month, from `build.sh`) makes the layer re-run once a month; anything after it would re-run too.
- The final stage copies from the install image (`COPY --from=installed`, a `FROM ${INSTALL_IMAGE}` stage), never from the `install` stage directly: with a stage reference a rebuilt install stage (`./build.sh --refresh-harness`) does not reach the final images, because their cached layers match on the unchanged build definition.
- `COPY --from` rules for the final stage: a link given as the source arrives as a regular file, so CLI links are created with `ln -s`; files keep their owner, but the destination directory and missing parents are created `root:root`, so directories the harness writes at runtime are created and chowned explicitly; an `ARG` does not cross a `FROM`, so an `ARG` the final stage uses is declared in that stage.
- The final stage runs on every variant: it must not assume which of `~/.local`, `~/.config` or `/opt/node` a variant created, and chowns shared parents non-recursively. Cleanup after the version check removes only what the harness's own run created (pi deletes only codeuser's entries in `/tmp/node-compile-cache`, which x86, 68k and android ship root-owned).
- `build.sh` builds the Dockerfile in two ways: once with `--target install` tagged `<name>-env-install:<tag>`, then once per variant with `BASE_TAG`, `VARIANT_IMAGE=agent-env-<variant>`, `INSTALL_IMAGE`, `TRAFILATURA_UA_REFRESH` and `TRAFILATURA_UA_PATCH`. The stage name `install` and these `ARG` names are fixed.
- `launch.sh` re-derives `HARNESS` and `PROVIDER` from the command line after sourcing `.env`; a `HARNESS` or `PROVIDER` line in `.env` cannot change the launch.
- Sheets, notes and variant Dockerfiles are harness-neutral; they use `$HARNESS_CMD`, `mcp-reregister` and `.${HARNESS}project`, so a new harness needs no change there.

## Adding a harness

The checklist lives in `docs/architecture.md` (Harness layout > Adding a harness). It names the three harness files, the `.gitignore` line and the hand-kept doc rows.
