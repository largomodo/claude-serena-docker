#!/bin/bash
# Codex hooks for init-workspace.sh and mcp-reregister, staged at
# /usr/local/share/claude-env/harness.sh. Sourced, never executed: functions
# only, nothing runs at source time. Hooks may read WORKSPACE_DIR, PERSIST_DIR,
# TEMPLATE_DIR, HOME_DIR and VARIANT and call warn() (from variant.sh).
#
# Under the callers' set -e, conditionals here use if/then/fi, never a
# trailing `[ ... ] && ...`.

# Config setup and tool-sheet delivery. Called as a plain statement in the
# main shell: it may exit 1.
harness_provision() {
    local codex_home="$HOME_DIR/.codex"

    # ~/.codex is the launch mount of $PERSIST_DIR/.codex; a failure here means
    # the mount is broken and nothing Codex writes would persist.
    if ! mkdir -p "$codex_home"; then
        echo "  Error: cannot create ~/.codex -- check the .codex mount under $PERSIST_DIR"
        exit 1
    fi

    # The sheet is an image-owned whole file (AGENTS.md is Codex's global
    # instructions file), copied on every launch so the persisted copy never
    # goes stale. A missing sheet is fatal for the same reason as under claude.
    if [ -f "$TEMPLATE_DIR/claude-env.md" ]; then
        cp "$TEMPLATE_DIR/claude-env.md" "$codex_home/AGENTS.md"
        echo "  Installed container tool sheet."
    else
        echo "  Error: container tool sheet not found in $TEMPLATE_DIR -- image was built without the concat+check step; rebuild with ./build.sh --harness codex <tag> $VARIANT"
        exit 1
    fi

    # Seeded once and the user's afterwards; only the MCP registrations that
    # harness_mcp_register writes through `codex mcp` change it. The
    # container is the security boundary, so Codex's own approval and
    # sandbox layer is off, like the claude alias and Pi; analytics are off
    # because no session content should leave through a side channel.
    if [ ! -f "$codex_home/config.toml" ]; then
        cat > "$codex_home/config.toml" <<'TOML'
approval_policy = "never"
sandbox_mode = "danger-full-access"

[analytics]
enabled = false
TOML
    fi

    # A trusted project's config can override the model, not the provider.
    if [ -f "$WORKSPACE_DIR/.codex/config.toml" ] \
        && python3 -c 'import sys, tomllib; sys.exit(0 if "model" in tomllib.load(open(sys.argv[1], "rb")) else 1)' "$WORKSPACE_DIR/.codex/config.toml" 2>/dev/null; then
        warn "$WORKSPACE_DIR/.codex/config.toml sets model -- it overrides the model chosen for this provider"
    fi
}

# harness_mcp_register <name> <direct|deferred> [K=V ...] -- <cmd...>
# The exposure argument has no Codex equivalent and is ignored. `codex mcp add`
# is preceded by a remove so a changed registration replaces the old one; the
# one `|| true` covers "no registration yet".
harness_mcp_register() {
    local name="$1" env_args=()
    shift 2
    while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do
        env_args+=(--env "$1")
        shift
    done
    if [ "$#" -gt 0 ]; then
        shift
    fi
    codex mcp remove "$name" >/dev/null 2>&1 || true
    codex mcp add "$name" "${env_args[@]}" -- "$@" >/dev/null 2>&1
}

# harness_mcp_unregister <name>: removes the registration so a server of
# another variant does not stay in the shared state folder; the `|| true`
# covers "no registration".
harness_mcp_unregister() {
    codex mcp remove "$1" >/dev/null 2>&1 || true
}

# harness_install_skill <dir>: copies a bundled skill directory into
# ~/.codex/skills on every launch so an image bump replaces the persisted copy.
harness_install_skill() {
    local src="$1"
    local dst
    dst="$HOME_DIR/.codex/skills/$(basename "$src")"

    mkdir -p "$(dirname "$dst")"
    rm -rf "$dst"
    if cp -r "$src" "$dst"; then
        echo "  Installed $(basename "$src") skill into ~/.codex/skills."
    else
        warn "skill copy failed -- copy $src to $dst manually"
    fi
}

# harness_uninstall_skill <name>: removes a bundled skill another variant
# copied into ~/.codex/skills, so the shared state folder does not keep a skill
# whose tools this image lacks. An absent skill is success; a name with a slash
# is refused, so only a direct child of the skills directory can go.
harness_uninstall_skill() {
    local name="$1" dst
    case "$name" in
        '' | . | .. | */*) return 1 ;;
    esac
    dst="$HOME_DIR/.codex/skills/$name"
    if [ -e "$dst" ]; then
        if ! rm -rf "$dst"; then
            return 1
        fi
        echo "  Removed $name skill from ~/.codex/skills."
    fi
    return 0
}

# Value for `serena start-mcp-server --context`: Serena ships a codex context.
harness_serena_context() {
    echo codex
}

# Command that starts a session.
harness_start_hint() {
    echo codex
}

# codex_toml_string <field> <value>: prints the value as a TOML basic string.
# A double quote, a backslash or a newline would let a .env value break out of
# the string, so they are refused; the message names the field, never the value.
codex_toml_string() {
    local field="$1" value="$2"
    case "$value" in
        *'"'* | *\\* | *$'\n'*)
            echo "  Error: $field must not contain a double quote, a backslash or a newline" >&2
            return 1
            ;;
    esac
    printf '"%s"' "$value"
    return 0
}

# codex_write_provider <id> <name> <base_url> <env_key> <model>: the one place
# the provider TOML is written, called by every codex provider file. The system
# requirements file enforces model_provider ("overriding local and session
# configuration"), so every way of starting Codex is routed without a wrapper,
# the credential store is ephemeral and the user's config.toml never holds a
# key or a URL. The model is a default, not a requirement: it goes into the
# system config.toml next to the requirements file, the layer below the user's
# config.toml, so a model the user sets there or with -m wins. (Codex ignores a
# model placed in the requirements file.) Both files live in the container, so
# no stale state exists. Each is written to a temp file and renamed.
codex_write_provider() {
    local id="$1" name="$2" base_url="$3" env_key="$4" model="$5"
    local file="${CODEX_REQUIREMENTS_FILE:-/etc/codex/requirements.toml}" tmp q_name q_url q_key q_model
    local model_file
    model_file="$(dirname "$file")/config.toml"
    if ! [[ "$id" =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
        echo "  Error: invalid provider id '$id'"
        return 1
    fi
    if ! q_name=$(codex_toml_string "provider name" "$name"); then
        return 1
    fi
    if ! q_url=$(codex_toml_string "base URL" "$base_url"); then
        return 1
    fi
    if ! q_key=$(codex_toml_string "env_key" "$env_key"); then
        return 1
    fi
    if ! q_model=$(codex_toml_string "model" "$model"); then
        return 1
    fi
    if ! tmp=$(mktemp "$file.XXXXXX"); then
        echo "  Error: cannot write next to $file"
        return 1
    fi
    cat > "$tmp" <<TOML
model_provider = "$id"
cli_auth_credentials_store = "ephemeral"
check_for_update_on_startup = false

[model_providers.$id]
name = $q_name
base_url = $q_url
env_key = $q_key
wire_api = "responses"
requires_openai_auth = false

[feedback]
enabled = false
TOML
    if ! mv "$tmp" "$file"; then
        rm -f "$tmp"
        echo "  Error: cannot replace $file"
        return 1
    fi
    if ! tmp=$(mktemp "$model_file.XXXXXX"); then
        echo "  Error: cannot write next to $model_file"
        return 1
    fi
    printf 'model = %s\n' "$q_model" > "$tmp"
    if ! mv "$tmp" "$model_file"; then
        rm -f "$tmp"
        echo "  Error: cannot replace $model_file"
        return 1
    fi
    return 0
}
