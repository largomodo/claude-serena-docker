#!/bin/bash
# Three-phase build: (1) docker build Dockerfile.base -> agent-env-common:<tag>
# (no harness), (2) docker build harness/<name>/Dockerfile -> <name>-env-base:<tag>,
# then (3) docker compose build variant images (FROM <name>-env-base).
#
# Usage:
#   ./build.sh [--harness <name>]                 -- build common, harness base, then all variants
#   ./build.sh [--harness <name>] <tag>           -- same, with that tag
#   ./build.sh [--harness <name>] <tag> <variant> -- same, for the named variant service only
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

COMMON_IMAGE="agent-env-common"
HARNESS_BASE_IMAGE="${HARNESS}-env-base"

USER_UID=$(id -u)
USER_GID=$(id -g)

echo "Building common image: ${COMMON_IMAGE}:${TAG}"
docker build \
    -f Dockerfile.base \
    --build-arg USER_UID=$USER_UID \
    --build-arg USER_GID=$USER_GID \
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
            --build-arg USER_UID=$USER_UID \
            --build-arg USER_GID=$USER_GID \
            "$VARIANT_ARG"
    else
        echo "Building all variants..."
        docker compose build \
            --build-arg USER_UID=$USER_UID \
            --build-arg USER_GID=$USER_GID
    fi
    echo "Variant build(s) completed."
fi
