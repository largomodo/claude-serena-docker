#!/bin/bash
# Ghidra install shared by Dockerfile.x86, Dockerfile.snes, Dockerfile.68k and
# Dockerfile.android (pins from the x-ghidra-toolchain anchor in
# docker-compose.yml). The script
# owns the download, checksum verification and layout; each caller passes its
# pins as arguments, same contract as install-jdk.sh. The NSA publishes no
# checksum sidecar for the release zip, so the digest is a pinned argument
# and an empty one fails here before any download.
# Callers run it as `bash install-ghidra.sh ...` (see install-jdk.sh for why).
# Result: /opt/ghidra root-owned and world-readable, analyzeHeadless on PATH.
# Nothing has to write there at runtime: Ghidra keeps its settings, caches and
# compiled scripts under the user's home and /var/tmp, projects live in
# /workspace, and the .sla.lock files it would create next to the precompiled
# language files are skipped without an error on a read-only tree (checked
# with analyzeHeadless and REA on 12.2). A codeuser-owned tree would be
# re-owned, and so copied (about 0.9 GB), by every UID remap at launch.
# Dockerfile.snes adds a codeuser-owned Ghidra/Scripts directory. A RUN
# process cannot change image ENV, so the caller sets GHIDRA_INSTALL_DIR
# itself (REA's Ghidra provider reads it; nothing else needs it).
# REA admits Ghidra 12.2 and later 12.x minors (its bridge does not compile
# on 12.1.x); a bump to another major needs a matching REA release.
#
# Usage: install-ghidra.sh <ghidra_version> <ghidra_date> <ghidra_sha256>
#   e.g. install-ghidra.sh 12.2 20261016 2c2cd776...
set -eux

if [ $# -ne 3 ] || [ -z "$1" ] || [ -z "$2" ] || [ -z "$3" ]; then
    echo "Usage: $0 <ghidra_version> <ghidra_date> <ghidra_sha256>" >&2
    echo "The Ghidra download is always checksum-verified; keep the pinned digest or pass the digest for the release you pin." >&2
    exit 2
fi

GHIDRA_VERSION="$1"
GHIDRA_DATE="$2"
GHIDRA_SHA256="$3"

GHIDRA_URL="https://github.com/NationalSecurityAgency/ghidra/releases/download/Ghidra_${GHIDRA_VERSION}_build/ghidra_${GHIDRA_VERSION}_PUBLIC_${GHIDRA_DATE}.zip"

curl -L -o /tmp/ghidra.zip "${GHIDRA_URL}"
echo "${GHIDRA_SHA256}  /tmp/ghidra.zip" | sha256sum -c -
unzip -q /tmp/ghidra.zip -d /opt
# The zip's versioned top directory is renamed to the fixed path every
# caller, tool sheet and GHIDRA_INSTALL_DIR names.
mv "/opt/ghidra_${GHIDRA_VERSION}_PUBLIC" /opt/ghidra
rm /tmp/ghidra.zip
ln -s /opt/ghidra/support/analyzeHeadless /usr/local/bin/analyzeHeadless
chown -R root:root /opt/ghidra
chmod -R a+rX,go-w /opt/ghidra
