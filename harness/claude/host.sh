#!/bin/bash
# Host-side hooks for the claude harness, sourced by launch.sh. Defines
# functions only: nothing runs at source time because PERSIST_DIR and the
# project path are not known yet. Under set -e the hooks use if/then/fi, never
# a trailing `[ ... ] && ...`. The file also holds helpers the claude provider
# files (providers/*.sh) call on the host.

# Provider used when --provider is absent; the image carries the same name as
# CLAUDE_ENV_DEFAULT_PROVIDER (harness/claude/Dockerfile) for containers started
# without launch.sh.
harness_host_default_provider() {
    echo anthropic
}

# claude_settings_redirect_files <dir>: prints, one per line, each of
# <dir>/settings.json and <dir>/settings.local.json that exists and sets
# ANTHROPIC_* variables or an apiKeyHelper, either of which can send the
# session to another endpoint. A plain grep, so it also matches a key inside a
# string; callers treat a hit as a reason to look, not as proof. Always returns 0.
claude_settings_redirect_files() {
    local dir="$1" f
    for f in "$dir/settings.json" "$dir/settings.local.json"; do
        if [ -f "$f" ] && grep -qE '"ANTHROPIC_|"apiKeyHelper"' "$f"; then
            echo "$f"
        fi
    done
    return 0
}

# claude_bearer_setup <key-var> <base-url> <role-prefix>: shared body of the
# gateway and openrouter providers (role-prefix GATEWAY or OPENROUTER). Claude
# Code talks to an Anthropic-Messages endpoint with a bearer token, so:
#   - the key becomes ANTHROPIC_AUTH_TOKEN and an explicitly empty
#     ANTHROPIC_API_KEY is passed, because an unset variable would let a key
#     from the state folder be used instead;
#   - stored credentials or settings that could outrank the token refuse the
#     launch (a stored login blocks it), project settings only warn;
#   - each role variable is assigned unconditionally, empty when unset, so a
#     value exported in the host shell under a derived name is never forwarded.
# Refusals exit 1; nothing here creates anything.
# shellcheck disable=SC2034 # the launch.sh forward loop reads these by name
claude_bearer_setup() {
    local key_var="$1" base_url="$2" prefix="$3" f role var
    provider_require_vars "$key_var"
    f=$(claude_settings_redirect_files "$PERSIST_DIR/.claude")
    if [ -n "$f" ]; then
        echo "Error: the following settings set ANTHROPIC_* or apiKeyHelper and would outrank the provider; put model pins in ${prefix}_*_MODEL instead:" >&2
        echo "$f" >&2
        exit 1
    fi
    if [ -f "$PERSIST_DIR/.claude/.credentials.json" ] && grep -q claudeAiOauth "$PERSIST_DIR/.claude/.credentials.json"; then
        echo "Error: $PERSIST_DIR/.claude/.credentials.json holds a stored Claude login, which can outrank the provider's token. Launch once with --provider anthropic and run /logout, or delete the file." >&2
        exit 1
    fi
    while IFS= read -r f; do
        if [ -n "$f" ]; then
            echo "Warning: $f sets ANTHROPIC_* or apiKeyHelper; it can send this session to another endpoint than the selected provider" >&2
        fi
    done < <(claude_settings_redirect_files "$ABSOLUTE_PATH/.claude")

    ANTHROPIC_AUTH_TOKEN="${!key_var}"
    ANTHROPIC_BASE_URL="$base_url"
    for role in FABLE OPUS SONNET HAIKU; do
        var="${prefix}_${role}_MODEL"
        printf -v "ANTHROPIC_DEFAULT_${role}_MODEL" '%s' "${!var:-}"
    done
    var="${prefix}_SUBAGENT_MODEL"
    CLAUDE_CODE_SUBAGENT_MODEL="${!var:-}"
    FORWARD_NAMES+=(ANTHROPIC_AUTH_TOKEN ANTHROPIC_BASE_URL
        ANTHROPIC_DEFAULT_FABLE_MODEL ANTHROPIC_DEFAULT_OPUS_MODEL
        ANTHROPIC_DEFAULT_SONNET_MODEL ANTHROPIC_DEFAULT_HAIKU_MODEL
        CLAUDE_CODE_SUBAGENT_MODEL)
    PROVIDER_ARGS+=(-e ANTHROPIC_API_KEY= -e CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1)
    return 0
}

# Pre-creates the state-folder directory the mount below needs, so Docker does
# not create it root-owned.
harness_host_prepare() {
    mkdir -p "$PERSIST_DIR/.claude"
}

# Appends the harness mounts and variables to HARNESS_ARGS.
# This is the single first-launch decision. The container never re-derives it:
# init-workspace.sh reads CLAUDE_JSON_MOUNTED to choose between the bind-mounted
# file and the EXIT-trap copy. The onboarding marker check keeps a half-written
# .claude.json from an aborted first run from being mounted over a fresh one.
harness_host_args() {
    HARNESS_ARGS+=(-v "$PERSIST_DIR/.claude:/home/codeuser/.claude")
    if [ -f "$PERSIST_DIR/.claude.json" ] \
        && grep -q '"hasCompletedOnboarding": true' "$PERSIST_DIR/.claude.json" 2>/dev/null; then
        echo "Detected existing Claude Code credentials -- mounting .claude.json"
        HARNESS_ARGS+=(-v "$PERSIST_DIR/.claude.json:/home/codeuser/.claude.json" -e CLAUDE_JSON_MOUNTED=true)
    else
        echo "First launch -- .claude.json will be created by Claude Code inside the container"
        HARNESS_ARGS+=(-e CLAUDE_JSON_MOUNTED=false)
    fi
}
