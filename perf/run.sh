#!/usr/bin/env bash
# Runs the performance check (or `test` for its acceptance tests) against a container with the schema applied.
# The check also loads OpenFGA, on a PostgreSQL datastore of its own, unless PERF_OPENFGA=0.
set -euo pipefail
shopt -s nullglob
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
major=${PERF_MAJOR:-18}
data=${PERF_DATA:-$root/perf/data}
cpus=${PERF_CPUS:-4}
openfga_image=openfga/openfga:v1.23.0@sha256:2a1b4ef95f2f27e6d420f11cf14390b4f537e699de8d18b6a07d8b355e11cf02

exec 8< "$root/perf/run.sh"
flock 8

containers=()
network=
# PERF_KEEP=1 leaves the servers running to reproduce a finding by hand.
cleanup() {
  if [[ ${#containers[@]} -gt 0 && -n ${PERF_KEEP:-} ]]; then
    echo "kept containers ${containers[*]}, PostgreSQL reachable at $(docker port "${containers[0]}" 5432/tcp | head -n 1)" >&2
  elif [[ ${#containers[@]} -gt 0 ]]; then
    docker rm -f "${containers[@]}" > /dev/null
  fi
  if [[ -n $network && -z ${PERF_KEEP:-} ]]; then
    docker network rm "$network" > /dev/null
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
# PERF_NAME keeps the containers of runs in other checkouts apart.
name=${PERF_NAME:-connetto-schema-perf-pg$major}
docker rm -f "$name" "$name-openfga-store" "$name-openfga" > /dev/null 2>&1 || true
docker network rm "$name" > /dev/null 2>&1 || true
mkdir -p "$data"
docker run --rm -v "$data:/data" "$image" find /data -mindepth 1 -delete
durability=(-c fsync=off -c synchronous_commit=off -c full_page_writes=off -c shared_buffers=1GB
  -c maintenance_work_mem=1GB -c max_wal_size=16GB)
container=$(docker run -d --name "$name" -p 127.0.0.1::5432 --cpus "$cpus" --cpu-shares 256 --shm-size 1g \
  -e POSTGRES_HOST_AUTH_METHOD=trust -e PGDATA=/data/pgdata -v "$data:/data" \
  -v "$root:/schema:ro" "$image" \
  "${durability[@]}" -c track_functions=all)
containers+=("$container")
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

psql -d postgres -f /schema/cluster/roles.sql
psql -d postgres -c 'CREATE DATABASE schema_template'
slices=("$root"/sql/*/up.sql)
for slice in "${slices[@]}"; do
  psql -d schema_template -f "/schema/${slice#"$root"/}"
done
for slice in ${PERF_SLICES:-}; do
  psql -d schema_template < "$slice"
done

url="postgres://postgres@$(docker port "$container" 5432/tcp | head -n 1)"
cd "$root/perf"
if [[ ${1:-} == test ]]; then
  shift
  PERF_DATABASE_URL=$url nice cargo test --locked --release "$@"
  exit
fi

openfga=()
if [[ ${PERF_OPENFGA:-1} != 0 ]]; then
  network=$name
  docker network create "$network" > /dev/null
  store=$(docker run -d --name "$name-openfga-store" --network "$network" --cpus "$cpus" --cpu-shares 256 \
    --shm-size 1g -e POSTGRES_HOST_AUTH_METHOD=trust -e POSTGRES_DB=openfga "$image" "${durability[@]}")
  containers+=("$store")
  ready=
  for _ in $(seq 60); do
    if timeout 600 docker exec -u postgres "$store" pg_isready -q -h 127.0.0.1 -d openfga; then
      ready=1
      break
    fi
    sleep 1
  done
  if [[ -z $ready ]]; then
    echo "the OpenFGA datastore did not start within 60 seconds" >&2
    docker logs "$store" >&2
    exit 1
  fi
  datastore=(--datastore-engine postgres
    --datastore-uri "postgres://postgres@$name-openfga-store:5432/openfga?sslmode=disable")
  docker run --rm --network "$network" "$openfga_image" migrate "${datastore[@]}"
  server=$(docker run -d --name "$name-openfga" --network "$network" --cpus "$cpus" --cpu-shares 256 \
    -p 127.0.0.1::8080 -p 127.0.0.1::8081 "$openfga_image" run "${datastore[@]}" \
    --playground-enabled=false --log-level warn)
  containers+=("$server")
  ready=
  for _ in $(seq 60); do
    if curl -sf "http://$(docker port "$server" 8080/tcp | head -n 1)/healthz" > /dev/null; then
      ready=1
      break
    fi
    sleep 1
  done
  if [[ -z $ready ]]; then
    echo "OpenFGA did not start within 60 seconds" >&2
    docker logs "$server" >&2
    exit 1
  fi
  openfga=(--openfga "http://$(docker port "$server" 8081/tcp | head -n 1)")
fi
nice cargo run --locked --release -- --url "$url" --smith-command "docker exec -i $container" "${openfga[@]}" "$@"
