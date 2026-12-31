#!/usr/bin/env bash
# Three-step build: (1) docker build Dockerfile.base -> agent-env-common:<tag>
# (no harness), (2) docker compose build -> agent-env-<variant>:<tag> (variant
# toolchain, no harness), (3) docker build harness/<name>/Dockerfile: once for
# the install image <name>-env-install:<tag>, then once per variant ->
# <name>-env-<variant>:<tag> (the harness copied on as the top layers).
# The variant layers of step 2 are shared by every harness built on them.
#
# Usage:
#   ./build.sh [--harness <name>]                 -- build common, then all variants, then the harness on each
#   ./build.sh [--harness <name>] <tag>           -- same, with that tag
#   ./build.sh [--harness <name>] <tag> <variant> -- same, for the named variant only
#   --refresh          rebuild the common image, the variants and the harness
#                      install without the build cache and pull the Ubuntu base
#                      image (the harness layers follow): picks up apt and
#                      base-image updates
#   --refresh-harness  re-run only the harness install (updates the unpinned
#                      Claude Code without rebuilding the variants)
#
# A single positional is the tag, not a variant: ./build.sh java builds every
# variant with tag java; ./build.sh latest java builds the java variant.
# On macOS only the variants of darwin-variants.sh build.
#
# --harness defaults to claude, which produces the claude-env-* image names.
# The available harnesses are the directories under harness/ that hold a
# Dockerfile (printed by -h). The options may sit in any position: the
# positionals keep their order and -h/--help prints usage.
#
# Without a switch every step is served from the build cache when its inputs
# are unchanged (the user-agent step re-runs once a month); unpinned packages (apt, the Claude Code installer) are then
# not refreshed. --refresh with a single variant still rebuilds
# agent-env-common, which invalidates the cached layers of every other variant.
#
# This comment carries no variant count: a hardcoded number here is a
# second enumeration that nothing checks, so it goes stale the moment a
# variant is added or removed. docker-compose.yml is the one place that
# actually enumerates variant services.
#
# TRAFILATURA_UA_PATCH=skip ./build.sh ...  -- build even if the trafilatura user-agent
# patch (resources/scripts/trafilatura-ua.sh) no longer matches upstream; see its fail message.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# shellcheck source=darwin-variants.sh
. "$SCRIPT_DIR/darwin-variants.sh"

HOST_OS=$(uname -s)

# Usage text is hand-kept in four places (the header above, usage() below,
# README.md, CLAUDE.md), and docs/building.md describes the switches; the
# harness list is generated, not copied.
usage() {
    local d names=""
    for d in harness/*/Dockerfile; do
        [ -f "$d" ] || continue
        d="${d#harness/}"
        names="$names ${d%/Dockerfile}"
    done
    echo "Usage: ./build.sh [--harness <name>] [--refresh] [--refresh-harness] [tag] [variant]" >&2
    echo "  --harness: One of:${names:- (none found)} (default: claude)" >&2
    echo "  --refresh: Rebuild the common image, the variants and the harness install without the build cache and pull the Ubuntu base image (apt and base-image updates)" >&2
    echo "  --refresh-harness: Re-run only the harness install (updates the unpinned Claude Code); variant layers stay cached" >&2
    echo "  A single positional is the tag: ./build.sh java builds every variant with tag java; use ./build.sh latest java for the java variant." >&2
    if [ "$HOST_OS" = Darwin ]; then
        echo "  On macOS only these variants build: $(darwin_variants)" >&2
    fi
    exit 1
}

TAG="latest"
HARNESS="claude"
HARNESS_SEEN=false
REFRESH=false
REFRESH_HARNESS=false
POSITIONALS=()
while [ $# -gt 0 ]; do
    case "$1" in
        --harness)
            if [ "$HARNESS_SEEN" = true ] || [ $# -lt 2 ]; then
                usage
            fi
            HARNESS="$2"
            HARNESS_SEEN=true
            shift 2
            ;;
        --harness=*)
            if [ "$HARNESS_SEEN" = true ]; then
                usage
            fi
            HARNESS="${1#--harness=}"
            HARNESS_SEEN=true
            shift
            ;;
        --refresh)
            REFRESH=true
            shift
            ;;
        --refresh-harness)
            REFRESH_HARNESS=true
            shift
            ;;
        -h|--help)
            usage
            ;;
        --)
            shift
            POSITIONALS+=("$@")
            break
            ;;
        -*)
            echo "Error: unknown option: $1" >&2
            usage
            ;;
        *)
            POSITIONALS+=("$1")
            shift
            ;;
    esac
done

if [ "${#POSITIONALS[@]}" -gt 2 ]; then
    usage
fi
if [ "${#POSITIONALS[@]}" -ge 1 ]; then
    TAG="${POSITIONALS[0]}"
fi
VARIANT_ARG=""
if [ "${#POSITIONALS[@]}" -ge 2 ]; then
    VARIANT_ARG="${POSITIONALS[1]}"
fi

# The name becomes an image prefix, a state-folder name and a path under
# harness/, so it is checked before any docker call.
if ! [[ "$HARNESS" =~ ^[a-z0-9][a-z0-9-]*$ ]] || [ ! -f "harness/$HARNESS/Dockerfile" ]; then
    echo "Error: unknown harness: $HARNESS" >&2
    usage
fi

# Every other variant is Linux- and amd64-only (Ghidra, device tools); refusing
# here keeps a macOS user from a long build that ends in an arm64 failure.
if [ "$HOST_OS" = Darwin ] && [ -n "$VARIANT_ARG" ] && ! darwin_variant_allowed "$VARIANT_ARG"; then
    echo "Error: variant '$VARIANT_ARG' does not build on macOS; supported: $(darwin_variants)" >&2
    exit 1
fi

# docker compose and buildx are plugins; a docker CLI installed without them
# (Homebrew's, for Colima) fails midway otherwise, after the common image built.
if ! docker compose version >/dev/null 2>&1; then
    echo "Error: 'docker compose' is not available; install the compose plugin (on macOS: install the docker CLI with the compose and buildx plugins)" >&2
    exit 1
fi
if ! docker buildx version >/dev/null 2>&1; then
    echo "Error: 'docker buildx' is not available; install the buildx plugin (on macOS: install the docker CLI with the compose and buildx plugins)" >&2
    exit 1
fi

COMMON_IMAGE="agent-env-common"
INSTALL_IMAGE="${HARNESS}-env-install"

# The image's codeuser gets the builder's IDs (Dockerfile.base creates the
# user), so the builder needs no remap at launch. 0 is replaced: a root-owned codeuser would defeat the entrypoint's
# remap and root-mode decisions (a root builder gets the stock 1000).
USER_UID=$(id -u)
USER_GID=$(id -g)
if [ "$USER_UID" -eq 0 ]; then
    USER_UID=1000
fi
if [ "$USER_GID" -eq 0 ]; then
    USER_GID=1000
fi

# Refresh flags per step. --pull goes on the common image only: the later steps
# build FROM images that exist only locally, and --pull on those fails with
# "pull access denied". The harness flag goes on the one install-image build,
# never on the per-variant builds: they copy from the install image, and their
# harness layers rebuild on their own once the files copied from that image,
# or the variant, change.
COMMON_FLAGS=()
VARIANT_FLAGS=()
INSTALL_FLAGS=()
if [ "$REFRESH" = true ]; then
    COMMON_FLAGS=(--no-cache --pull)
    VARIANT_FLAGS=(--no-cache)
    INSTALL_FLAGS=(--no-cache)
fi
if [ "$REFRESH_HARNESS" = true ]; then
    INSTALL_FLAGS=(--no-cache)
fi

# The variants to build, one per line. For "all" the list comes from
# docker-compose.yml, the one place that enumerates them (on macOS from
# darwin-variants.sh). The compose call is not part of a pipeline: without
# pipefail its exit status would be lost behind sort's, so a failing call would
# surface only as the "no variants" error below or, with partial output, as a
# silently shortened list. Sorted, because compose does not print the services
# in a stable order.
if [ -n "$VARIANT_ARG" ]; then
    VARIANTS="$VARIANT_ARG"
# Without the allowlist the amd64-only variants would be built too, and they
# fail on arm64.
elif [ "$HOST_OS" = Darwin ]; then
    VARIANTS=$(darwin_variants | tr ' ' '\n')
else
    VARIANTS=$(docker compose config --services) || {
        echo "Error: cannot read the variant list from docker-compose.yml" >&2
        exit 1
    }
    VARIANTS=$(printf '%s\n' "$VARIANTS" | sort)
fi
if [ -z "$VARIANTS" ]; then
    echo "Error: no variants in docker-compose.yml" >&2
    exit 1
fi
# Word splitting on purpose: variant names hold no whitespace.
# shellcheck disable=SC2206
VARIANT_LIST=($VARIANTS)

echo "Building common image: ${COMMON_IMAGE}:${TAG}"
docker build \
    -f Dockerfile.base \
    "${COMMON_FLAGS[@]}" \
    --build-arg USER_UID="$USER_UID" \
    --build-arg USER_GID="$USER_GID" \
    -t "${COMMON_IMAGE}:${TAG}" .

# docker-compose.yml interpolates ${BASE_TAG} from the environment into the
# build args and each service's image: name. A --build-arg alone would set only
# the former, so variants would be built FROM agent-env-common:<tag> yet tagged
# :latest.
export BASE_TAG="$TAG"
echo "Building variant image(s) without a harness: ${VARIANT_LIST[*]}"
docker compose build \
    "${VARIANT_FLAGS[@]}" \
    --build-arg USER_UID="$USER_UID" \
    --build-arg USER_GID="$USER_GID" \
    "${VARIANT_LIST[@]}"

# The install stage is built once, as an image of its own; every per-variant
# build below copies the harness from that image. It is an image rather than a
# cached stage so that a re-run installer (--refresh-harness) reaches the
# final images: they would otherwise be served from their cached layers.
echo "Building harness install image: ${INSTALL_IMAGE}:${TAG}"
docker build \
    -f "harness/${HARNESS}/Dockerfile" \
    --target install \
    "${INSTALL_FLAGS[@]}" \
    --build-arg BASE_TAG="$TAG" \
    -t "${INSTALL_IMAGE}:${TAG}" .

# TRAFILATURA_UA_REFRESH is a cache-buster for the user-agent lookup, the last
# step of each harness Dockerfile. It changes once a month (the value the step
# bakes, the Chrome major, changes about every four weeks); a value per build
# would rebuild that layer, and give every image a new ID, on every run.
UA_REFRESH=$(date +%Y-%m)
for VARIANT in "${VARIANT_LIST[@]}"; do
    echo "Building harness image: ${HARNESS}-env-${VARIANT}:${TAG}"
    docker build \
        -f "harness/${HARNESS}/Dockerfile" \
        --build-arg BASE_TAG="$TAG" \
        --build-arg VARIANT_IMAGE="agent-env-${VARIANT}" \
        --build-arg INSTALL_IMAGE="$INSTALL_IMAGE" \
        --build-arg TRAFILATURA_UA_REFRESH="$UA_REFRESH" \
        --build-arg TRAFILATURA_UA_PATCH="${TRAFILATURA_UA_PATCH:-}" \
        -t "${HARNESS}-env-${VARIANT}:${TAG}" .
done
echo "Build completed: ${HARNESS}-env-<variant>:${TAG} for ${VARIANT_LIST[*]}"
