#!/bin/bash
set -e

sudo mkdir -p /run/user/$(id -u)
sudo chown $(id -u):$(id -g) /run/user/$(id -u)
export XDG_RUNTIME_DIR=/run/user/$(id -u)

# The daemon inherits the container's terminal, and it logs every build step
# and container start; left on the tty that output interleaves with whatever
# runs in the foreground (the agent session or a shell). It goes to a file instead.
DOCKERD_LOG="${XDG_RUNTIME_DIR}/dockerd.log"

echo "Starting rootless Docker daemon (log: ${DOCKERD_LOG})..."
dockerd-rootless.sh --storage-driver fuse-overlayfs >"${DOCKERD_LOG}" 2>&1 &

for i in $(seq 1 30); do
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
