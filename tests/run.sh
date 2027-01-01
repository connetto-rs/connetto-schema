#!/usr/bin/env bash
# Runs the pgTAP files under tests/behaviour with pg_prove, the isolation specs under tests/isolation
# with pg_isolation_regress, on each PostgreSQL major given (18 by default), the pgTAP files and
# isolation specs under tests/roots on the documents roots/ generates for its fixture application, then
# the replica scenarios under tests/replica on PostgreSQL 18.
set -euo pipefail
shopt -s nullglob
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
if (($# == 0)); then
  set -- 18
fi

container=
cleanup() {
  if [[ -n $container ]]; then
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

for major in "$@"; do
  image="connetto-schema-test:$major"
  docker build -q --build-arg "PG_MAJOR=$major" -t "$image" "$root/tests" > /dev/null
  container=$(docker run -d --tmpfs /var/lib/postgresql \
    -e POSTGRES_HOST_AUTH_METHOD=trust -v "$root:/schema:ro" "$image")
  # The entrypoint restarts the server after initialisation, and only the final server listens on TCP.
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
  psql -d schema_template -c 'CREATE SCHEMA test_tools' -c 'GRANT USAGE ON SCHEMA test_tools TO PUBLIC' \
    -c 'CREATE EXTENSION pgtap SCHEMA test_tools' -c 'CREATE EXTENSION plpgsql_check SCHEMA test_tools'
  slices=("$root"/sql/*/up.sql)
  for slice in "${slices[@]}"; do
    psql -d schema_template -f "/schema/${slice#"$root"/}"
  done
  echo "PostgreSQL $major applied ${#slices[@]} slices"

  psql -d postgres -c 'CREATE DATABASE schema_tests TEMPLATE schema_template'
  behaviour=()
  for file in "$root"/tests/behaviour/*.sql; do
    behaviour+=("/schema/${file#"$root"/}")
  done
  in_container pg_prove -d schema_tests --failures "${behaviour[@]}"

  psql -d postgres -c 'CREATE DATABASE schema_roots_tests TEMPLATE schema_template'
  psql -d schema_roots_tests -f /schema/roots/fixture/up.sql -f /schema/roots/fixture/generated.sql \
    -f /schema/roots/fixture/generated_server_only.sql
  roots=(/schema/tests/behaviour/plpgsql_check.sql)
  for file in "$root"/tests/roots/*.sql; do
    roots+=("/schema/${file#"$root"/}")
  done
  in_container pg_prove -d schema_roots_tests --failures "${roots[@]}"

  psql -d schema_roots_tests -f /schema/tests/roots/isolation/setup.sql > /dev/null

  isolation="/usr/lib/postgresql/$major/lib/pgxs/src/test/isolation"
  for suite in schema_template:tests/isolation schema_roots_tests:tests/roots/isolation; do
    template=${suite%%:*}
    directory=${suite#*:}
    for spec in "$root/$directory"/specs/*.spec; do
      name=$(basename "$spec" .spec)
      psql -d postgres -c "CREATE DATABASE \"$name\" TEMPLATE $template"
      status=0
      in_container mkdir -p /tmp/isolation
      in_container "$isolation/pg_isolation_regress" --use-existing --dbname="$name" \
        --bindir="/usr/lib/postgresql/$major/bin" --inputdir="/schema/$directory" \
        --outputdir="/tmp/isolation/$name" "$name" || status=$?
      if ((status != 0)); then
        in_container cat "/tmp/isolation/$name/regression.diffs" >&2
        exit "$status"
      fi
    done
  done

  # The connetto layer applies on a copy of the core, so the core above runs without it.
  psql -d postgres -f /schema/layers/connetto/roles.sql
  psql -d postgres -c 'CREATE DATABASE schema_layer_template TEMPLATE schema_template'
  layer=("$root"/layers/connetto/*/up.sql)
  for slice in "${layer[@]}"; do
    psql -d schema_layer_template -f "/schema/${slice#"$root"/}"
  done
  echo "PostgreSQL $major applied ${#layer[@]} connetto layer slices"
  psql -d postgres -c 'CREATE DATABASE schema_layer_tests TEMPLATE schema_layer_template'
  for file in "$root"/tests/behaviour/layer/*.sql; do
    behaviour+=("/schema/${file#"$root"/}")
  done
  in_container pg_prove -d schema_layer_tests --failures "${behaviour[@]}"

  cleanup
  container=
  echo "PASS PostgreSQL $major"
done

# Cargo reads the stack size in tests/replica/.cargo/config.toml only from inside the crate.
for selection in core layer; do
  (cd "$root/tests/replica" && REPLICA_SCHEMA="$selection" cargo test --locked --release)
done
echo "PASS replica"
