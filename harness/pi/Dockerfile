# harness/pi/Dockerfile -- Pi coding agent as the top layers of a variant image.
# Builds pi-env-<variant>:<tag> FROM agent-env-<variant>:<tag> when built with
# ./build.sh --harness pi.
#
# Three stages: `install` runs npm once on agent-env-common and is built on its
# own as ${INSTALL_IMAGE}; `installed` is that image; the final stage copies
# the package from `installed` into the variant named by VARIANT_IMAGE. One
# install serves every variant of a build, it always uses the apt npm (some
# variants put /opt/node first on PATH), and a Pi bump rebuilds the install
# image and the final-stage layers, never a variant layer.
# BASE_TAG is the one tag of all three images (common, install, variant). The
# VARIANT_IMAGE default only lets the file build without build.sh; the result
# then carries the harness on agent-env-common, with no variant.
ARG BASE_TAG=latest
ARG VARIANT_IMAGE=agent-env-common
ARG INSTALL_IMAGE=pi-env-install

FROM agent-env-common:${BASE_TAG} AS install

# The pin is a Dockerfile ARG rather than a compose anchor because build.sh
# builds this file with plain docker build, not compose (as SERENA_VERSION in
# Dockerfile.base). The hook behaviour in container.sh depends on Pi 1.12.0
# documentation, so the version is bumped deliberately.
ARG PI_VERSION=1.12.0

USER root
# --ignore-scripts: the install runs as root over the whole dependency tree, so
# no dependency lifecycle script may run at build time; Pi ships plain JS and
# `pi --version` in the final stage proves the CLI works without them. The apt
# Node (22.x) meets Pi's minimum; variants that put /opt/node first on PATH run
# Pi on Node 24.
# The target of the link npm creates is recorded next to the package: the
# final stage creates the link itself.
RUN npm install -g --ignore-scripts "@earendil-works/pi-coding-agent@${PI_VERSION}" && \
    rm -rf /root/.npm && \
    readlink /usr/local/bin/pi > /usr/local/lib/node_modules/@earendil-works/.claude-env-bin-link

# The final stage copies from the tagged image of the install stage, not from
# the stage itself: build.sh builds pi-env-install:<tag> first (--target
# install). With a stage reference a rebuilt install stage would not reach the
# final images, because their cached layers match on the unchanged build
# definition; an image reference changes with the image.
FROM ${INSTALL_IMAGE}:${BASE_TAG} AS installed

FROM ${VARIANT_IMAGE}:${BASE_TAG}

# Every variant image ends as USER codeuser.
USER root

COPY --from=installed /usr/local/lib/node_modules/@earendil-works /usr/local/lib/node_modules/@earendil-works

# The CLI link is created here and never copied: COPY --from turns a link
# given as its source into a regular file, and the script would then run from
# /usr/local/bin and miss its package.
RUN ln -s "$(cat /usr/local/lib/node_modules/@earendil-works/.claude-env-bin-link)" /usr/local/bin/pi

# Plain COPY, no --chown: the staged hook file and providers stay root-owned,
# so a UID remap at launch does not copy them.
# harness.sh is the hook file init-workspace.sh and mcp-reregister source; the
# Serena context file is what harness_serena_context points at.
COPY harness/pi/container.sh /usr/local/share/claude-env/harness.sh
COPY harness/pi/serena-context.yml /usr/local/share/claude-env/harness-serena-context.yml

# One file per model provider; init-workspace.sh sources the one named by
# CLAUDE_ENV_PROVIDER.
COPY harness/pi/providers/ /usr/local/share/claude-env/providers/

# Contract version between launch.sh and the provider files in this image;
# launch.sh refuses an image whose value differs from its PROVIDER_API.
LABEL claude-env.provider-api=1

# HARNESS names the harness (image prefix, state folder .<HARNESS>project);
# HARNESS_CMD is the binary variant HEALTHCHECKs run with --version.
# PI_OFFLINE is unset in the image and set per launch by the gateway provider:
# openrouter needs the model-catalogue refresh that PI_OFFLINE would stop.
# CLAUDE_ENV_DEFAULT_PROVIDER serves containers started without launch.sh and
# equals harness_host_default_provider in host.sh.
ENV HARNESS=pi HARNESS_CMD=pi PI_SKIP_VERSION_CHECK=1 CLAUDE_ENV_DEFAULT_PROVIDER=openrouter

# The version check runs before the cleanup because a first run may create
# ~/.pi; the image must not ship it (the launch mount supplies it). Pi also
# leaves a Node compile cache in /tmp; what this run wrote there is removed so
# the image does not carry codeuser-owned files a UID remap would chown. Only
# codeuser's entries: a variant that ran Node as root at build time (x86, 68k,
# android) ships a root-owned cache directory codeuser cannot remove.
USER codeuser
RUN $HARNESS_CMD --version && rm -rf /home/codeuser/.pi && \
    if [ -d /tmp/node-compile-cache ]; then find /tmp/node-compile-cache -user codeuser -delete; fi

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
