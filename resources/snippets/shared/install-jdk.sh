#!/bin/bash
# Temurin JDK install shared by Dockerfile.java, java-docker, java-angular
# (versions from the x-java-toolchain anchor in docker-compose.yml) and by
# x86, snes, 68k, kicad and android (JDK 25 ARG defaults in each Dockerfile).
# The architecture comes from dpkg: amd64 maps to Temurin's x64 and arm64 to
# aarch64 (java, java-docker and java-angular build on Apple Silicon); x86,
# snes, 68k, kicad and android are amd64-only callers (Ghidra and device tools).
# The script owns the procedure; each caller owns its pins and passes them as
# arguments.
# Variants that run REA need the full JDK: REA compiles its Ghidra bridge
# with javac.
# Callers run it as `bash install-jdk.sh ...`, so the build depends neither on
# the file mode COPY preserves nor on a chmod layer. A RUN process cannot
# change image ENV, so each Dockerfile sets JAVA_HOME and PATH itself after
# the call.
# The same applies to install-jdtls.sh and install-lombok.sh.
#
# Usage: install-jdk.sh <java_lang_version> <adoptium_version> <adoptium_build>
#   e.g. install-jdk.sh 25 25.0.5.1 2
set -eux

if [ $# -ne 3 ] || [ -z "$1" ] || [ -z "$2" ] || [ -z "$3" ]; then
    echo "Usage: $0 <java_lang_version> <adoptium_version> <adoptium_build>" >&2
    exit 2
fi

JAVA_LANG_VERSION="$1"
ADOPTIUM_VERSION="$2"
ADOPTIUM_BUILD="$3"
TARGET_DIR=/opt/java/openjdk

# The checksum comes from the per-asset sidecar below, so no digest is pinned
# per architecture.
# dpkg names the architecture the image is built for, which is what the
# download has to match; uname would report the build host's.
DPKG_ARCH=$(dpkg --print-architecture)
case "${DPKG_ARCH}" in
    amd64) JDK_ARCH=x64 ;;
    arm64) JDK_ARCH=aarch64 ;;
    *)
        echo "Error: no Temurin build mapped for architecture ${DPKG_ARCH}" >&2
        exit 2
        ;;
esac

JDK_BASE_URL="https://github.com/adoptium/temurin${JAVA_LANG_VERSION}-binaries/releases/download/jdk-${ADOPTIUM_VERSION}%2B${ADOPTIUM_BUILD}"
JDK_ASSET="OpenJDK${JAVA_LANG_VERSION}U-jdk_${JDK_ARCH}_linux_hotspot_${ADOPTIUM_VERSION}_${ADOPTIUM_BUILD}.tar.gz"
JDK_URL="${JDK_BASE_URL}/${JDK_ASSET}"
JDK_CHECKSUM_URL="${JDK_URL}.sha256.txt"

# The publisher's sidecar names the original asset; rewrite it to the local
# file name so sha256sum -c finds the download.
curl -L -o openjdk.tar.gz.sha256.txt "${JDK_CHECKSUM_URL}"
sed -i 's/OpenJDK.*\.tar\.gz/openjdk.tar.gz/' openjdk.tar.gz.sha256.txt
curl -L -o openjdk.tar.gz "${JDK_URL}"
sha256sum -c openjdk.tar.gz.sha256.txt
mkdir -p "${TARGET_DIR}"
# --strip-components=1 drops the archive's versioned top directory so the JDK
# lands directly in TARGET_DIR (the path JAVA_HOME names).
tar -zxvf openjdk.tar.gz -C "${TARGET_DIR}" --strip-components=1
rm openjdk.tar.gz openjdk.tar.gz.sha256.txt

# Class-data-sharing archive for faster JVM start; a failed dump is harmless.
# The dump runs in the same layer as the download: it changes only when the
# JDK does, so a separate layer would never be reused independently. The
# cost is a re-download when only this step is edited.
"${TARGET_DIR}/bin/java" -Xshare:dump 2>/dev/null || true
