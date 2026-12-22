#!/bin/bash
# Host-side hooks for the opencode harness, sourced by launch.sh. Defines
# functions only: nothing runs at source time because PERSIST_DIR and the
# project path are not known yet. Under set -e the hooks use if/then/fi, never
# a trailing `[ ... ] && ...`. Credentials belong to the provider files
# (providers/*.sh).

# Provider used when --provider is absent; the image carries the same name as
# CLAUDE_ENV_DEFAULT_PROVIDER (harness/opencode/Dockerfile) for containers
# started without launch.sh.
harness_host_default_provider() {
    echo openrouter
}

# Pre-creates the three mount sources so Docker does not create root-owned
# directories.
harness_host_prepare() {
    mkdir -p "$PERSIST_DIR/.opencode/config" "$PERSIST_DIR/.opencode/data" "$PERSIST_DIR/.opencode/state"
}

# Appends the harness mounts to HARNESS_ARGS: configuration (including the
# service setting and user skills), data (opencode.db with sessions and saved
# credentials) and state. The cache is not persisted on purpose: it is
# rebuilt on demand.
harness_host_args() {
    HARNESS_ARGS+=(
        -v "$PERSIST_DIR/.opencode/config:/home/codeuser/.config/opencode"
        -v "$PERSIST_DIR/.opencode/data:/home/codeuser/.local/share/opencode"
        -v "$PERSIST_DIR/.opencode/state:/home/codeuser/.local/state/opencode"
    )
}
