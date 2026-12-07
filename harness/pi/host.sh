#!/bin/bash
# Host-side hooks for the pi harness, sourced by launch.sh. Defines functions
# only: nothing runs at source time because PERSIST_DIR and the project path
# are not known yet. Under set -e the hooks use if/then/fi, never a trailing
# `[ ... ] && ...`.

# Variables launch.sh forwards into the container as -e NAME, one per line.
# The OpenRouter key lives in the gitignored .env next to launch.sh (or the
# shell); it is never written into the state folder.
harness_host_forward_names() {
    echo OPENROUTER_API_KEY
}

# Pre-creates the whole ~/.pi mount source so Docker does not create a
# root-owned parent, and warns when no key will reach the container.
harness_host_prepare() {
    mkdir -p "$PERSIST_DIR/.pi"
    if [ -z "${OPENROUTER_API_KEY:-}" ]; then
        echo "Warning: OPENROUTER_API_KEY is empty -- pi has no OpenRouter key. Set it in .env next to launch.sh or export it; a spending limit on the key is recommended." >&2
    fi
}

# Appends the harness mounts to HARNESS_ARGS. The whole directory is mounted so
# sessions, settings, auth and mcp.json persist per project.
harness_host_args() {
    HARNESS_ARGS+=(-v "$PERSIST_DIR/.pi:/home/codeuser/.pi")
}
