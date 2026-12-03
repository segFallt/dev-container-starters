#!/usr/bin/env bash
# Starts the rootless Docker daemon as the dev container user, then runs the container's
# command. Runs as the image's ENTRYPOINT. A Docker failure never makes it exit non-zero,
# so the dev container still starts and the user can read the log.
set -euo pipefail

runtime_dir=/home/vscode/.docker-run
log_file=/tmp/dockerd-rootless.log
socket="${runtime_dir}/docker.sock"
wait_seconds=30

# The container's filesystem survives a stop and start, so a previous run's files are still here.
# Empty the runtime directory, as a reboot does on a normal host (it is a tmpfs there). A stale
# containerd.pid is the dangerous one: if another process now has that PID, dockerd waits for it.
mkdir -p "${runtime_dir}"
chmod 0700 "${runtime_dir}"
find "${runtime_dir}" -mindepth 1 -maxdepth 1 -exec rm -rf {} +

# dockerd-rootless.sh uses the first rootlesskit on PATH, and only /usr/bin/rootlesskit
# (Docker's package) works on Ubuntu 24.04+ hosts, so /usr/bin comes first.
XDG_RUNTIME_DIR="${runtime_dir}" PATH=/usr/bin:/usr/sbin:/usr/local/bin:/bin:/sbin \
  nohup dockerd-rootless.sh >"${log_file}" 2>&1 &

for _ in $(seq "${wait_seconds}"); do
  [ -S "${socket}" ] && break
  sleep 1
done

if [ ! -S "${socket}" ]; then
  echo "start-docker: rootless Docker did not start within ${wait_seconds}s; see ${log_file}" >&2
  tail -n 20 "${log_file}" >&2 || true
fi

exec "$@"
