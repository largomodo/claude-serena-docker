#!/bin/bash
# Pi hooks for init-workspace.sh and mcp-reregister, staged at
# /usr/local/share/claude-env/harness.sh. Sourced, never executed: functions
# only, nothing runs at source time. Hooks may read WORKSPACE_DIR, PERSIST_DIR,
# TEMPLATE_DIR, HOME_DIR and VARIANT and call warn() (from variant.sh).
#
# Under the callers' set -e, conditionals here use if/then/fi, never a
# trailing `[ ... ] && ...`.

# Config setup and tool-sheet delivery. Called as a plain statement in the
# main shell: it may exit 1.
harness_provision() {
    # ~/.pi is the launch mount of $PERSIST_DIR/.pi; a failure here means the
    # mount is broken and nothing Pi writes would persist.
    if ! mkdir -p "$HOME_DIR/.pi/agent"; then
        echo "  Error: cannot create ~/.pi/agent -- check the .pi mount under $PERSIST_DIR"
        exit 1
    fi

    # The sheet is an image-owned whole file (APPEND_SYSTEM.md is appended to
    # Pi's system prompt), copied on every launch so the persisted copy never
    # goes stale. A missing sheet is fatal for the same reason as under claude:
    # a silent start without it would defeat deterministic delivery.
    if [ -f "$TEMPLATE_DIR/claude-env.md" ]; then
        cp "$TEMPLATE_DIR/claude-env.md" "$HOME_DIR/.pi/agent/APPEND_SYSTEM.md"
        echo "  Installed container tool sheet."
    else
        echo "  Error: container tool sheet not found in $TEMPLATE_DIR -- image was built without the concat+check step; rebuild with ./build.sh --harness pi <tag> $VARIANT"
        exit 1
    fi

    # A trusted project's own .pi files replace the image's, they are not
    # combined with them; say so rather than silently lose the sheet or serena.
    if [ -f "$WORKSPACE_DIR/.pi/APPEND_SYSTEM.md" ]; then
        warn "$WORKSPACE_DIR/.pi/APPEND_SYSTEM.md exists -- a trusted project's copy replaces the image's tool sheet"
    fi
    if [ -f "$WORKSPACE_DIR/.pi/mcp.json" ] && jq -e '.mcpServers.serena' "$WORKSPACE_DIR/.pi/mcp.json" >/dev/null 2>&1; then
        warn "$WORKSPACE_DIR/.pi/mcp.json defines serena -- a trusted project's entry replaces the registered one"
    fi
}

# harness_mcp_register <name> <direct|deferred> [K=V ...] -- <cmd...>
# `pi mcp add` adds or replaces, so no remove step is needed. Exposure is
# always explicit: Pi's default (codemode) hides tools from the model.
# Pi expands ${...} in env values and executes values starting with !, so any
# such value is refused before Pi sees it; the values here come from the image
# ENV and the variant table, never from users, so a refusal means a bug.
harness_mcp_register() {
    local name="$1" exposure="$2" env_args=() pair
    shift 2
    if [ "$exposure" != direct ] && [ "$exposure" != deferred ]; then
        warn "MCP $name: exposure must be direct or deferred, got '$exposure'"
        return 1
    fi
    while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do
        pair="$1"
        case "$pair" in
            *'${'*)
                warn "MCP $name: refusing env ${pair%%=*}: value contains \${"
                return 1
                ;;
            *=!*)
                warn "MCP $name: refusing env ${pair%%=*}: value starts with !"
                return 1
                ;;
        esac
        env_args+=(--env "$pair")
        shift
    done
    if [ "$#" -gt 0 ]; then
        shift
    fi
    pi mcp add "$name" --exposure "$exposure" "${env_args[@]}" -- "$@" >/dev/null 2>&1
}

# harness_install_skill <dir>: copies a bundled skill directory into
# ~/.pi/agent/skills on every launch so an image bump replaces the persisted
# copy.
harness_install_skill() {
    local src="$1"
    local dst
    dst="$HOME_DIR/.pi/agent/skills/$(basename "$src")"

    mkdir -p "$(dirname "$dst")"
    rm -rf "$dst"
    if cp -r "$src" "$dst"; then
        echo "  Installed $(basename "$src") skill into ~/.pi/agent/skills."
    else
        warn "skill copy failed -- copy $src to $dst manually"
    fi
}

# Value for `serena start-mcp-server --context`: Serena ships no Pi context,
# so this is the absolute path of the file harness/pi/Dockerfile stages.
harness_serena_context() {
    echo /usr/local/share/claude-env/harness-serena-context.yml
}

# Command that starts a session.
harness_start_hint() {
    echo pi
}
