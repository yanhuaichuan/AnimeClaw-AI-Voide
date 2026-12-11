#!/usr/bin/env bash
# Start the bundled NewAPI gateway for local CE development.
# The data directory is bind-mounted so the Python provisioner can inspect the
# same SQLite file that NewAPI serves.
set -euo pipefail

root_dir="$(cd "$(dirname "$0")/.." && pwd)"
container_name="${NEWAPI_CONTAINER_NAME:-animeclaw-newapi}"
image="${NEWAPI_DOCKER_IMAGE:-calciumion/new-api:v1.0.0-rc.21}"
host_port="${NEWAPI_PORT:-3000}"
data_dir="${NEWAPI_LOCAL_DATA_DIR:-$root_dir/state/local/newapi}"

if ! command -v docker >/dev/null 2>&1; then
  echo "Docker is not installed; start NewAPI manually at ${NEWAPI_ADMIN_BASE_URL:-http://127.0.0.1:${host_port}}." >&2
  exit 2
fi

if ! docker info >/dev/null 2>&1; then
  echo "Docker Desktop is not running; start it before using local NewAPI." >&2
  exit 2
fi

mkdir -p "$data_dir"

if curl -fsS --max-time 2 "http://127.0.0.1:${host_port}/api/setup" >/dev/null 2>&1; then
  echo "NewAPI is already running at http://127.0.0.1:${host_port}."
  exit 0
fi

container_exists="$(docker ps -a --filter "name=^/${container_name}$" --format '{{.Names}}')"
if [ -n "$container_exists" ]; then
  docker start "$container_name" >/dev/null
else
  docker run -d \
    --name "$container_name" \
    --restart unless-stopped \
    -p "${host_port}:3000" \
    -e TZ=Asia/Shanghai \
    -e SQL_DSN= \
    -v "${data_dir}:/data" \
    "$image" >/dev/null
fi

echo "Starting NewAPI at http://127.0.0.1:${host_port} using ${data_dir}."
deadline=$((SECONDS + ${NEWAPI_READY_TIMEOUT_SECONDS:-45}))
until curl -fsS --max-time 2 "http://127.0.0.1:${host_port}/api/setup" >/dev/null 2>&1; do
  if [ "$SECONDS" -ge "$deadline" ]; then
    echo "NewAPI did not become ready within ${NEWAPI_READY_TIMEOUT_SECONDS:-45}s." >&2
    docker logs --tail 40 "$container_name" >&2 || true
    exit 1
  fi
  sleep 1
done

echo "NewAPI is ready."
