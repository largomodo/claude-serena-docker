# harness/codex/Dockerfile -- OpenAI Codex CLI on top of agent-env-common.
# Builds codex-env-base:<tag>; Dockerfile.<variant> images FROM it when built
# with ./build.sh --harness codex.
ARG BASE_TAG=latest
FROM agent-env-common:${BASE_TAG}

# The pin is a Dockerfile ARG rather than a compose anchor because build.sh
# builds this file with plain docker build, not compose (as PI_VERSION in
# harness/pi/Dockerfile). The hook behaviour in container.sh depends on the
# documented config layout of this release (system requirements file, ~/.codex
# AGENTS.md and skills), so the version is bumped deliberately.
ARG CODEX_VERSION=0.179.0
# Where Codex reads the system requirements file that enforces model_provider;
# codex_write_provider rewrites it on every launch, so codeuser owns it.
ARG CODEX_REQUIREMENTS_DIR=/etc/codex

USER root
# --ignore-scripts: the install runs as root over the whole dependency tree, so
# no dependency lifecycle script may run at build time; `codex --version` below
# proves the CLI works without them.
RUN npm install -g --ignore-scripts "@openai/codex@${CODEX_VERSION}" && \
    rm -rf /root/.npm && \
    mkdir -p "${CODEX_REQUIREMENTS_DIR}" && \
    chown codeuser:codeuser "${CODEX_REQUIREMENTS_DIR}"

# Plain COPY, no --chown: the staged hook file and providers stay root-owned,
# so a UID remap at launch does not copy them.
# harness.sh is the hook file init-workspace.sh and mcp-reregister source.
COPY harness/codex/container.sh /usr/local/share/claude-env/harness.sh

# One file per model provider; init-workspace.sh sources the one named by
# CLAUDE_ENV_PROVIDER.
COPY harness/codex/providers/ /usr/local/share/claude-env/providers/

# Contract version between launch.sh and the provider files in this image;
# launch.sh refuses an image whose value differs from its PROVIDER_API.
LABEL claude-env.provider-api=1

# HARNESS names the harness (image prefix, state folder .<HARNESS>project);
# HARNESS_CMD is the binary variant HEALTHCHECKs run with --version. No
# CLAUDE_ENV_DEFAULT_PROVIDER: a codex container never starts unrouted.
ENV HARNESS=codex HARNESS_CMD=codex CODEX_REQUIREMENTS_FILE=${CODEX_REQUIREMENTS_DIR}/requirements.toml

# The version check runs before the cleanup because a first run may create
# ~/.codex; the image must not ship it (the launch mount supplies it).
USER codeuser
RUN $HARNESS_CMD --version && rm -rf /home/codeuser/.codex

# trafilatura default user agent: current Chrome major, looked up at build time
# and written into the installed package. TRAFILATURA_UA_REFRESH is a
# cache-buster (build.sh passes the epoch) so this layer re-runs on every
# build; it sits last so only this cheap layer re-runs.
# TRAFILATURA_UA_PATCH=skip builds without the patch if upstream changes the
# line before trafilatura-ua.sh is updated.
ARG TRAFILATURA_UA_REFRESH=0
ARG TRAFILATURA_UA_PATCH=
USER root
RUN TRAFILATURA_UA_PATCH="${TRAFILATURA_UA_PATCH}" /usr/local/bin/trafilatura-ua.sh /opt/cli-tools/.venv/bin/python
USER codeuser
WORKDIR /workspace
