#!/bin/bash
set -e

# Failure policy, two tiers:
#   Fatal (exit 1): a missing harness definition (HARNESS or harness.sh), a
#   missing variant.sh, the files the image must deliver (serena_config.yml
#   template, and whatever harness_provision declares fatal: the tool sheet,
#   the first config clone), a failed placeholder substitution in the
#   Serena template, and the provider step (no resolvable provider, a missing
#   provider file, a failing provider_container_provision, a failed marker
#   write). A shell without them misrepresents the image; the provider decides
#   where the session's content goes, and a shell after a failed provider write
#   could reach a model through another persisted credential.
#   Warn (warn(), shell still starts): Serena project creation and indexing,
#   MCP registration and skill installation, the adb relay (start_adb_relay),
#   and the rmdir of the empty .serena directory.
# The expected-non-event `rmdir .serena` uses --ignore-fail-on-non-empty
# rather than a tolerance operator, so a real rmdir error still reaches
# warn(). The one `|| true` for "no registration yet" lives in the claude
# and codex harness hooks.

TEMPLATE_DIR="/usr/local/share/claude-env"

# variant.sh: warn(), require_harness (the HARNESS guard and path constants),
# the variant case table and the MCP registration functions; harness.sh: the
# harness hooks those functions call.
if [ ! -f "$TEMPLATE_DIR/variant.sh" ]; then
    echo "Error: $TEMPLATE_DIR/variant.sh not found -- image built without Dockerfile.base's COPY" >&2
    exit 1
fi
# shellcheck source=variant.sh
source "$TEMPLATE_DIR/variant.sh"
require_harness
# shellcheck source=../../harness/claude/container.sh
source "$TEMPLATE_DIR/harness.sh"

echo "=== Initializing Workspace (Runtime Provisioning) ==="

# launch.sh pre-creates the harness config directory, .serena, and the other
# caches on the host and bind-mounts them before container start, so home
# directory paths and persistence paths are the same filesystem location -- no
# symlink indirection is needed.

# 1. Setup Persistence Root
# launch.sh pre-creates $PERSIST_DIR, so the directory exists before this
# script runs; the gitignore is keyed on its own absence.
mkdir -p "$PERSIST_DIR"
if [ ! -f "$PERSIST_DIR/.gitignore" ]; then
    echo '*' > "$PERSIST_DIR/.gitignore"
fi

# 2. Provisioning

# 2a. Harness config and tool sheet. A plain call, not a subshell or pipe: the
# hook may exit 1 on a fatal provisioning failure and may arm an EXIT trap.
harness_provision

# 2a'. Model provider. CLAUDE_ENV_PROVIDER comes from launch.sh; the image's
# CLAUDE_ENV_DEFAULT_PROVIDER serves a container started without it (claude,
# pi and opencode images; codex sets none), so a codex container never starts
# unrouted. A
# plain call to provider_container_provision, like harness_provision, so a
# failing command ends the launch.
provider="${CLAUDE_ENV_PROVIDER:-${CLAUDE_ENV_DEFAULT_PROVIDER:-}}"
if [ -z "$provider" ]; then
    echo "  Error: no model provider selected; start this image with ./launch.sh --harness $HARNESS --provider <name> <variant> <dir>"
    exit 1
fi
if ! [[ "$provider" =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
    echo "  Error: invalid model provider name in CLAUDE_ENV_PROVIDER"
    exit 1
fi
if [ ! -f "$TEMPLATE_DIR/providers/$provider.sh" ]; then
    echo "  Error: provider '$provider' is not in this image; rebuild with ./build.sh --harness $HARNESS <tag> $VARIANT"
    exit 1
fi
unset -f provider_host_source_names provider_host_setup provider_container_provision
# shellcheck source=/dev/null
source "$TEMPLATE_DIR/providers/$provider.sh"
if declare -F provider_container_provision >/dev/null; then
    provider_container_provision
fi
printf '%s\n' "$provider" > "$PERSIST_DIR/.claude-env-provider"
export CLAUDE_ENV_PROVIDER="$provider"
echo "Model provider: $provider"

# 2b. Serena Config (Template-based)
# ~/.serena persists across image rebuilds, so the template is copied on
# every launch. Serena re-adds the /workspace project entry from --project on
# every start and regenerates auth_secret, so nothing runtime-written is lost;
# dashboard edits do not persist. @HARNESS_STATE_DIR@ becomes the harness's
# state folder here because one template serves every harness.
echo "Provisioning Serena configuration from image..."
if [ -f "$TEMPLATE_DIR/serena_config.yml" ]; then
    sed "s|@HARNESS_STATE_DIR@|.${HARNESS}project|g" "$TEMPLATE_DIR/serena_config.yml" \
        > "$HOME_DIR/.serena/serena_config.yml"
    if grep -q '@HARNESS_STATE_DIR@' "$HOME_DIR/.serena/serena_config.yml"; then
        echo "  Error: placeholder substitution failed in serena_config.yml"
        exit 1
    fi
    echo "  Installed Serena configuration from image."
else
    echo "  Error: Master serena_config.yml not found in $TEMPLATE_DIR"
    exit 1
fi

# -------------------------------------------------------
# 3. Project Initialization Logic
#    LSP cold-start: Serena's 10s request timeout can be exceeded on first launch.
#    SERENA_MAX_ATTEMPTS comes from the variant.sh case table to match the expected warm-up time.
# -------------------------------------------------------
# Serena's `project index` hard-codes <root>/.serena/logs/indexing.txt for
# failed files, ignoring the configured project folder location (serena
# cli.py `project index` log_file, v2.1.0). Move those logs under
# $PERSIST_DIR/serena so no stray .serena is left in the repo. Becomes
# redundant once upstream derives log_file from the project folder location.
# Re-check the log_file hard-coding when SERENA_VERSION changes.
relocate_serena_index_logs() {
    if [ ! -f .serena/project.yml ] && [ -d .serena/logs ]; then
        mkdir -p "$PERSIST_DIR/serena"
        mv .serena/logs "$PERSIST_DIR/serena/" || warn "could not move .serena/logs under $PERSIST_DIR/serena"
        # A .serena that still holds other content is the designed outcome
        # (exit 0 via the flag), so only a real rmdir failure warns.
        rmdir --ignore-fail-on-non-empty .serena || warn "could not remove .serena"
    fi
}

# adb relay: the host adb server owns the attached devices, and the container
# has no devices or privileges. adb honours ADB_SERVER_SOCKET, but Frida's adb
# client ignores it and dials 127.0.0.1:5037, so a loopback relay to
# ADB_HOST_SERVER (default set in the image ENV) serves adb, REA's adb provider
# and Frida alike. The relay binds 127.0.0.1 only and accepts locally even when
# the host server is down; adb then reports a connection error and the cause is
# in adb-relay.log. A missing host server is normal for static work, so it is
# not probed. Started on every launch: the container is --rm, so the socat
# process never outlives a session. Skipped when 127.0.0.1:5037 is already
# listening. Never returns non-zero.
start_adb_relay() {
    local pid

    echo "Starting adb relay..."
    if ! command -v socat >/dev/null 2>&1; then
        warn "socat not found -- adb relay not started"
        return 0
    fi
    if [ -z "${ADB_HOST_SERVER:-}" ]; then
        warn "ADB_HOST_SERVER is empty -- adb relay not started"
        return 0
    fi
    if (exec 3<>/dev/tcp/127.0.0.1/5037) 2>/dev/null; then
        echo "  127.0.0.1:5037 already listening -- relay not started"
        return 0
    fi

    # Frida's adb client ignores ADB_SERVER_SOCKET and dials 127.0.0.1:5037, so a
    # loopback relay (not the variable alone) serves adb, REA and Frida alike.
    # fork serves each connection in its own child; reuseaddr lets a restarted
    # relay in the same container rebind the port despite lingering TIME_WAIT.
    # Failure policy: every relay problem is a warn() and returns 0, because
    # static analysis needs no device. The /dev/tcp probe above needs no extra
    # package and keeps a second socat from failing on EADDRINUSE when the port
    # is already served (earlier start in this container, or a host-network
    # setup); an occupied port is a note, not a warning. Running before
    # register_variant_mcps means REA's first adb call finds the port. If the
    # relay dies within 0.3 s the warning points at adb-relay.log.
    socat TCP-LISTEN:5037,bind=127.0.0.1,fork,reuseaddr "TCP:${ADB_HOST_SERVER}" \
        >>"$PERSIST_DIR/adb-relay.log" 2>&1 &
    pid=$!
    sleep 0.3
    if kill -0 "$pid" 2>/dev/null; then
        echo "  adb relay 127.0.0.1:5037 -> ${ADB_HOST_SERVER} (pid $pid)"
    else
        warn "adb relay exited -- see $PERSIST_DIR/adb-relay.log"
    fi
    return 0
}

# Fills DETECTED_LANGS from LANG_GLOBS (entries "<lang>:<glob>"). Stops at the
# first match unless MULTI_LANG=true (java-angular), which collects every
# language so one polyglot project is created.
# One loop serves both modes: collect-all and first-match differ only in the
# break, so the single-language case is the one-element case of the polyglot
# one. The caller keeps separate log wording per mode.
detect_languages() {
    local entry lang glob
    DETECTED_LANGS=()
    # Result goes to a global array: bash functions cannot return arrays.
    for entry in "${LANG_GLOBS[@]}"; do
        lang="${entry%%:*}"
        glob="${entry#*:}"
        if find . -maxdepth 12 -name "$glob" -type f | head -n 1 | grep -q .; then
            DETECTED_LANGS+=("$lang")
            [ "$MULTI_LANG" = true ] || break
        fi
    done
}

serena_index_with_retry() {
    local max_attempts=$SERENA_MAX_ATTEMPTS
    local attempt=1
    local delay=5

    while [ "$attempt" -le "$max_attempts" ]; do
        echo "  Indexing attempt $attempt of $max_attempts..."
        if serena project index 2>&1; then
            relocate_serena_index_logs
            echo "  Indexing succeeded on attempt $attempt."
            return 0
        fi

        if [ "$attempt" -lt "$max_attempts" ]; then
            echo "  Indexing failed (LSP cold-start timeout). Retrying in ${delay}s..."
            sleep "$delay"
        fi
        attempt=$((attempt + 1))
    done

    relocate_serena_index_logs
    warn "Indexing failed after $max_attempts attempts."
    return 1
}

cd "$WORKSPACE_DIR"

# Binary-analysis variants (x86, snes, android) work on ROM/binary files; no Serena source project.
if [ ${#BINARY_EXTENSIONS[@]} -gt 0 ]; then
    echo "Binary analysis variant detected (VARIANT=${VARIANT:-unset})."

    # Flag comes from the variant case table, which keeps variant names out of
    # the shared flow.
    if [ "$CREATE_GHIDRA_PROJECTS_DIR" = true ]; then
        mkdir -p "${GHIDRA_PROJECTS_DIR:-/workspace/.ghidra-projects}"
        echo "  Ghidra projects directory: ${GHIDRA_PROJECTS_DIR:-/workspace/.ghidra-projects}"
    fi

    echo "  Detected binary extensions: ${BINARY_EXTENSIONS[*]}"
    echo "  Use ${BINARY_ANALYSIS_HINT} for analysis. No Serena project will be created."

    # MCP registration still applies for binary variants (Serena provides file tools).
    # The relay starts before MCP registration so REA's first adb call
    # already finds 127.0.0.1:5037.
    if [ "$START_ADB_RELAY" = true ]; then
        start_adb_relay
    fi
    register_variant_mcps
    install_variant_skills

    echo "=== Workspace Ready ==="
    echo "Provider: $CLAUDE_ENV_PROVIDER"
    echo ""
    echo "Start an interactive session with:"
    echo "  $(harness_start_hint)"
    echo ""

    if [ "$#" -gt 0 ]; then
        "$@"
    else
        bash
    fi
    exit 0
fi

# Project-creation gate. The configured Serena folder is
# $PERSIST_DIR/serena; a project that has a .serena folder uses that one,
# and re-running `serena project create` on either would fail with
# FileExistsError.
if [ ! -f "$PERSIST_DIR/serena/project.yml" ] && [ ! -f ".serena/project.yml" ]; then
    echo "Checking for project initialization..."

    detect_languages

    # `angular` subsumes typescript/html; Serena docs forbid listing them together.
    if printf '%s\n' "${DETECTED_LANGS[@]}" | grep -qx "angular"; then
        filtered_langs=()
        for lang in "${DETECTED_LANGS[@]}"; do
            [ "$lang" = "typescript" ] && continue
            filtered_langs+=("$lang")
        done
        DETECTED_LANGS=("${filtered_langs[@]}")
    fi

    if [ ${#DETECTED_LANGS[@]} -gt 0 ]; then
        if [ "$MULTI_LANG" = true ]; then
            echo "Detected languages: ${DETECTED_LANGS[*]}, creating polyglot project..."
        else
            echo "${DETECTED_LANGS[0]} source files detected, creating ${DETECTED_LANGS[0]} project..."
        fi
        lang_args=()
        for lang in "${DETECTED_LANGS[@]}"; do
            lang_args+=(--language "$lang")
        done
        serena project create "${lang_args[@]}" || warn "Failed to create project"
        echo "Indexing project (with retry for LSP cold-start)..."
        serena_index_with_retry || warn "Failed to create project index"

        # Angular LS silently degrades (template-aware features return empty
        # results, no error) until npm install has run in the project root.
        # This script never runs npm ci on the user's project -- surface the
        # cause instead so degraded Serena tools aren't misread as breakage.
        if printf '%s\n' "${DETECTED_LANGS[@]}" | grep -qx "angular"; then
            angular_json=$(find . -maxdepth 12 -name "angular.json" -type f | head -n 1)
            if [ -n "$angular_json" ]; then
                angular_dir=$(dirname "$angular_json")
                if [ ! -d "$angular_dir/node_modules" ]; then
                    warn "Angular project detected at $angular_json but no node_modules found."
                    echo "  Angular LS template-aware features will stay degraded until 'npm ci' is run in $angular_dir."
                    echo "  This script does not run it for you."
                fi
            fi
        fi
    else
        echo "No source files detected. You can manually create the project with:"
        supported=""; for e in "${LANG_GLOBS[@]}"; do supported="$supported ${e%%:*}"; done
        echo "  serena project create --language <lang> --index"
        echo "  Supported languages:$supported"
    fi
else
    echo "Project index found, updating (with retry for LSP cold-start)..."
    serena_index_with_retry || warn "Failed to update index"
fi

echo "=== Workspace Ready ==="
echo "Provider: $CLAUDE_ENV_PROVIDER"
echo ""
echo "Serena is registered automatically. To re-register manually, run:"
echo "  mcp-reregister"
echo ""
echo "Start an interactive session with:"
echo "  $(harness_start_hint)"
echo ""

# serena, kicad and rea in that order (68k reaches this flow; x86, snes and
# android register in the binary-variant branch above).
register_variant_mcps
install_variant_skills

if [ "$#" -gt 0 ]; then
    "$@"
else
    bash
fi
