# Contributing

Before opening a pull request, run `tests/run.sh` and `perf/run.sh` with the same seed on the pull request and on its base branch, and fix every finding the pull request adds before asking for review.

`perf/run.sh` loads generated data into a PostgreSQL container, measures the known queries under `perf/queries` and the statements SQLsmith generates, and writes its report to `perf/reports/<commit>-<seed>/pg<major>`. `PERF_DATA` moves the data directory off the default `perf/data`, `PERF_CPUS` bounds the cores it uses, `PERF_KEEP=1` leaves the container running to reproduce a finding, and `perf/run.sh --sizes smoke` runs on a small load. `perf/run.sh test` runs its acceptance tests.

Finding identities are reproducible for a fixed schema, seed, size and known-query phase when every table fits the `ANALYZE` sample of 300 times its statistics target rows. Larger tables are sampled randomly by PostgreSQL, so their findings can vary between runs. The report notes this boundary without changing any findings.

Each known-query measurement uses a fresh connection to a disposable copy of its frozen dataset and rolls back everything it runs. Read measurements share one copy of each dataset, and the copy a write measurement ran in is dropped after it, so the dead rows a rolled-back write leaves reach no later measurement. The counted measurement includes two warmup executions and a third measured execution in one copy.
