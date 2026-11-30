# Contributing

Before opening a pull request, run `tests/run.sh` and `perf/run.sh` with the same seed on the pull request and on its base branch, and fix every finding the pull request adds before asking for review.

`perf/run.sh` loads generated data into a PostgreSQL container, measures the known queries under `perf/queries` and the statements SQLsmith generates, and writes its report to `perf/reports/<commit>-<seed>/pg<major>`. `PERF_DATA` moves the data directory off the default `perf/data`, `PERF_CPUS` bounds the cores it uses, `PERF_KEEP=1` leaves the container running to reproduce a finding, and `perf/run.sh --sizes smoke` runs on a small load. `perf/run.sh test` runs its acceptance tests.
