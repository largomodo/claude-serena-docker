# harness/

## Overview

A harness is the agent CLI that runs inside the container (Claude Code, Pi). `agent-env-common` (built from `Dockerfile.base`) carries everything harness-independent; `harness/<name>/Dockerfile` adds one CLI on top, and the variant Dockerfiles build on that. The root `README.md` covers usage and the Adding a harness checklist; this file holds the contracts a harness author needs.

## Identity

A harness is identified by its directory name alone: image prefix `<name>-env` (`<name>-env-base`, `<name>-env-<variant>`), state folder `.<name>project/`, image `ENV HARNESS=<name>`. No table in code maps names to anything. `build.sh` accepts a name when `harness/<name>/Dockerfile` exists, `launch.sh` when `harness/<name>/host.sh` exists, and both generate the harness list in their usage text from the directories. The names must match `^[a-z0-9][a-z0-9-]*$`.

## Container hooks (`container.sh`)

Staged as `/usr/local/share/claude-env/harness.sh` and sourced by `init-workspace.sh` and `mcp-reregister`. The file defines functions only; nothing runs at source time. Hooks may read `WORKSPACE_DIR`, `PERSIST_DIR`, `TEMPLATE_DIR`, `HOME_DIR`, `VARIANT`, and call `warn()` (from `variant.sh`).

| Hook | Arguments | Contract |
| --- | --- | --- |
| `harness_provision` | none | Config setup and tool-sheet delivery. Called as a plain statement in the main shell: it may `exit 1` (a missing tool sheet is fatal) and may arm an EXIT trap |
| `harness_mcp_register` | `<name> <direct\|deferred> [K=V ...] -- <cmd...>` | Registers one MCP server so repeated calls converge on the new command. Exposure applies to harnesses that distinguish it |
| `harness_install_skill` | `<dir>` | Copies a bundled skill directory into the harness's skills directory on every launch |
| `harness_serena_context` | none | Prints the value for `serena start-mcp-server --context`: a Serena context name or an absolute file path |
| `harness_start_hint` | none | Prints the command that starts a session |

## Host hooks (`host.sh`)

Sourced by `launch.sh` before `.env` is read, so it defines functions only: `PERSIST_DIR` and the project path are unknown at source time.

| Hook | Contract |
| --- | --- |
| `harness_host_forward_names` | Prints variable names, one per line. `launch.sh` snapshots non-empty shell values, sources `.env`, restores the snapshots (shell wins over `.env`), then forwards each non-empty variable with `-e NAME` so values never appear on the command line |
| `harness_host_prepare` | Pre-creates the state-folder directories the mounts need, so Docker does not create them root-owned; may warn |
| `harness_host_args` | Appends mounts and `-e` pairs to `HARNESS_ARGS` |

## Rules

- Under `set -e` in the callers, a conditional is `if/then/fi`, never a trailing `[ ... ] && ...` (a false test would abort the shell).
- The `$HARNESS_CMD --version` build step runs before the cleanup of any state it creates, and the image ships none of that state: the launch mounts supply it.
- The `trafilatura-ua.sh` step is last in the Dockerfile. Its `TRAFILATURA_UA_REFRESH` cache-buster forces the layer to re-run on every build; anything after it would re-run too.
- `launch.sh` re-derives `HARNESS` from the command line after sourcing `.env`; a `HARNESS` line in `.env` cannot change the launch.
- Sheets, notes and variant Dockerfiles are harness-neutral; they use `$HARNESS_CMD`, `mcp-reregister` and `.${HARNESS}project`, so a new harness needs no change there.

## Adding a harness

The checklist lives in the root `README.md` (Architecture > Harness layout > Adding a harness). It names the three harness files, the `.gitignore` line and the hand-kept doc rows.
