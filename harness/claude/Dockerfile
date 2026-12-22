# harness/claude/Dockerfile -- Claude Code on top of agent-env-common.
# Builds claude-env-base:<tag>; Dockerfile.<variant> images FROM it. Built by
# build.sh with plain docker build and the repository root as context, so
# version pins would be Dockerfile ARGs (the claude installer is unpinned).
ARG BASE_TAG=latest
FROM agent-env-common:${BASE_TAG}

USER codeuser
WORKDIR /home/codeuser

# The installer runs the claude binary, which leaves a socket under
# /tmp/cc-socks. It is removed in this same RUN: a later layer cannot delete
# the stale socket on fuse-overlayfs (ENXIO), and the UID remap at launch would
# otherwise meet a file it cannot re-own.
RUN curl -fsSL https://claude.ai/install.sh | bash && rm -rf /tmp/cc-socks
ENV DISABLE_AUTOUPDATER=1

USER root

# Managed settings: Claude Code reads /etc/claude-code/managed-settings.json
# on every startup (built-in Linux path, nothing to enable). It outranks the
# user settings.json in the bind-mounted ~/.claude, so these defaults hold
# regardless of what the persisted config or /config toggles contain.
COPY harness/claude/managed-settings.json /etc/claude-code/managed-settings.json
RUN chmod 644 /etc/claude-code/managed-settings.json

COPY --chown=codeuser:codeuser harness/claude/.bash_aliases /home/codeuser/.bash_aliases

# Plain COPY, no --chown: the staged hook file and providers stay root-owned,
# so a UID remap at launch does not copy them.
# harness.sh is the hook file init-workspace.sh and mcp-reregister source.
COPY harness/claude/container.sh /usr/local/share/claude-env/harness.sh

# One file per model provider; init-workspace.sh sources the one named by
# CLAUDE_ENV_PROVIDER.
COPY harness/claude/providers/ /usr/local/share/claude-env/providers/

# Contract version between launch.sh and the provider files in this image;
# launch.sh refuses an image whose value differs from its PROVIDER_API.
LABEL claude-env.provider-api=1

# HARNESS names the harness (image prefix, state folder .<HARNESS>project);
# HARNESS_CMD is the binary variant HEALTHCHECKs run with --version.
# CLAUDE_ENV_DEFAULT_PROVIDER serves containers started without launch.sh and
# equals harness_host_default_provider in host.sh.
ENV HARNESS=claude HARNESS_CMD=claude CLAUDE_ENV_DEFAULT_PROVIDER=anthropic

# The version check runs before the cleanup because a first run may create
# ~/.claude; the image must ship neither it nor ~/.claude.json, which the
# launch mounts supply.
# A socket directory the version run itself creates under /tmp/cc-socks is
# removed here for the same reason as after the install.
USER codeuser
RUN $HARNESS_CMD --version && rm -rf /home/codeuser/.claude /home/codeuser/.claude.json /tmp/cc-socks

# Root-owned and world-readable: DISABLE_AUTOUPDATER=1 means nothing writes
# here at runtime, and the 312 MB binary would otherwise dominate the copy a
# UID remap makes.
USER root
RUN chown -R root:root /home/codeuser/.local/share/claude && \
    chmod -R a+rX /home/codeuser/.local/share/claude

# Environment entrypoint.sh exports in root mode only (rootless daemon), where
# the session runs as container root.
COPY harness/claude/root-mode.env /usr/local/share/claude-env/root-mode.env

# trafilatura default user agent: current Chrome major, looked up at build time
# and written into the installed package (one line of downloads.py plus the
# USER_AGENTS option in settings.cfg; see the script header for why the config
# file alone is not enough). TRAFILATURA_UA_REFRESH is a cache-buster (build.sh
# passes the epoch) so this layer re-runs on every build; it sits last so only
# this cheap layer re-runs. TRAFILATURA_UA_PATCH=skip builds without the
# patch if upstream changes the line before this script is updated.
ARG TRAFILATURA_UA_REFRESH=0
ARG TRAFILATURA_UA_PATCH=
USER root
RUN TRAFILATURA_UA_PATCH="${TRAFILATURA_UA_PATCH}" /usr/local/bin/trafilatura-ua.sh /opt/cli-tools/.venv/bin/python
USER codeuser
WORKDIR /workspace

