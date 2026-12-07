# harness/pi/Dockerfile -- Pi coding agent on top of agent-env-common.
# Builds pi-env-base:<tag>; Dockerfile.<variant> images FROM it when built with
# ./build.sh --harness pi.
ARG BASE_TAG=latest
FROM agent-env-common:${BASE_TAG}

# The pin is a Dockerfile ARG rather than a compose anchor because build.sh
# builds this file with plain docker build, not compose (as SERENA_VERSION in
# Dockerfile.base). The hook behaviour in container.sh depends on Pi 1.8.0
# documentation, so the version is bumped deliberately.
ARG PI_VERSION=1.8.0

USER root
# --ignore-scripts: the install runs as root over the whole dependency tree, so
# no dependency lifecycle script may run at build time; Pi ships plain JS and
# `pi --version` below proves the CLI works without them. The apt Node (22.x)
# meets Pi's minimum; variants that put /opt/node first on PATH run Pi on Node 24.
RUN npm install -g --ignore-scripts "@earendil-works/pi-coding-agent@${PI_VERSION}" && \
    rm -rf /root/.npm

# harness.sh is the hook file init-workspace.sh and mcp-reregister source; the
# Serena context file is what harness_serena_context points at.
COPY --chown=codeuser:codeuser harness/pi/container.sh /usr/local/share/claude-env/harness.sh
COPY --chown=codeuser:codeuser harness/pi/serena-context.yml /usr/local/share/claude-env/harness-serena-context.yml

# HARNESS names the harness (image prefix, state folder .<HARNESS>project);
# HARNESS_CMD is the binary variant HEALTHCHECKs run with --version.
# PI_OFFLINE stays unset: it would also stop the model-catalogue refresh that
# OpenRouter use depends on.
ENV HARNESS=pi HARNESS_CMD=pi PI_SKIP_VERSION_CHECK=1

# The version check runs before the cleanup because a first run may create
# ~/.pi; the image must not ship it (the launch mount supplies it).
USER codeuser
RUN $HARNESS_CMD --version && rm -rf /home/codeuser/.pi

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
