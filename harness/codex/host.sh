#!/bin/bash
# Host-side hooks for the codex harness, sourced by launch.sh. Defines functions
# only: nothing runs at source time because PERSIST_DIR and the project path
# are not known yet. Under set -e the hooks use if/then/fi, never a trailing
# `[ ... ] && ...`. There is no harness_host_default_provider: --provider is
# required, so a codex session is never routed by default.

# Pre-creates the whole ~/.codex mount source so Docker does not create a
# root-owned parent.
harness_host_prepare() {
    mkdir -p "$PERSIST_DIR/.codex"
}

# Appends the harness mounts to HARNESS_ARGS. The whole directory is mounted so
# config.toml, sessions, skills and AGENTS.md persist per project.
harness_host_args() {
    HARNESS_ARGS+=(-v "$PERSIST_DIR/.codex:/home/codeuser/.codex")
}
