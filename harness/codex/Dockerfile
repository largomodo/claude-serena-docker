# harness/codex/Dockerfile -- OpenAI Codex CLI as the top layers of a variant
# image. Builds codex-env-<variant>:<tag> FROM agent-env-<variant>:<tag> when
# built with ./build.sh --harness codex.
#
# Three stages: `install` runs npm once on agent-env-common and is built on its
# own as ${INSTALL_IMAGE}; `installed` is that image; the final stage copies
# the package from `installed` into the variant named by VARIANT_IMAGE. One
# install serves every variant of a build, it always uses the apt npm (some
# variants put /opt/node first on PATH), and a Codex bump rebuilds the install
# image and the final-stage layers, never a variant layer.
# BASE_TAG is the one tag of all three images (common, install, variant). The
# VARIANT_IMAGE default only lets the file build without build.sh; the result
# then carries the harness on agent-env-common, with no variant.
ARG BASE_TAG=latest
ARG VARIANT_IMAGE=agent-env-common
ARG INSTALL_IMAGE=codex-env-install

FROM agent-env-common:${BASE_TAG} AS install

# The pin is a Dockerfile ARG rather than a compose anchor because build.sh
# builds this file with plain docker build, not compose (as PI_VERSION in
# harness/pi/Dockerfile). The hook behaviour in container.sh depends on the
# documented config layout of this release (system requirements file, ~/.codex
# AGENTS.md and skills), so the version is bumped deliberately.
ARG CODEX_VERSION=0.179.0

USER root
# --ignore-scripts: the install runs as root over the whole dependency tree, so
# no dependency lifecycle script may run at build time; `codex --version` in
# the final stage proves the CLI works without them.
# The target of the link npm creates is recorded next to the package: the
# final stage creates the link itself.
RUN npm install -g --ignore-scripts "@openai/codex@${CODEX_VERSION}" && \
    rm -rf /root/.npm && \
    readlink /usr/local/bin/codex > /usr/local/lib/node_modules/@openai/.claude-env-bin-link

# The final stage copies from the tagged image of the install stage, not from
# the stage itself: build.sh builds codex-env-install:<tag> first (--target
# install). With a stage reference a rebuilt install stage would not reach the
# final images, because their cached layers match on the unchanged build
# definition; an image reference changes with the image.
FROM ${INSTALL_IMAGE}:${BASE_TAG} AS installed

FROM ${VARIANT_IMAGE}:${BASE_TAG}

# Where Codex reads the system requirements file that enforces model_provider;
# codex_write_provider rewrites it on every launch, so codeuser owns it.
# Declared in this stage: an ARG does not cross a FROM, and without it
# CODEX_REQUIREMENTS_FILE below would become /requirements.toml.
ARG CODEX_REQUIREMENTS_DIR=/etc/codex

# Every variant image ends as USER codeuser.
USER root

COPY --from=installed /usr/local/lib/node_modules/@openai /usr/local/lib/node_modules/@openai

# The CLI link is created here and never copied: COPY --from turns a link
# given as its source into a regular file, and the script would then run from
# /usr/local/bin and miss its package.
# The requirements directory is created and chowned here, not in the install
# stage: only the package is copied from the install image, and a directory
# COPY --from creates as a destination is root-owned; codex_write_provider
# would then fail at every launch that runs as codeuser.
RUN ln -s "$(cat /usr/local/lib/node_modules/@openai/.claude-env-bin-link)" /usr/local/bin/codex && \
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
# cache-buster: build.sh passes the year and month, so this layer re-runs once
# a month.
# TRAFILATURA_UA_PATCH=skip builds without the patch if upstream changes the
# line before trafilatura-ua.sh is updated.
ARG TRAFILATURA_UA_REFRESH=0
ARG TRAFILATURA_UA_PATCH=
USER root
RUN TRAFILATURA_UA_PATCH="${TRAFILATURA_UA_PATCH}" /usr/local/bin/trafilatura-ua.sh /opt/cli-tools/.venv/bin/python
USER codeuser
WORKDIR /workspace
