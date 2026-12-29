#!/bin/bash
# OpenCode hooks for init-workspace.sh and mcp-reregister, staged at
# /usr/local/share/claude-env/harness.sh. Sourced, never executed: functions
# only, nothing runs at source time. Hooks may read WORKSPACE_DIR, PERSIST_DIR,
# TEMPLATE_DIR, HOME_DIR and VARIANT and call warn() (from variant.sh).
#
# Everything the image decides (provider definitions, the provider policy,
# permissions, MCP registrations) lives in one container-local file,
# /etc/opencode/opencode.json, rewritten on every launch; the user's
# configuration in the state folder is never edited. As with Codex's
# requirements file this protects against accidents, not against the user.
#
# Under the callers' set -e, conditionals here use if/then/fi, never a
# trailing `[ ... ] && ...`.

# opencode_system_config_edit <jq filter> [jq args...]: applies the filter to
# the system file (to {} when it does not exist), writes a temp file in the
# same directory and renames it over the file, so OpenCode never reads a
# half-written file. Invalid JSON or a failing filter leaves the file alone,
# names it and returns 1. Every writer of the file goes through this function,
# so the provision, provider and MCP steps keep each other's keys. Same
# semantics as pi_json_edit, copied because only one harness.sh is staged per
# image.
opencode_system_config_edit() {
    local file="${CLAUDE_ENV_OPENCODE_SYSTEM_CONFIG:-/etc/opencode/opencode.json}"
    local filter="$1" tmp status=0
    shift
    if ! tmp=$(mktemp "$(dirname "$file")/.opencode-edit.XXXXXX"); then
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

# opencode_split_ids <comma list>: prints each non-empty, space-trimmed ID on
# its own line. Split with `IFS=, read -ra`, never by unquoted expansion: IDs
# may contain glob characters such as [1m].
opencode_split_ids() {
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

# opencode_set_provider <providers JSON> <model> <allowed IDs JSON array>: the
# one function both provider files call. The model's provider prefix (text
# before the first /) must be one of the allowed IDs. Replaces .providers
# wholesale, replaces every provider.use rule in .policies with deny * followed
# by one allow per ID (other rules, such as websearch.use, are kept) and sets
# .model. Rule shape: an array of {action, resource, effect}, last match wins.
# The deny-all rule makes saved accounts of other providers (kept in
# opencode.db) unusable, so no stored login can route a request around the
# written providers and the database never needs inspecting.
opencode_set_provider() {
    local providers="$1" model="$2" ids="$3" prefix
    prefix="${model%%/*}"
    if [ "$prefix" = "$model" ] || ! jq -e --arg p "$prefix" 'index($p) != null' <<< "$ids" >/dev/null 2>&1; then
        echo "  Error: the startup model must start with one of: $(jq -r 'map(. + "/") | join(" ")' <<< "$ids" 2>/dev/null)"
        return 1
    fi
    # shellcheck disable=SC2016 # jq variables, not shell expansions
    opencode_system_config_edit '
        .providers = $providers
        | .policies = (((.policies // []) | map(select(.action != "provider.use")))
            + [{action: "provider.use", resource: "*", effect: "deny"}]
            + ($ids | map({action: "provider.use", resource: ., effect: "allow"})))
        | .model = $model' --argjson providers "$providers" --argjson ids "$ids" --arg model "$model"
}

# Config setup and tool-sheet delivery. Called as a plain statement in the
# main shell: it may exit 1.
harness_provision() {
    # ~/.config/opencode is the launch mount of $PERSIST_DIR/.opencode/config;
    # a failure here means the mount is broken and nothing OpenCode writes
    # would persist.
    if ! mkdir -p "$HOME_DIR/.config/opencode"; then
        echo "  Error: cannot create ~/.config/opencode -- check the .opencode mount under $PERSIST_DIR"
        exit 1
    fi

    # The sheet is an image-owned whole file (AGENTS.md is OpenCode's global
    # instructions file), copied on every launch so the persisted copy never
    # goes stale. A missing sheet is fatal for the same reason as under claude.
    if [ -f "$TEMPLATE_DIR/claude-env.md" ]; then
        cp "$TEMPLATE_DIR/claude-env.md" "$HOME_DIR/.config/opencode/AGENTS.md"
        echo "  Installed container tool sheet."
    else
        echo "  Error: container tool sheet not found in $TEMPLATE_DIR -- image was built without the concat+check step; rebuild with ./build.sh --harness opencode <tag> $VARIANT"
        exit 1
    fi

    # The TUI otherwise starts or joins a shared per-user server that does not
    # inherit the shell's environment, so the forwarded provider key would not
    # reach it. With the setting the TUI runs a private server.
    local svc_err
    if ! svc_err=$(opencode service set disabled true 2>&1); then
        echo "  Error: cannot disable the shared OpenCode server -- a shared server would not see the forwarded provider key"
        [ -n "$svc_err" ] && printf '%s\n' "$svc_err" | sed 's/^/    /'
        exit 1
    fi

    # The system file is rebuilt from {} on every launch; the provider step and
    # the MCP step then add their keys. The container is the security
    # boundary, so every tool is allowed (including .env reads) and web search
    # is not gated; update checks and sharing are off.
    # shellcheck disable=SC2016 # jq program, not a shell expansion
    if ! opencode_system_config_edit '{
            permissions: [{action: "*", resource: "*", effect: "allow"}],
            policies: [{action: "websearch.use", resource: "*", effect: "allow"}],
            update: "disable",
            share: "disabled"
        }'; then
        exit 1
    fi

    # A project configuration is read as OpenCode normally does. The provider
    # policy and the provider-level endpoints in the system file still apply,
    # but a project file can change more (docs/providers.md, OpenCode harness notes).
    if [ -f "$WORKSPACE_DIR/opencode.json" ]; then
        warn "$WORKSPACE_DIR/opencode.json exists -- a project configuration is read and can change settings the system file does not pin"
    fi
    if [ -f "$WORKSPACE_DIR/opencode.jsonc" ]; then
        warn "$WORKSPACE_DIR/opencode.jsonc exists -- a project configuration is read and can change settings the system file does not pin"
    fi
    if [ -d "$WORKSPACE_DIR/.opencode" ]; then
        warn "$WORKSPACE_DIR/.opencode exists -- a project configuration is read and can change settings the system file does not pin"
    fi
}

# harness_mcp_register <name> <direct|deferred> [K=V ...] -- <cmd...>
# Sets mcp.servers.<name> in the system file, replacing any previous entry.
# direct puts the server's tools on the native tool list (codemode false);
# deferred leaves them to Code Mode. Env values are written into the file, so
# an {env: or {file: value (which OpenCode would substitute) is refused; the
# values come from the image ENV and the variant table, never from users, so a
# refusal means a bug.
harness_mcp_register() {
    local name="$1" exposure="$2" env_json='{}' pair key value cmd_json arg
    shift 2
    if [ "$exposure" != direct ] && [ "$exposure" != deferred ]; then
        warn "MCP $name: exposure must be direct or deferred, got '$exposure'"
        return 1
    fi
    while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do
        pair="$1"
        key="${pair%%=*}"
        value="${pair#*=}"
        if [[ ! "$key" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
            warn "MCP $name: refusing env '$key': not a valid variable name"
            return 1
        fi
        # shellcheck disable=SC2016 # the patterns match literals
        case "$value" in
            *'{env:'* | *'{file:'*)
                warn "MCP $name: refusing env $key: value contains a substitution"
                return 1
                ;;
        esac
        # shellcheck disable=SC2016 # jq variables, not shell expansions
        if ! env_json=$(jq -c --arg k "$key" --arg v "$value" '. + {($k): $v}' <<< "$env_json"); then
            return 1
        fi
        shift
    done
    if [ "$#" -gt 0 ]; then
        shift
    fi
    # Elements go through --arg one at a time: --args would let jq parse a
    # command argument such as --flag as an option.
    cmd_json='[]'
    for arg in "$@"; do
        # shellcheck disable=SC2016 # jq variables, not shell expansions
        if ! cmd_json=$(jq -c --arg a "$arg" '. + [$a]' <<< "$cmd_json"); then
            return 1
        fi
    done
    # shellcheck disable=SC2016 # jq variables, not shell expansions
    opencode_system_config_edit '
        .mcp.servers[$name] = {
            type: "local",
            command: $cmd,
            environment: $env,
            protocol: "legacy",
            codemode: ($exposure == "deferred")
        }' --arg name "$name" --arg exposure "$exposure" --argjson cmd "$cmd_json" --argjson env "$env_json"
}

# harness_mcp_unregister <name>: drops mcp.servers.<name> from the system
# file. That file lives in the container, not the state folder, so an entry of
# another variant can only come from an earlier call in the same container.
harness_mcp_unregister() {
    # shellcheck disable=SC2016 # jq variables, not shell expansions
    opencode_system_config_edit 'if .mcp.servers then del(.mcp.servers[$name]) else . end' --arg name "$1"
}

# harness_install_skill <dir>: copies a bundled skill directory into
# ~/.config/opencode/skills on every launch so an image bump replaces the
# persisted copy.
harness_install_skill() {
    local src="$1"
    local dst
    dst="$HOME_DIR/.config/opencode/skills/$(basename "$src")"

    mkdir -p "$(dirname "$dst")"
    rm -rf "$dst"
    if cp -r "$src" "$dst"; then
        echo "  Installed $(basename "$src") skill into ~/.config/opencode/skills."
    else
        warn "skill copy failed -- copy $src to $dst manually"
    fi
}

# harness_uninstall_skill <name>: removes a bundled skill another variant
# copied into ~/.config/opencode/skills, so the shared state folder does not keep a skill
# whose tools this image lacks. An absent skill is success; a name with a slash
# is refused, so only a direct child of the skills directory can go.
harness_uninstall_skill() {
    local name="$1" dst
    case "$name" in
        '' | . | .. | */*) return 1 ;;
    esac
    dst="$HOME_DIR/.config/opencode/skills/$name"
    if [ -e "$dst" ]; then
        if ! rm -rf "$dst"; then
            return 1
        fi
        echo "  Removed $name skill from ~/.config/opencode/skills."
    fi
    return 0
}

# Value for `serena start-mcp-server --context`: Serena ships no OpenCode
# context, so this is the absolute path of the harness-neutral file
# harness/opencode/Dockerfile stages (the same file as the pi harness).
harness_serena_context() {
    echo /usr/local/share/claude-env/harness-serena-context.yml
}

# Command that starts a session.
harness_start_hint() {
    echo opencode
}
