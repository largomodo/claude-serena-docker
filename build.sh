#!/usr/bin/env bash
# Three-phase build: (1) docker build Dockerfile.base -> agent-env-common:<tag>
# (no harness), (2) docker build harness/<name>/Dockerfile -> <name>-env-base:<tag>,
# then (3) docker compose build variant images (FROM <name>-env-base).
#
# Usage:
#   ./build.sh [--harness <name>]                 -- build common, harness base, then all variants
#   ./build.sh [--harness <name>] <tag>           -- same, with that tag
#   ./build.sh [--harness <name>] <tag> <variant> -- same, for the named variant service only
#
# A single positional is the tag, not a variant: ./build.sh java builds every
# variant with tag java; ./build.sh latest java builds the java variant.
# On macOS only the variants of darwin-variants.sh build.
#
# --harness defaults to claude, which produces the claude-env-* image names.
# The available harnesses are the directories under harness/ that hold a
# Dockerfile (printed by -h). Only --harness is an option: the positionals keep
# their order and -h/--help prints usage.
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

# Usage text is hand-kept in four places (build.sh, launch.sh header and
# usage(), README.md, CLAUDE.md); the harness list is generated, not copied.
usage() {
    local d names=""
    for d in harness/*/Dockerfile; do
        [ -f "$d" ] || continue
        d="${d#harness/}"
        names="$names ${d%/Dockerfile}"
    done
    echo "Usage: ./build.sh [--harness <name>] [tag] [variant]" >&2
    echo "  --harness: One of:${names:- (none found)} (default: claude)" >&2
    echo "  A single positional is the tag: ./build.sh java builds every variant with tag java; use ./build.sh latest java for the java variant." >&2
    if [ "$HOST_OS" = Darwin ]; then
        echo "  On macOS only these variants build: $(darwin_variants)" >&2
    fi
    exit 1
}

TAG="latest"
HARNESS="claude"
HARNESS_SEEN=false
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
# (Homebrew's, for Colima) fails midway otherwise, after the base images built.
if ! docker compose version >/dev/null 2>&1; then
    echo "Error: 'docker compose' is not available; install the compose plugin (on macOS: install the docker CLI with the compose and buildx plugins)" >&2
    exit 1
fi
if ! docker buildx version >/dev/null 2>&1; then
    echo "Error: 'docker buildx' is not available; install the buildx plugin (on macOS: install the docker CLI with the compose and buildx plugins)" >&2
    exit 1
fi

COMMON_IMAGE="agent-env-common"
HARNESS_BASE_IMAGE="${HARNESS}-env-base"

# The image's codeuser gets the builder's IDs, so the builder needs no remap at
# launch. 0 is replaced: a root-owned codeuser would defeat the entrypoint's
# remap and root-mode decisions (a root builder gets the stock 1000).
USER_UID=$(id -u)
USER_GID=$(id -g)
if [ "$USER_UID" -eq 0 ]; then
    USER_UID=1000
fi
if [ "$USER_GID" -eq 0 ]; then
    USER_GID=1000
fi

echo "Building common image: ${COMMON_IMAGE}:${TAG}"
docker build \
    -f Dockerfile.base \
    --build-arg USER_UID="$USER_UID" \
    --build-arg USER_GID="$USER_GID" \
    -t "${COMMON_IMAGE}:${TAG}" .

echo "Building harness base image: ${HARNESS_BASE_IMAGE}:${TAG}"
docker build \
    -f "harness/${HARNESS}/Dockerfile" \
    --build-arg BASE_TAG="$TAG" \
    --build-arg TRAFILATURA_UA_REFRESH="$(date +%s)" \
    --build-arg TRAFILATURA_UA_PATCH="${TRAFILATURA_UA_PATCH:-}" \
    -t "${HARNESS_BASE_IMAGE}:${TAG}" .

echo "Base build completed: ${HARNESS_BASE_IMAGE}:${TAG}"

if [ -f docker-compose.yml ]; then
    # docker-compose.yml interpolates ${BASE_TAG} and ${HARNESS} from the
    # environment into the build args and each service's image: name. A
    # --build-arg alone would set only the former, so variants would be built
    # FROM base:<tag> yet tagged :latest. HARNESS is exported unconditionally
    # with the validated value so a stray value in the caller's environment or
    # a .env file cannot tag one harness's images as another's.
    export HARNESS BASE_TAG="$TAG"
    if [ -n "$VARIANT_ARG" ]; then
        echo "Building variant: $VARIANT_ARG"
        docker compose build \
            --build-arg USER_UID="$USER_UID" \
            --build-arg USER_GID="$USER_GID" \
            "$VARIANT_ARG"
    # Without service names compose would also build the amd64-only variants,
    # which fail on arm64; on macOS the allowlist is passed explicitly.
    elif [ "$HOST_OS" = Darwin ]; then
        echo "Building the macOS variants: $(darwin_variants)"
        IFS=' ' read -r -a DARWIN_SERVICES <<<"$(darwin_variants)"
        docker compose build \
            --build-arg USER_UID="$USER_UID" \
            --build-arg USER_GID="$USER_GID" \
            "${DARWIN_SERVICES[@]}"
    else
        echo "Building all variants..."
        docker compose build \
            --build-arg USER_UID="$USER_UID" \
            --build-arg USER_GID="$USER_GID"
    fi
    echo "Variant build(s) completed."
fi
