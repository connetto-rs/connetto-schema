#!/usr/bin/env bash
# Runs the performance check (or `test` for its acceptance tests) against a container with the schema applied.
set -euo pipefail
shopt -s nullglob
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
major=${PERF_MAJOR:-18}
data=${PERF_DATA:-$root/perf/data}
cpus=${PERF_CPUS:-4}

mkdir -p "$data"
data=$(cd -- "$data" && pwd -P)
# Runs sharing a data directory take turns, and runs on different data directories never touch each other's container.
exec 8< "$data"
flock 8

container=
# PERF_KEEP=1 leaves the server running to reproduce a finding by hand.
cleanup() {
  if [[ -n $container && -n ${PERF_KEEP:-} ]]; then
    echo "kept container $container, reachable at $(docker port "$container" 5432/tcp | head -n 1)" >&2
  elif [[ -n $container ]]; then
    docker rm -f "$container" > /dev/null
  fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

in_container() {
  timeout 600 docker exec -i -u postgres "$container" "$@"
}
psql() {
  in_container psql -X -v ON_ERROR_STOP=1 -q "$@"
}

# The image ID, since other worktrees retag connetto-schema-test with their own Dockerfile.
image=$(docker build -q --build-arg "PG_MAJOR=$major" "$root/tests")
# A container kept by an earlier PERF_KEEP=1 run still mounts the data directory, so it goes first.
name="connetto-schema-perf-pg$major-$(printf '%s' "$data" | sha256sum | cut -c1-12)"
docker rm -f "$name" > /dev/null 2>&1 || true
docker run --rm -v "$data:/data" "$image" find /data -mindepth 1 -delete
# From PostgreSQL 18 every database copy goes through copy_file_range, which shares blocks on btrfs and XFS.
clone=()
if ((major >= 18)); then
  clone=(-c file_copy_method=clone)
fi
container=$(docker run -d --name "$name" -p 127.0.0.1::5432 --cpus "$cpus" --cpu-shares 256 --shm-size 1g \
  -e POSTGRES_HOST_AUTH_METHOD=trust -e PGDATA=/data/pgdata -v "$data:/data" \
  -v "$root:/schema:ro" "$image" \
  -c fsync=off -c synchronous_commit=off -c full_page_writes=off -c shared_buffers=1GB \
  -c maintenance_work_mem=1GB -c max_wal_size=16GB -c track_functions=all "${clone[@]}")
ready=
for _ in $(seq 60); do
  if in_container pg_isready -q -h 127.0.0.1; then
    ready=1
    break
  fi
  sleep 1
done
if [[ -z $ready ]]; then
  echo "PostgreSQL $major did not start within 60 seconds" >&2
  docker logs "$container" >&2
  exit 1
fi
echo "started PostgreSQL $major after ${SECONDS}s" >&2

psql -d postgres -f /schema/cluster/roles.sql
psql -d postgres -c 'CREATE DATABASE schema_template'
slices=("$root"/sql/*/up.sql)
for slice in "${slices[@]}"; do
  psql -d schema_template -f "/schema/${slice#"$root"/}"
done
for slice in ${PERF_SLICES:-}; do
  psql -d schema_template < "$slice"
done
echo "loaded the schema template after ${SECONDS}s" >&2

url="postgres://postgres@$(docker port "$container" 5432/tcp | head -n 1)"
cd "$root/perf"
if [[ ${1:-} == test ]]; then
  shift
  PERF_DATABASE_URL=$url nice cargo test --locked --release "$@"
else
  nice cargo run --locked --release -- --url "$url" --smith-command "docker exec -i $container" "$@"
fi
