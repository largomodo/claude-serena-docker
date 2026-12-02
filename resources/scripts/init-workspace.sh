#!/bin/bash
set -e

# Failure policy, two tiers:
#   Fatal (exit 1): files the image must deliver (claude-env.md tool sheet,
#   serena_config.yml template) and the first claude-config clone. A shell
#   without them misrepresents the image.
#   Warn (warn(), shell still starts): Serena project creation and indexing,
#   MCP registration, the adb relay (start_adb_relay), config refresh (git
#   pull), the mv of cloned config contents into place after the fatal clone,
#   and the rmdir of the empty .serena directory.
# `|| true` appears only on `claude mcp remove serena`: no registration yet is
# the normal first-run case. The expected-non-event `rmdir .serena` uses
# --ignore-fail-on-non-empty rather than a tolerance operator, so a real rmdir
# error still reaches warn().

# Configuration Constants
WORKSPACE_DIR="/workspace"
PERSIST_DIR="/workspace/.claudeproject"
TEMPLATE_DIR="/usr/local/share/claude-env"
HOME_DIR="/home/codeuser"
CLAUDE_CONFIG_REPO="https://github.com/largomodo/claude-config.git"

# Non-fatal diagnostics share one stderr prefix so a degraded step stands out
# from normal progress output. Returns 0 so a degraded step never aborts the
# shell under set -e.
warn() { echo "  Warning: $*" >&2; }

# VARIANT env var is set by the variant Dockerfile (e.g., ENV VARIANT=java).
# Defaults and arrays are set in the case block below; shared logic uses them after.
# LANG_GLOBS: ordered "language:glob" pairs; order is detection priority, so
# an earlier language wins when several are present.
LANG_GLOBS=()
BINARY_EXTENSIONS=()
SERENA_MAX_ATTEMPTS=3
# MULTI_LANG: true collects every matching language into one polyglot Serena
# project; false stops at the first match (single-language projects index faster).
MULTI_LANG=false
# CREATE_GHIDRA_PROJECTS_DIR: Ghidra variants need a persisted project dir on
# the bind mount; other variants must not leave an unused directory behind.
CREATE_GHIDRA_PROJECTS_DIR=false
# REGISTER_KICAD_MCP: the KiCad MCP server exists only in the kicad image, so
# registration is gated rather than attempted (and failing) elsewhere.
REGISTER_KICAD_MCP=false
# REGISTER_REA_MCP: REA (rea-agents) and its Ghidra are baked only into the
# x86, 68k and android images; same gating rule as the KiCad server.
REGISTER_REA_MCP=false
# REA_MCP_ENV_VARS: names of image ENV variables register_rea_mcp passes to
# the rea MCP entry as -e name=value. Names only: register_rea_mcp resolves
# each value by ${!name} indirection from the image ENV. x86 and 68k set only
# GHIDRA_INSTALL_DIR; android appends its REA_* provider paths.
REA_MCP_ENV_VARS=()
# START_ADB_RELAY: start the loopback relay to the host adb server. Honoured
# only in the binary-variant branch below; a non-binary variant that sets it
# must also call start_adb_relay from its own branch.
START_ADB_RELAY=false
# BINARY_ANALYSIS_HINT: tool list printed by the binary-variant branch.
BINARY_ANALYSIS_HINT='Ghidra/radare2/ndisasm'

# Single variant dispatch point: every per-variant behavior is set here; the
# shared logic below branches on these variables, never on VARIANT itself.
case "${VARIANT:-}" in
    # java-docker shares java's language detection; the rootless dockerd it
    # additionally needs is already started by the ENTRYPOINT wrapper
    # (start-dockerd.sh) before this script runs.
    java|java-docker)
        LANG_GLOBS=(
            "java:*.java"
            "python:*.py"
            "go:*.go"
            "rust:*.rs"
            "typescript:*.ts"
        )
        SERENA_MAX_ATTEMPTS=3
        ;;
    # Fullstack variant: detects ALL languages present and creates one polyglot
    # Serena project (project.yml `languages` list, LSPs run in parallel), rather
    # than the first-match single-language detection used by other variants.
    # `angular` (detected via angular.json) subsumes typescript/html and Serena
    # docs forbid listing them together, so `angular` is listed before
    # `typescript` here so the subsumption rule (implemented below) can drop
    # typescript when both match. `python:*.py` is included because
    # Dockerfile.base ships Python system-wide and every other LSP-capable
    # variant arm already lists it for helper/automation scripts -- under
    # MULTI_LANG collect-all it only enters project.yml when .py files actually
    # exist, so it's free for pure Java+Angular projects. (ref: DL-011)
    java-angular)
        LANG_GLOBS=(
            "java:*.java"
            "angular:angular.json"
            "typescript:*.ts"
            "python:*.py"
        )
        MULTI_LANG=true  # (ref: DL-007)
        # SERENA_MAX_ATTEMPTS=3 matches the java variant -- JDT-LS's 2G heap is
        # the binding cold-start constraint; the Angular LS first-use download
        # fits inside a smaller budget, comparable to clangd's, so 3 covers the
        # combined cold start. (ref: DL-012)
        SERENA_MAX_ATTEMPTS=3
        ;;
    # arduino shares clangd detection; `.ino` is not a clangd extension, so an
    # .ino-only sketch reports no source files and the compile-database
    # recipe in arduino-notes.md is the manual step. (ref: DL-009 in
    # plan-arduino-nano.md)
    # c-kmod indexes a kernel module's sources; clangd needs the compile
    # database kmod-compdb writes after the first `make` (c-kmod-notes.md).
    c|c-pico|arduino|c-kmod)
        # clangd is baked (apt) and referenced by ls_path, so 2 attempts cover indexing alone.
        LANG_GLOBS=(
            "cpp:*.c"
            "cpp:*.h"
            "cpp:*.cpp"
            "python:*.py"
            "go:*.go"
            "rust:*.rs"
            "typescript:*.ts"
        )
        SERENA_MAX_ATTEMPTS=2
        ;;
    x86)
        BINARY_EXTENSIONS=("com" "exe" "asm")
        REGISTER_REA_MCP=true
        REA_MCP_ENV_VARS=(GHIDRA_INSTALL_DIR)
        ;;
    # APK/AAB/DEX/native-library targets: REA drives Ghidra and JADX, so no
    # Serena project is created. REA projects are ephemeral, hence no
    # CREATE_GHIDRA_PROJECTS_DIR.
    android)
        # BINARY_EXTENSIONS names the container formats an Android target
        # arrives in: installable apps (apk), Play bundles (aab), split-APK
        # archives (apks, xapk), bare bytecode (dex) and native libraries
        # (so, including Flutter libapp.so and Unity libil2cpp.so). jar and
        # smali overlap the java variant or are apktool output; Hermes and
        # Dart blobs live inside the APK. Only non-emptiness selects the
        # binary-variant branch; the list is printed, never used as a filter.
        BINARY_EXTENSIONS=("apk" "aab" "apks" "xapk" "dex" "so")
        # BINARY_ANALYSIS_HINT is a case-table string because the shared
        # binary branch cannot name a variant, and the default hint
        # (Ghidra/radare2/ndisasm) is wrong here: the image has no ndisasm and
        # analysis runs through REA, jadx and apktool. START_ADB_RELAY is set
        # here for the same reason: the shared branch tests the flag, never
        # the variant name.
        BINARY_ANALYSIS_HINT='REA (Ghidra, JADX), jadx, apktool'
        START_ADB_RELAY=true
        REGISTER_REA_MCP=true
        REA_MCP_ENV_VARS=(GHIDRA_INSTALL_DIR REA_JADX_MCP_JAR REA_APKTOOL_COMMAND REA_ADB_PATH REA_MITMDUMP_COMMAND)
        ;;
    snes)
        BINARY_EXTENSIONS=("com" "exe" "asm" "sfc" "smc")
        # Ghidra projects persist under /workspace/.ghidra-projects
        # (GHIDRA_PROJECTS_DIR overrides the location).
        CREATE_GHIDRA_PROJECTS_DIR=true
        ;;
    68k)
        # Serena has no assembler language id, so .asm sources are not indexed;
        # the array covers the helper and build scripts in the project.
        LANG_GLOBS=(
            "python:*.py"
            "go:*.go"
            "rust:*.rs"
            "typescript:*.ts"
        )
        SERENA_MAX_ATTEMPTS=2
        # REA's raw-binary m68k mode analyzes built ROMs/P-ROMs next to the
        # source project, so the Serena project and REA coexist here.
        REGISTER_REA_MCP=true
        REA_MCP_ENV_VARS=(GHIDRA_INSTALL_DIR)
        ;;
    # No Serena-supported Verilog LSP; Python covers helper/testbench scripts. (ref: DL-005)
    # SERENA_MAX_ATTEMPTS=2 matches other variants without cold-start-heavy LSPs.
    gowin)
        LANG_GLOBS=("python:*.py")
        SERENA_MAX_ATTEMPTS=2
        ;;
    # KiCad files (.kicad_pcb/.kicad_sch) are s-expressions with no Serena LSP;
    # Python covers automation/helper scripts. KiCad MCP registered via REGISTER_KICAD_MCP below. (ref: KI-001)
    kicad)
        LANG_GLOBS=("python:*.py")
        SERENA_MAX_ATTEMPTS=2
        REGISTER_KICAD_MCP=true
        ;;
    image-dev)
        LANG_GLOBS=(
            "python:*.py"
            "go:*.go"
            "rust:*.rs"
            "typescript:*.ts"
        )
        SERENA_MAX_ATTEMPTS=2
        ;;
    *)
        # Fallback for unknown or unset VARIANT: java first, then python, go, rust, typescript.
        LANG_GLOBS=(
            "java:*.java"
            "python:*.py"
            "go:*.go"
            "rust:*.rs"
            "typescript:*.ts"
        )
        SERENA_MAX_ATTEMPTS=3
        ;;
esac

echo "=== Initializing Workspace (Runtime Provisioning) ==="

# launch.sh pre-creates .claude, .serena, and .m2 on the host and bind-mounts
# them before container start, so home directory paths and persistence paths are
# the same filesystem location -- no symlink indirection is needed.

# 1. Setup Persistence Root
# launch.sh pre-creates $PERSIST_DIR, so the directory exists before this
# script runs; the gitignore is keyed on its own absence.
mkdir -p "$PERSIST_DIR"
if [ ! -f "$PERSIST_DIR/.gitignore" ]; then
    echo '*' > "$PERSIST_DIR/.gitignore"
fi

# 2. Provisioning

# 2a. Claude Config (Git-based)
if [ ! -d "$HOME_DIR/.claude/.git" ]; then
    echo "Provisioning .claude config from remote..."
    TMPCLONE=$(mktemp -d)
    if git clone --depth 1 "$CLAUDE_CONFIG_REPO" "$TMPCLONE"; then
        shopt -s dotglob
        if mv "$TMPCLONE"/* "$HOME_DIR/.claude/"; then
            echo "  Successfully cloned claude-config."
        else
            warn "claude-config cloned but some files could not be moved into ~/.claude (pre-populated directory?) -- see errors above"
        fi
        shopt -u dotglob
        rm -rf "$TMPCLONE"
    else
        rm -rf "$TMPCLONE"
        echo "  Error: Failed to clone claude-config."
        exit 1
    fi
else
    echo "Refreshing .claude config..."
    if (cd "$HOME_DIR/.claude" && git pull --rebase); then
        echo "  Config updated."
    else
        warn "Failed to update .claude config (network issue or conflict)."
    fi
fi

# 2a'. Container tool sheet
# Runs on every launch, before the binary-variant early exit below, so x86
# and snes receive it too. Unconditional cp because .claudeproject/.claude
# persists across image rebuilds -- a first-launch-only copy would go stale
# once the image ships an updated sheet. Missing sheet is fatal: it is a
# baked artifact every variant Dockerfile must produce via its concat+check
# RUN, and a silent start without it would defeat deterministic delivery.
# The file stays untracked in the claude-config checkout, so the
# `git pull --rebase` in section 2a never conflicts with it.
if [ -f "$TEMPLATE_DIR/claude-env.md" ]; then
    cp "$TEMPLATE_DIR/claude-env.md" "$HOME_DIR/.claude/claude-env.md"
    echo "  Installed container tool sheet."
else
    echo "  Error: container tool sheet not found in $TEMPLATE_DIR -- image was built without the concat+check step; rebuild with ./build.sh <tag> $VARIANT"
    exit 1
fi

# 2b. Serena Config (Template-based)
# ~/.serena persists across image rebuilds, so the template is copied on
# every launch (same pattern as the claude-env.md copy in 2a). Serena re-adds
# the /workspace project entry from --project on every start and regenerates
# auth_secret, so nothing runtime-written is lost; dashboard edits do not
# persist.
echo "Provisioning Serena configuration from image..."
if [ -f "$TEMPLATE_DIR/serena_config.yml" ]; then
    cp "$TEMPLATE_DIR/serena_config.yml" "$HOME_DIR/.serena/serena_config.yml"
    echo "  Installed Serena configuration from image."
else
    echo "  Error: Master serena_config.yml not found in $TEMPLATE_DIR"
    exit 1
fi

# 3. Handle .claude.json
# launch.sh decides first vs consecutive launch (.claude.json present with
# hasCompletedOnboarding true) and passes the verdict as CLAUDE_JSON_MOUNTED.
# This script never inspects ~/.claude.json itself. launch.sh decides because
# the onboarding marker guards against a half-written .claude.json: a file
# present but without hasCompletedOnboarding must not be treated as mounted.
# An absent variable (bare docker run) means first launch, so the file is still
# persisted on exit. The rejected alternative is failing fast on an unset
# variable; persisting is harmless on a consecutive launch and never loses auth.
# (ref: DL-012 in plan-refactor-improvement-work-items.md)
if [ "${CLAUDE_JSON_MOUNTED:-false}" = true ]; then
    echo ".claude.json is bind-mounted -- consecutive launch."
else
    echo ".claude.json not mounted -- first launch. Will persist after session."
    persist_on_exit() {
        if [ -f "$HOME_DIR/.claude.json" ]; then
            cp "$HOME_DIR/.claude.json" "$PERSIST_DIR/.claude.json"
            echo "Persisted .claude.json for next launch."
        fi
    }
    # Armed on first launch only: on later launches the file is bind-mounted,
    # so the host copy is already live. An unset CLAUDE_JSON_MOUNTED lands here
    # too: a container started without launch.sh has no mount, so the trap is
    # what keeps the file from being lost on exit.
    trap persist_on_exit EXIT
fi

# -------------------------------------------------------
# 5. Project Initialization Logic
#    LSP cold-start: Serena's 10s request timeout can be exceeded on first launch.
#    max_attempts is set per-variant above to match the expected warm-up time.
# -------------------------------------------------------
# Serena's `project index` hard-codes <root>/.serena/logs/indexing.txt for
# failed files, ignoring the configured project folder location (serena
# cli.py `project index` log_file, v2.1.0). Move those logs under
# .claudeproject/serena so no stray .serena is left in the repo. Becomes
# redundant once upstream derives log_file from the project folder location.
# Re-check the log_file hard-coding when SERENA_VERSION changes.
relocate_serena_index_logs() {
    if [ ! -f .serena/project.yml ] && [ -d .serena/logs ]; then
        mkdir -p .claudeproject/serena
        mv .serena/logs .claudeproject/serena/ || warn "could not move .serena/logs under .claudeproject/serena"
        # A .serena that still holds other content is the designed outcome
        # (exit 0 via the flag), so only a real rmdir failure warns.
        rmdir --ignore-fail-on-non-empty .serena || warn "could not remove .serena"
    fi
}

# `claude mcp add` refuses with already-exists and keeps the registered
# command, and the registration lives in the persisted .claude.json.
# Remove-then-add converges the command on every launch; the remove fails
# harmlessly when no registration exists.
register_serena_mcp() {
    claude mcp remove serena >/dev/null 2>&1 || true
    claude mcp add serena -- serena start-mcp-server --context claude-code --project /workspace >/dev/null 2>&1 \
        || warn "Serena MCP registration failed -- re-register with the commands printed at Workspace Ready"
}

# REA MCP server (x86, 68k, android): `rea mcp` is the stdio server baked at
# /opt/rea.
# Remove-then-add converges the env on every launch, as for Serena, so an
# image that changes the env block below wins over the persisted
# .claude.json entry. REA_MCP_ENV_VARS holds variable names, not values: each
# value is read from the image ENV so the paths are single-sourced in the
# Dockerfile. The variables are passed explicitly because the MCP entry must
# not depend on the shell that spawns it. The compact input-schema profile
# shrinks REA's ~270-tool catalog
# advertisement (REA's own guidance for Claude Code).
#
# The bundled skill: REA expects it under ~/.claude/skills, which here is
# the claude-config checkout. claude-config's .gitignore allowlists
# skills/**, so the copy shows as untracked in that checkout; that is never
# a conflict for the `git pull --rebase` in 2a, which touches only tracked
# paths. A .git/info/exclude entry cannot hide it (a .gitignore negation
# outranks info/exclude), so a clean `git status` needs a
# `skills/reverse-engineer-anything/` line in claude-config's own
# .gitignore. Copied on every launch, like claude-env.md, so a REA bump in
# the image replaces the persisted copy instead of leaving a skill that
# describes an older tool catalog.
register_rea_mcp() {
    local skill_src=/opt/rea/lib/node_modules/rea-agents/skills/reverse-engineer-anything
    local skill_dst="$HOME_DIR/.claude/skills/reverse-engineer-anything"
    local env_args=() name

    # A name unset in the image is left out with a warning instead of being
    # registered with an empty value; registration itself still proceeds.
    for name in "${REA_MCP_ENV_VARS[@]}"; do
        if [ -n "${!name:-}" ]; then
            env_args+=(-e "$name=${!name}")
        else
            warn "REA MCP: $name unset in this image -- omitted from the registration"
        fi
    done
    env_args+=(-e REA_MCP_INPUT_SCHEMA_PROFILE=compact)

    echo "Registering REA MCP server..."
    claude mcp remove rea >/dev/null 2>&1 || true
    claude mcp add rea "${env_args[@]}" -- rea mcp >/dev/null 2>&1 \
        || warn "REA MCP registration failed -- re-register with: claude mcp add rea ${env_args[*]} -- rea mcp"

    if [ -d "$skill_src" ]; then
        mkdir -p "$(dirname "$skill_dst")"
        rm -rf "$skill_dst"
        if cp -r "$skill_src" "$skill_dst"; then
            echo "  Installed REA skill into ~/.claude/skills."
        else
            warn "REA skill copy failed -- copy $skill_src to $skill_dst manually"
        fi
    else
        warn "REA skill not found at $skill_src -- image built without install-rea.sh?"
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
    # register_rea_mcp means REA's first adb call finds the port. If the
    # relay dies within 0.3 s the warning points at adb-relay.log.
    socat TCP-LISTEN:5037,bind=127.0.0.1,fork,reuseaddr "TCP:${ADB_HOST_SERVER}" \
        >>"$PERSIST_DIR/adb-relay.log" 2>&1 &
    pid=$!
    sleep 0.3
    if kill -0 "$pid" 2>/dev/null; then
        echo "  adb relay 127.0.0.1:5037 -> ${ADB_HOST_SERVER} (pid $pid)"
    else
        warn "adb relay exited -- see .claudeproject/adb-relay.log"
    fi
    return 0
}

# Fills DETECTED_LANGS from LANG_GLOBS (entries "<lang>:<glob>"). Stops at the
# first match unless MULTI_LANG=true (java-angular), which collects every
# language so one polyglot project is created. (ref: DL-010, DL-011 in plan-refactor-improvement-work-items.md)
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

    while [ $attempt -le $max_attempts ]; do
        echo "  Indexing attempt $attempt of $max_attempts..."
        if serena project index 2>&1; then
            relocate_serena_index_logs
            echo "  Indexing succeeded on attempt $attempt."
            return 0
        fi

        if [ $attempt -lt $max_attempts ]; then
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
    register_serena_mcp
    if [ "$REGISTER_REA_MCP" = true ]; then
        register_rea_mcp
    fi

    echo "=== Workspace Ready ==="
    echo ""
    echo "Start an interactive session with:"
    echo "  claude"
    echo ""

    if [ "$#" -gt 0 ]; then
        "$@"
    else
        bash
    fi
    exit 0
fi

# Project-creation gate. The configured Serena folder is
# .claudeproject/serena; a project that has a .serena folder uses that one,
# and re-running `serena project create` on either would fail with
# FileExistsError.
if [ ! -f ".claudeproject/serena/project.yml" ] && [ ! -f ".serena/project.yml" ]; then
    echo "Checking for project initialization..."

    detect_languages

    # `angular` subsumes typescript/html; Serena docs forbid listing them together. (ref: DL-006)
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
        # cause instead so degraded Serena tools aren't misread as breakage. (ref: DL-008)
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
echo ""
echo "Serena is registered automatically. To re-register manually, run:"
echo "  claude mcp remove serena"
echo "  claude mcp add serena -- serena start-mcp-server --context claude-code --project /workspace"
echo ""
echo "Or start an interactive session with:"
echo "  claude"
echo ""

register_serena_mcp

# KiCad MCP: Node front-end (dist/index.js) spawns the venv Python backend.
# KICAD_PYTHON points the Node layer at the --system-site-packages venv, which has
# both the MCP's deps and the system pcbnew bindings; KICAD_BACKEND=swig forces the
# file-based backend (headless KiCad 9 has no running GUI for IPC). (ref: KI-001)
# FREEROUTING_JAR points the autorouter at the baked /opt jar instead of its default
# ~/.kicad-mcp/freerouting.jar (passed explicitly here too, mirroring KICAD_BACKEND). (ref: KI-008)
# A repeated `claude mcp add kicad` fails with already-exists and keeps the
# registered command; the registration persists in .claude.json. When this
# command line changes, precede it with `claude mcp remove kicad >/dev/null 2>&1 || true`
# so existing workspaces pick up the new command.
# REGISTER_KICAD_MCP comes from the variant case table, the single dispatch
# point, which keeps variant names out of the shared flow.
if [ "$REGISTER_KICAD_MCP" = true ]; then
    echo "Registering KiCad MCP server..."
    claude mcp add kicad \
        -e KICAD_PYTHON=/opt/kicad-mcp/.venv/bin/python \
        -e KICAD_BACKEND=swig \
        -e FREEROUTING_JAR=/opt/freerouting/freerouting.jar \
        -- node /opt/kicad-mcp/dist/index.js >/dev/null 2>&1 || warn "KiCad MCP registration failed"
fi

# REA (68k reaches this flow; x86 and android register in the binary-variant
# branch above).
if [ "$REGISTER_REA_MCP" = true ]; then
    register_rea_mcp
fi

if [ "$#" -gt 0 ]; then
    "$@"
else
    bash
fi
