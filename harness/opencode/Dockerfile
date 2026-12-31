# harness/opencode/Dockerfile -- OpenCode coding agent as the top layers of a
# variant image. Builds opencode-env-<variant>:<tag> FROM
# agent-env-<variant>:<tag> when built with ./build.sh --harness opencode.
#
# Three stages: `install` downloads and verifies the release once on
# agent-env-common and is built on its own as ${INSTALL_IMAGE}; `installed` is
# that image; the final stage copies the binary from `installed` into the
# variant named by VARIANT_IMAGE. One download serves every variant of a build,
# and an OpenCode bump rebuilds the install image and the final-stage layers,
# never a variant layer.
# BASE_TAG is the one tag of all three images (common, install, variant). The
# VARIANT_IMAGE default only lets the file build without build.sh; the result
# then carries the harness on agent-env-common, with no variant.
ARG BASE_TAG=latest
ARG VARIANT_IMAGE=agent-env-common
ARG INSTALL_IMAGE=opencode-env-install

FROM agent-env-common:${BASE_TAG} AS install

# The pins are Dockerfile ARGs rather than compose anchors because build.sh
# builds this file with plain docker build, not compose (as PI_VERSION in
# harness/pi/Dockerfile). The hashes come from the release's SHA256SUMS; the
# hook behaviour in container.sh depends on OpenCode 2.6.7 behaviour, so the
# version is bumped deliberately together with both hashes.
ARG OPENCODE_VERSION=2.6.7
ARG OPENCODE_SHA256_AMD64=528ca8f31e1260ac12e3a1898227637fec5254fd0286f0b56dbe740b8ba87217
ARG OPENCODE_SHA256_ARM64=0dfa90d9c80b232d017b6d14432306e47ed491eb9e99efdf2a8c2b4e261ee184

USER root
# The release tarball holds one self-contained binary and no install scripts, so
# nothing runs as root at build time beyond extraction. The member is the
# top-level file `opencode`.
RUN set -eu; \
    case "$(dpkg --print-architecture)" in \
        amd64) arch=x64; sha="${OPENCODE_SHA256_AMD64}" ;; \
        arm64) arch=arm64; sha="${OPENCODE_SHA256_ARM64}" ;; \
        *) echo "Error: no OpenCode release for architecture $(dpkg --print-architecture)" >&2; exit 1 ;; \
    esac; \
    tmp=$(mktemp -d); \
    curl -fsSL -o "$tmp/opencode.tar.gz" "https://github.com/anomalyco/opencode/releases/download/v${OPENCODE_VERSION}/opencode-linux-${arch}.tar.gz"; \
    echo "${sha}  $tmp/opencode.tar.gz" | sha256sum -c -; \
    tar -xzf "$tmp/opencode.tar.gz" --no-same-owner -C "$tmp"; \
    install -m 0755 "$tmp/opencode" /usr/local/bin/opencode; \
    rm -rf "$tmp"

# The final stage copies from the tagged image of the install stage, not from
# the stage itself: build.sh builds opencode-env-install:<tag> first (--target
# install). With a stage reference a rebuilt install stage would not reach the
# final images, because their cached layers match on the unchanged build
# definition; an image reference changes with the image.
FROM ${INSTALL_IMAGE}:${BASE_TAG} AS installed

FROM ${VARIANT_IMAGE}:${BASE_TAG}

# Every variant image ends as USER codeuser.
USER root

# A regular file, root-owned and 0755 as the install stage left it.
COPY --from=installed /usr/local/bin/opencode /usr/local/bin/opencode

# /etc/opencode holds the image-owned system configuration init-workspace.sh
# rewrites on every launch. The three mount targets are created here, and
# their parents are chowned non-recursively so Docker does not create
# root-owned mount-target parents (pattern of Dockerfile.java-docker). A
# recursive chown would copy every tree a variant put under ~/.local or
# ~/.config into this layer, and re-own any root-owned tree among them.
RUN mkdir -p /etc/opencode /home/codeuser/.config/opencode /home/codeuser/.local/share/opencode /home/codeuser/.local/state/opencode && \
    chown codeuser:codeuser /etc/opencode /home/codeuser/.config /home/codeuser/.config/opencode \
        /home/codeuser/.local /home/codeuser/.local/share /home/codeuser/.local/share/opencode \
        /home/codeuser/.local/state /home/codeuser/.local/state/opencode

# Plain COPY, no --chown: the staged hook file and providers stay root-owned,
# so a UID remap at launch does not copy them.
# harness.sh is the hook file init-workspace.sh and mcp-reregister source; the
# Serena context file is what harness_serena_context points at. It is the
# harness-neutral file shared with the pi harness.
COPY harness/opencode/container.sh /usr/local/share/claude-env/harness.sh
COPY harness/pi/serena-context.yml /usr/local/share/claude-env/harness-serena-context.yml

# One file per model provider; init-workspace.sh sources the one named by
# CLAUDE_ENV_PROVIDER.
COPY harness/opencode/providers/ /usr/local/share/claude-env/providers/

# Contract version between launch.sh and the provider files in this image;
# launch.sh refuses an image whose value differs from its PROVIDER_API.
LABEL claude-env.provider-api=1

# HARNESS names the harness (image prefix, state folder .<HARNESS>project);
# HARNESS_CMD is the binary variant HEALTHCHECKs run with --version.
# CLAUDE_ENV_DEFAULT_PROVIDER serves containers started without launch.sh and
# equals harness_host_default_provider in host.sh.
# CLAUDE_ENV_OPENCODE_SYSTEM_CONFIG is the file container.sh edits.
ENV HARNESS=opencode HARNESS_CMD=opencode CLAUDE_ENV_DEFAULT_PROVIDER=openrouter OPENCODE_DISABLE_AUTOUPDATE=1 CLAUDE_ENV_OPENCODE_SYSTEM_CONFIG=/etc/opencode/opencode.json

# The version check runs before the cleanup because it creates files under the
# mount targets and ~/.cache/opencode; the image must ship none of them (the
# launch mounts supply the three targets, and only their contents are removed).
USER codeuser
RUN $HARNESS_CMD --version && \
    rm -rf /home/codeuser/.cache/opencode && \
    find /home/codeuser/.config/opencode /home/codeuser/.local/share/opencode /home/codeuser/.local/state/opencode -mindepth 1 -delete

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
