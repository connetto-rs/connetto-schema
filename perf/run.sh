#!/usr/bin/env bash
# Runs the performance check (or `test` for its acceptance tests) against a container with the schema applied.
# `--base <revision>` instead reports what the working tree adds to that revision,
# and `--base-tree <directory>` what it adds to a revision already extracted there.
set -euo pipefail
shopt -s nullglob
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
major=${PERF_MAJOR:-18}
crate=$(cd -- "${PERF_CRATE:-$root/perf}" && pwd)
data=${PERF_DATA:-$crate/data}
cpus=${PERF_CPUS:-4}

arguments=()
base=
base_tree=
while (($#)); do
  if [[ $1 == --base ]]; then
    base=$(git -C "$root" rev-parse --verify --short "${2:?--base names a revision}^{commit}")
    shift 2
  elif [[ $1 == --base-tree ]]; then
    base_tree=$(cd -- "${2:?--base-tree names a directory}" && pwd)
    shift 2
  else
    arguments+=("$1")
    shift
  fi
done
set -- "${arguments[@]}"
if [[ -n $base && -n $base_tree ]]; then
  echo "--base and --base-tree both name the base revision" >&2
  exit 2
fi

mkdir -p "$data"
data=$(cd -- "$data" && pwd -P)
# Runs sharing a data directory take turns, and runs on different data directories never touch each other's container.
exec 8< "$data"
flock 8

container=
extracted=
# PERF_KEEP=1 leaves the server running to reproduce a finding by hand.
cleanup() {
  if [[ -n $container && -n ${PERF_KEEP:-} ]]; then
    echo "kept container $container, reachable at $(docker port "$container" 5432/tcp | head -n 1)" >&2
  elif [[ -n $container ]]; then
    docker rm -f "$container" > /dev/null
  fi
  if [[ -n $extracted ]]; then
    rm -rf "$extracted"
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

if [[ -n $base ]]; then
  extracted=$(mktemp -d)
  base_tree=$extracted
  git -C "$root" archive "$base" cluster sql perf/queries | tar -x -C "$base_tree"
fi

# The image ID, since other worktrees retag connetto-schema-test with their own Dockerfile.
image=$(docker build -q --build-arg "PG_MAJOR=$major" "${PERF_IMAGE:-$root/tests}")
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
comparison=()
if [[ -n $base_tree ]]; then
  # Roles belong to the server, so the base only adds those the working tree dropped.
  { grep -Fxv -f "$root/cluster/roles.sql" "$base_tree/cluster/roles.sql" || true; } | psql -d postgres
  base_template=schema_${base:-base}
  psql -d postgres -c "CREATE DATABASE \"$base_template\""
  for slice in "$base_tree"/sql/*/up.sql ${PERF_BASE_SLICES:-}; do
    psql -d "$base_template" < "$slice"
  done
  comparison=(--base-template "$base_template")
  for queries in ${PERF_BASE_QUERIES:-"$base_tree/perf/queries"}; do
    queries=$(cd -- "$queries" && pwd)
    comparison+=(--base-queries "$queries")
  done
fi
echo "loaded the schema templates after ${SECONDS}s" >&2

url="postgres://postgres@$(docker port "$container" 5432/tcp | head -n 1)"
cd "$crate"
if [[ ${1:-} == test ]]; then
  shift
  PERF_DATABASE_URL=$url nice cargo test --locked --release "$@"
else
  nice cargo run --locked --release -- --url "$url" --smith-command "docker exec -i $container" "${comparison[@]}" "$@"
fi
