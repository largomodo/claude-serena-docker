#!/bin/bash
# Node.js install shared by Dockerfile.x86, Dockerfile.68k and
# Dockerfile.android (pin: REA_NODE_VERSION in the x-rea-toolchain anchor of
# docker-compose.yml) and by Dockerfile.java-angular (pin: NODE_VERSION in its
# service args), for amd64 (linux-x64) and arm64 (linux-arm64) as reported by
# dpkg. The base image's apt Node is older than the engine range of
# REA and of the Angular CLI, so these images carry their own Node at
# /opt/node. The two pins are separate because they track different ranges
# (REA's engines.node, Angular's supported Node versions).
# A RUN process cannot change image ENV, so the calling Dockerfile prepends
# /opt/node/bin to PATH itself after the call and before any npm install that
# must run on this Node (install-rea.sh, the Angular CLI).
#
# SHASUMS256.txt lists every asset of the release; grep isolates the line for
# this exact tarball so the check cannot pass against another asset, and an
# empty match fails sha256sum -c. The file comes from the same origin as the
# tarball, so it guards against corruption and truncation, not against a
# compromised nodejs.org.
#
# Usage: install-node.sh <node_version>
#   e.g. install-node.sh 24.23.0
set -eux

if [ $# -ne 1 ] || [ -z "$1" ]; then
    echo "Usage: $0 <node_version>" >&2
    exit 2
fi

NODE_VERSION="$1"
# dpkg names the architecture the image is built for, which is what the
# download has to match; uname would report the build host's.
DPKG_ARCH=$(dpkg --print-architecture)
case "${DPKG_ARCH}" in
    amd64) NODE_ARCH=linux-x64 ;;
    arm64) NODE_ARCH=linux-arm64 ;;
    *)
        echo "Error: no Node.js build mapped for architecture ${DPKG_ARCH}" >&2
        exit 2
        ;;
esac
NODE_DIST="node-v${NODE_VERSION}-${NODE_ARCH}"
NODE_BASE_URL="https://nodejs.org/dist/v${NODE_VERSION}"

cd /tmp
curl -fsSL --retry 3 -o SHASUMS256.txt "${NODE_BASE_URL}/SHASUMS256.txt"
curl -fsSL --retry 3 -o "${NODE_DIST}.tar.gz" "${NODE_BASE_URL}/${NODE_DIST}.tar.gz"
grep " ${NODE_DIST}.tar.gz$" SHASUMS256.txt | sha256sum -c -
mkdir -p /opt/node
tar -xzf "${NODE_DIST}.tar.gz" -C /opt/node --strip-components=1 --no-same-owner
rm "${NODE_DIST}.tar.gz" SHASUMS256.txt

test "$(/opt/node/bin/node --version)" = "v${NODE_VERSION}"
