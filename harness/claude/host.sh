#!/bin/bash
# Host-side hooks for the claude harness, sourced by launch.sh. Defines
# functions only: nothing runs at source time because PERSIST_DIR and the
# project path are not known yet. Under set -e the hooks use if/then/fi, never
# a trailing `[ ... ] && ...`.

# Variables launch.sh forwards into the container as -e NAME, one per line.
harness_host_forward_names() {
    echo CLAUDE_CODE_OAUTH_TOKEN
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
