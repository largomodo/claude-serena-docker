#!/bin/bash
# shellcheck disable=SC2034  # the table variables are read by the sourcing script
# Sourced (never executed) by init-workspace.sh and mcp-reregister, staged at
# /usr/local/share/claude-env/variant.sh. Holds the variant dispatch table and
# the MCP registration functions that depend on it, so the entrypoint and
# mcp-reregister run the same registrations. Registration goes through the
# harness hooks (harness_mcp_register, harness_mcp_unregister, harness_install_skill, harness_uninstall_skill,
# harness_serena_context) that the caller sources from harness.sh first.
#
# No set -e, no exit and no output at source time: the file is sourced under
# the callers' set -e, so conditionals use if/then/fi rather than a trailing
# `[ ... ] && ...`.

# Non-fatal diagnostics share one stderr prefix so a degraded step stands out
# from normal progress output. Returns 0 so a degraded step never aborts the
# shell under set -e.
warn() { echo "  Warning: $*" >&2; }

# require_harness: the guard and path constants shared by init-workspace.sh and
# mcp-reregister.sh. HARNESS is image ENV set by harness/<name>/Dockerfile and
# harness.sh is the hook file that Dockerfile stages; both are absent in the
# harness-free agent-env-common and agent-env-<variant> images, which cannot
# start a session. Reads TEMPLATE_DIR from the caller; sets the constants the
# harness hooks read and
# PERSIST_DIR, the single source of every state-folder path.
require_harness() {
    if [ -z "${HARNESS:-}" ] || [ ! -f "$TEMPLATE_DIR/harness.sh" ]; then
        echo "Error: no agent harness in this image (HARNESS unset or $TEMPLATE_DIR/harness.sh missing)." >&2
        echo "  agent-env-common and agent-env-<variant> have no harness; run a <harness>-env-<variant> image, built with ./build.sh --harness <name>." >&2
        exit 1
    fi
    WORKSPACE_DIR="/workspace"
    HOME_DIR="/home/codeuser"
    PERSIST_DIR="$WORKSPACE_DIR/.${HARNESS}project"
}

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
# the rea MCP entry as name=value pairs. Names only: register_rea_mcp resolves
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
    # exist, so it's free for pure Java+Angular projects.
    java-angular)
        LANG_GLOBS=(
            "java:*.java"
            "angular:angular.json"
            "typescript:*.ts"
            "python:*.py"
        )
        MULTI_LANG=true
        # SERENA_MAX_ATTEMPTS=3 matches the java variant -- JDT-LS's 2G heap is
        # the binding cold-start constraint; the Angular LS first-use download
        # fits inside a smaller budget, comparable to clangd's, so 3 covers the
        # combined cold start.
        SERENA_MAX_ATTEMPTS=3
        ;;
    # arduino shares clangd detection; `.ino` is not a clangd extension, so an
    # .ino-only sketch reports no source files and the compile-database
    # recipe in arduino-notes.md is the manual step.
    # c-kmod indexes a kernel module's sources; clangd needs the compile
    # database kmod-compdb writes after the first `make` (c-kmod-notes.md).
    # fnirsi1013d indexes the C sources of payloads and host tools written next to
    # the firmware under analysis; the firmware images themselves are opened
    # with binwalk/radare2, not Serena.
    c|c-pico|arduino|c-kmod|fnirsi1013d)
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
    # No Serena-supported Verilog LSP; Python covers helper/testbench scripts.
    # SERENA_MAX_ATTEMPTS=2 matches other variants without cold-start-heavy LSPs.
    gowin)
        LANG_GLOBS=("python:*.py")
        SERENA_MAX_ATTEMPTS=2
        ;;
    # KiCad files (.kicad_pcb/.kicad_sch) are s-expressions with no Serena LSP;
    # Python covers automation/helper scripts. KiCad MCP registered via REGISTER_KICAD_MCP below.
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

# Remove-then-add (or add-or-replace) convergence lives in the harness hook;
# this function only names the registration. Failure is a warn so a broken
# registration never stops the shell from starting.
register_serena_mcp() {
    harness_mcp_register serena direct -- \
        serena start-mcp-server --context "$(harness_serena_context)" --project /workspace \
        || warn "Serena MCP registration failed -- re-register with: mcp-reregister"
    return 0
}

# REA MCP server (x86, 68k, android): `rea mcp` is the stdio server baked at
# /opt/rea. The hook converges the entry on every launch, so an image that
# changes the env block below wins over a persisted entry. REA_MCP_ENV_VARS
# holds variable names, not values: each value is read from the image ENV so
# the paths are single-sourced in the Dockerfile. The variables are passed
# explicitly because the MCP entry must not depend on the shell that spawns
# it. The compact input-schema profile shrinks REA's ~270-tool catalog
# advertisement (REA's own guidance for agent clients).
register_rea_mcp() {
    local env_args=() name

    # A name unset in the image is left out with a warning instead of being
    # registered with an empty value; registration itself still proceeds.
    for name in "${REA_MCP_ENV_VARS[@]}"; do
        if [ -n "${!name:-}" ]; then
            env_args+=("$name=${!name}")
        else
            warn "REA MCP: $name unset in this image -- omitted from the registration"
        fi
    done
    env_args+=(REA_MCP_INPUT_SCHEMA_PROFILE=compact)

    echo "Registering REA MCP server..."
    harness_mcp_register rea deferred "${env_args[@]}" -- rea mcp \
        || warn "REA MCP registration failed -- re-register with: mcp-reregister"
    return 0
}

# KiCad MCP: Node front-end (dist/index.js) spawns the venv Python backend.
# KICAD_PYTHON points the Node layer at the --system-site-packages venv, which has
# both the MCP's deps and the system pcbnew bindings; KICAD_BACKEND=swig forces the
# file-based backend (headless KiCad 9 has no running GUI for IPC).
# FREEROUTING_JAR points the autorouter at the baked /opt jar instead of its default
# ~/.kicad-mcp/freerouting.jar (passed explicitly here too, mirroring KICAD_BACKEND).
# The hook converges the registration on every launch, so a changed command
# line here reaches existing workspaces without a manual remove.
register_kicad_mcp() {
    echo "Registering KiCad MCP server..."
    harness_mcp_register kicad deferred \
        KICAD_PYTHON=/opt/kicad-mcp/.venv/bin/python \
        KICAD_BACKEND=swig \
        FREEROUTING_JAR=/opt/freerouting/freerouting.jar \
        -- node /opt/kicad-mcp/dist/index.js \
        || warn "KiCad MCP registration failed -- re-register with: mcp-reregister"
    return 0
}

# One ordered registration pass for the image's variant: serena, then kicad,
# then rea. REGISTER_KICAD_MCP and REGISTER_REA_MCP come from the case table
# above, the single dispatch point, which keeps variant names out of the shared
# flow. Always returns 0: every failure is already a warn.
register_variant_mcps() {
    register_serena_mcp
    if [ "$REGISTER_KICAD_MCP" = true ]; then
        register_kicad_mcp
    else
        unregister_variant_mcp kicad
    fi
    if [ "$REGISTER_REA_MCP" = true ]; then
        register_rea_mcp
    else
        unregister_variant_mcp rea
    fi
    return 0
}

# One state folder serves every variant of a project, so a kicad or rea entry
# registered under another variant would point at a binary this image lacks.
# Only these two image-owned names are ever removed; servers a user added are
# not touched. Failure is a warn, as for a registration.
unregister_variant_mcp() {
    harness_mcp_unregister "$1" \
        || warn "could not remove the $1 MCP entry left by another variant -- remove it in the agent's MCP settings"
    return 0
}

# REA's bundled skill is installed on every launch, like the tool sheet, so a
# REA bump in the image replaces a persisted copy instead of leaving a skill
# that describes an older tool catalog. Kept apart from register_rea_mcp
# because mcp-reregister needs the registrations only.
install_variant_skills() {
    local skill_src=/opt/rea/lib/node_modules/rea-agents/skills/reverse-engineer-anything

    if [ "$REGISTER_REA_MCP" = true ]; then
        if [ -d "$skill_src" ]; then
            harness_install_skill "$skill_src"
        else
            warn "REA skill not found at $skill_src -- image built without install-rea.sh?"
        fi
    else
        # The state folder is shared across variants: a copy made under a REA
        # variant would describe tools this image does not have.
        harness_uninstall_skill "$(basename "$skill_src")" \
            || warn "could not remove the $(basename "$skill_src") skill left by another variant"
    fi
    return 0
}
