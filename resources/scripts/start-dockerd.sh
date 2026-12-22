#!/bin/bash
set -e

# The runtime directory is /run/claude-env, not /run/user/<uid>: this script
# runs after claude-env-entrypoint's remap, so the UID is not the one the image
# was built with, and the baked ENV lines of image-dev and java-docker name the
# same path so docker exec and the HEALTHCHECK find the socket whatever the UID.
sudo mkdir -p /run/claude-env
sudo chown "$(id -u):$(id -g)" /run/claude-env
sudo chmod 0700 /run/claude-env
# 0700: the socket and dockerd.log in this directory belong to this user alone.
export XDG_RUNTIME_DIR=/run/claude-env
export DOCKER_HOST=unix:///run/claude-env/docker.sock

# The daemon inherits the container's terminal, and it logs every build step
# and container start; left on the tty that output interleaves with whatever
# runs in the foreground (the agent session or a shell). It goes to a file instead.
DOCKERD_LOG="${XDG_RUNTIME_DIR}/dockerd.log"

echo "Starting rootless Docker daemon (log: ${DOCKERD_LOG})..."
dockerd-rootless.sh --storage-driver fuse-overlayfs >"${DOCKERD_LOG}" 2>&1 &

for _ in $(seq 1 30); do
    if docker info >/dev/null 2>&1; then
        echo "Docker daemon ready."
        break
    fi
    sleep 1
done

if ! docker info >/dev/null 2>&1; then
    echo "Error: Docker daemon failed to start; last lines of ${DOCKERD_LOG}:"
    tail -n 40 "${DOCKERD_LOG}" || true
    exit 1
fi

# The backgrounded dockerd survives exec -- reparented to PID 1 (tini via --init).
# On container exit, tini sends SIGTERM for clean daemon shutdown.
exec /home/codeuser/init-workspace.sh "$@"
