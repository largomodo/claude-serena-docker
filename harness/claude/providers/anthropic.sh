#!/bin/bash
# Provider anthropic for the claude harness. Sourced by launch.sh on the host
# and by init-workspace.sh in the container; defines functions only, none of
# which runs at source time. This provider has no container half. It never
# looks at a stored login: an interactive login is never inspected.

# Names whose shell values must win over .env.
provider_host_source_names() {
    echo CLAUDE_CODE_OAUTH_TOKEN
}

# Forwards the optional token and warns about settings files that can send the
# session elsewhere. Warnings only: a settings file with ANTHROPIC_BASE_URL is a
# documented setup path, and a refusal would break existing setups. Read-only.
provider_host_setup() {
    local f
    FORWARD_NAMES+=(CLAUDE_CODE_OAUTH_TOKEN)
    while IFS= read -r f; do
        if [ -n "$f" ]; then
            echo "Warning: $f sets ANTHROPIC_* or apiKeyHelper; it can send this session to an endpoint other than Anthropic" >&2
        fi
    done < <(claude_settings_redirect_files "$PERSIST_DIR/.claude"; claude_settings_redirect_files "$ABSOLUTE_PATH/.claude")
}
