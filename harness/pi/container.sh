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
    # Project settings outrank the agent directory's, so a defaultProvider
    # there can send the session to a provider other than the selected one,
    # under every provider.
    if [ -f "$WORKSPACE_DIR/.pi/settings.json" ] && jq -e '.defaultProvider' "$WORKSPACE_DIR/.pi/settings.json" >/dev/null 2>&1; then
        warn "$WORKSPACE_DIR/.pi/settings.json sets defaultProvider -- it overrides the provider chosen at launch"
    fi
    # A credential stored by /login outranks the forwarded key, under every
    # provider, and sits in the state folder on the host.
    if [ -f "$HOME_DIR/.pi/agent/auth.json" ] && ! jq -e '. == {}' "$HOME_DIR/.pi/agent/auth.json" >/dev/null 2>&1; then
        warn "$HOME_DIR/.pi/agent/auth.json holds stored credentials -- a stored credential outranks the forwarded key"
    fi
}

# pi_json_edit <file> <jq filter> [jq args...]: applies the filter to the file
# (to {} when it does not exist), writes a temp file in the same directory and
# renames it over the file, so Pi never reads a half-written file. Invalid JSON
# or a failing filter leaves the file alone, names it and returns 1. Provider
# files call this; callers decide whether a failure is fatal.
pi_json_edit() {
    local file="$1" filter="$2" tmp status=0
    shift 2
    if ! tmp=$(mktemp "$(dirname "$file")/.pi-json-edit.XXXXXX"); then
        echo "  Error: cannot create a temporary file next to $file"
        return 1
    fi
    if [ -f "$file" ]; then
        jq "$@" "$filter" "$file" > "$tmp" 2>/dev/null || status=$?
    else
        printf '{}\n' | jq "$@" "$filter" > "$tmp" 2>/dev/null || status=$?
    fi
    if [ "$status" -ne 0 ]; then
        rm -f "$tmp"
        echo "  Error: cannot edit $file (invalid JSON or a failing edit)"
        return 1
    fi
    if ! mv "$tmp" "$file"; then
        rm -f "$tmp"
        echo "  Error: cannot replace $file"
        return 1
    fi
    return 0
}

# pi_split_ids <comma list>: prints each non-empty, space-trimmed ID on its own
# line. Split with `IFS=, read -ra`, never by unquoted expansion: IDs may
# contain glob characters such as [1m].
pi_split_ids() {
    local parts=() id
    IFS=, read -ra parts <<< "$1"
    for id in "${parts[@]}"; do
        id="${id#"${id%%[![:space:]]*}"}"
        id="${id%"${id##*[![:space:]]}"}"
        if [ -n "$id" ]; then
            printf '%s\n' "$id"
        fi
    done
    return 0
}

# pi_drop_provider_state: removes the image-owned gateway entry from
# ~/.pi/agent/models.json so a launch under another provider leaves no stale
# entry (its URL and model list). Never creates the file; other providers in it
# are untouched. Returns 1 for an unreadable file or a failed edit.
pi_drop_provider_state() {
    local models="$HOME_DIR/.pi/agent/models.json"
    if [ ! -f "$models" ]; then
        return 0
    fi
    if ! jq empty "$models" >/dev/null 2>&1; then
        echo "  Error: $models is not valid JSON"
        return 1
    fi
    if jq -e '(.providers // {}) | has("gateway")' "$models" >/dev/null 2>&1; then
        if ! pi_json_edit "$models" 'del(.providers.gateway)'; then
            return 1
        fi
    fi
    return 0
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
        # shellcheck disable=SC2016 # the pattern matches a literal ${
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

# harness_mcp_unregister <name>: removes the user-level entry so a server of
# another variant does not stay in the shared state folder. An absent entry
# (or an absent mcp.json) is success. The file is edited directly: the edit is
# one key, and `pi mcp remove` reports an absent entry as a failure.
harness_mcp_unregister() {
    local name="$1" mcp="$HOME_DIR/.pi/agent/mcp.json"
    if [ ! -f "$mcp" ]; then
        return 0
    fi
    # shellcheck disable=SC2016 # jq variables, not shell expansions
    if jq -e --arg n "$name" '(.mcpServers // {}) | has($n)' "$mcp" >/dev/null 2>&1; then
        pi_json_edit "$mcp" 'del(.mcpServers[$n])' --arg n "$name"
        return $?
    fi
    return 0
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

# harness_uninstall_skill <name>: removes a bundled skill another variant
# copied into ~/.pi/agent/skills, so the shared state folder does not keep a skill
# whose tools this image lacks. An absent skill is success; a name with a slash
# is refused, so only a direct child of the skills directory can go.
harness_uninstall_skill() {
    local name="$1" dst
    case "$name" in
        '' | . | .. | */*) return 1 ;;
    esac
    dst="$HOME_DIR/.pi/agent/skills/$name"
    if [ -e "$dst" ]; then
        if ! rm -rf "$dst"; then
            return 1
        fi
        echo "  Removed $name skill from ~/.pi/agent/skills."
    fi
    return 0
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
