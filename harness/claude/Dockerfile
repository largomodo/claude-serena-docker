# harness/claude/Dockerfile -- Claude Code as the top layers of a variant image.
# Builds claude-env-<variant>:<tag> FROM agent-env-<variant>:<tag>. Built by
# build.sh with plain docker build and the repository root as context, so
# version pins would be Dockerfile ARGs (the claude installer is unpinned).
#
# Three stages: `install` runs the installer once on agent-env-common and is
# built on its own as ${INSTALL_IMAGE}; `installed` is that image; the final
# stage copies from `installed` into the variant named by VARIANT_IMAGE. One
# install serves every variant of a build, and a harness update rebuilds the
# install image and the final-stage layers, never a variant layer.
# BASE_TAG is the one tag of all three images (common, install, variant). The
# VARIANT_IMAGE default only lets the file build without build.sh; the result
# then carries the harness on agent-env-common, with no variant.
ARG BASE_TAG=latest
ARG VARIANT_IMAGE=agent-env-common
ARG INSTALL_IMAGE=claude-env-install

FROM agent-env-common:${BASE_TAG} AS install

USER codeuser
WORKDIR /home/codeuser

# The installer is unpinned and this RUN is constant, so it is served from the
# build cache until agent-env-common changes; ./build.sh --refresh-harness
# re-runs it.
# The installer runs the claude binary, which leaves a socket under
# /tmp/cc-socks; it is removed in this same RUN (a later layer cannot delete
# the stale socket on fuse-overlayfs: ENXIO).
# Root-owned and world-readable: DISABLE_AUTOUPDATER=1 means nothing writes
# here at runtime, and the 312 MB binary would otherwise dominate the copy a
# UID remap makes. The ownership is set here, in the layer that creates the
# files: COPY --from keeps it, and a chown in a later layer or in the final
# stage would store the binary a second time.
RUN curl -fsSL https://claude.ai/install.sh | bash && rm -rf /tmp/cc-socks && \
    sudo chown -R root:root /home/codeuser/.local/share/claude && \
    sudo chmod -R a+rX /home/codeuser/.local/share/claude

# The final stage copies from the tagged image of the install stage, not from
# the stage itself: build.sh builds claude-env-install:<tag> first (--target
# install). With a stage reference a re-run installer would not reach the
# final images, because their cached layers match on the unchanged build
# definition; an image reference changes with the image.
FROM ${INSTALL_IMAGE}:${BASE_TAG} AS installed

FROM ${VARIANT_IMAGE}:${BASE_TAG}

# Every variant image ends as USER codeuser.
USER root

# The parents of the copied tree and of the CLI link belong to codeuser, as
# the installer leaves them; a variant may have created some of them already
# (image-dev, java-docker, kicad). COPY --from would create missing ones
# root-owned, and Claude Code writes under ~/.local/state at runtime.
# Non-recursive: a recursive chown would re-own trees a variant put there.
RUN mkdir -p /home/codeuser/.local/bin /home/codeuser/.local/share /home/codeuser/.local/state && \
    chown codeuser:codeuser /home/codeuser/.local /home/codeuser/.local/bin \
        /home/codeuser/.local/share /home/codeuser/.local/state

COPY --from=installed /home/codeuser/.local/share/claude /home/codeuser/.local/share/claude

# The CLI link is created here and never copied: COPY --from turns a link
# given as its source into a regular file, which would be a second copy of the
# binary. The installer names the binary after its version, so the target is
# looked up; exactly one version must be present.
RUN set -eu; \
    set -- /home/codeuser/.local/share/claude/versions/*; \
    if [ "$#" -ne 1 ] || [ ! -f "$1" ] || [ ! -x "$1" ]; then \
        echo "Error: expected exactly one Claude Code binary under ~/.local/share/claude/versions, found: $*" >&2; exit 1; \
    fi; \
    ln -s "$1" /home/codeuser/.local/bin/claude; \
    chown -h codeuser:codeuser /home/codeuser/.local/bin/claude
ENV DISABLE_AUTOUPDATER=1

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

# Environment entrypoint.sh exports in root mode only (rootless daemon), where
# the session runs as container root.
COPY harness/claude/root-mode.env /usr/local/share/claude-env/root-mode.env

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
# launch mounts supply. The socket directory the run creates under
# /tmp/cc-socks is removed in this same RUN (see the install stage).
USER codeuser
RUN $HARNESS_CMD --version && rm -rf /home/codeuser/.claude /home/codeuser/.claude.json /tmp/cc-socks

# trafilatura default user agent: current Chrome major, looked up at build time
# and written into the installed package (one line of downloads.py plus the
# USER_AGENTS option in settings.cfg; see the script header for why the config
# file alone is not enough). TRAFILATURA_UA_REFRESH is a cache-buster: build.sh
# passes the year and month, so this layer re-runs once a month.
# TRAFILATURA_UA_PATCH=skip builds without the patch if upstream changes the
# line before this script is updated.
ARG TRAFILATURA_UA_REFRESH=0
ARG TRAFILATURA_UA_PATCH=
USER root
RUN TRAFILATURA_UA_PATCH="${TRAFILATURA_UA_PATCH}" /usr/local/bin/trafilatura-ua.sh /opt/cli-tools/.venv/bin/python
USER codeuser
WORKDIR /workspace
