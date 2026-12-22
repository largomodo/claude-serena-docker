#!/bin/bash
# Host-side hooks for the pi harness, sourced by launch.sh. Defines functions
# only: nothing runs at source time because PERSIST_DIR and the project path
# are not known yet. Under set -e the hooks use if/then/fi, never a trailing
# `[ ... ] && ...`. Credentials belong to the provider files (providers/*.sh).

# Provider used when --provider is absent; the image carries the same name as
# CLAUDE_ENV_DEFAULT_PROVIDER (harness/pi/Dockerfile) for containers started
# without launch.sh.
harness_host_default_provider() {
    echo openrouter
}

# Pre-creates the whole ~/.pi mount source so Docker does not create a
# root-owned parent.
harness_host_prepare() {
    mkdir -p "$PERSIST_DIR/.pi"
}

# Appends the harness mounts to HARNESS_ARGS. The whole directory is mounted so
# sessions, settings, auth and mcp.json persist per project.
harness_host_args() {
    HARNESS_ARGS+=(-v "$PERSIST_DIR/.pi:/home/codeuser/.pi")
}
