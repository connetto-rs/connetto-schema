# Contributing

Before opening a pull request, run `tests/run.sh` and `perf/run.sh --base main`, naming the branch the pull request targets, and fix everything the comparison reports before asking for review.

`perf/run.sh` loads generated data into a PostgreSQL container, measures the known queries under `perf/queries` and the statements SQLsmith generates, and writes its report to `perf/reports/<commit>-<seed>/pg<major>`. `PERF_DATA` moves the data directory off the default `perf/data`, `PERF_CPUS` bounds the cores it uses, `PERF_KEEP=1` leaves the container running to reproduce a finding, and `perf/run.sh --sizes smoke` runs on a small load. `perf/run.sh test` runs its acceptance tests.

`perf/run.sh --base <revision>` loads the committed schema of that revision beside the working tree with the same seed and times the known queries of both in turns. It reports the failures the working tree adds, the queries it breaks, the queries whose median round trip grew by more than a fifth and by more than 5 ms, and the queries that return another number of rows or another error. A query the base cannot run is measured alone. SQLsmith does not run in a comparison.

A statement is cancelled after 60 seconds, which `--known-timeout-ms` changes. A query with a cancelled measurement on either side is not compared by its counts. It fails when the base finished the same measurement faster by more than the bounds above, and the report lists it as not compared otherwise. Finding the policies and views behind one finding takes at most 10 minutes, which `--attribution-budget-ms` changes, and the report says how many of them it measured when the time ran out.

A known query may carry a line such as `-- limit: 250 ms`, and a median round trip above it is a finding. The round trip includes planning and the constraints deferred to the commit, and the report also gives both on their own.

A schema built on this one uses the crate as a library. It implements `generate::Extension` to load its own rows, whose methods are told which side of a comparison they fill, and its binary passes that and its query directories to `cli::main`. `--helper-schema` names a further schema that holds its helpers. The same `perf/run.sh` then runs it with these variables, whose lists are separated by spaces.

- `PERF_CRATE` is the directory of its crate.
- `PERF_IMAGE` is the directory of the Dockerfile of its server, built with the argument `PG_MAJOR`.
- `PERF_SLICES` lists the SQL files applied after the core, and `PERF_BASE_SLICES` those of the base revision.
- `PERF_BASE_QUERIES` lists the query directories of the base revision in place of `perf/queries`.

When the base revision pins another commit of this repository, `--base-tree <directory>` takes the place of `--base` and names a directory holding `cluster` and `sql` of that commit.

Finding identities are reproducible for a fixed schema, seed, size and known-query phase while no table exceeds 3 million rows. PostgreSQL samples rows at random in tables larger than 300 times their highest statistics target, so the check raises the target of the first column of such a table while `ANALYZE` runs. The highest target PostgreSQL accepts is 10,000, so larger tables are still sampled and their findings can vary between runs, which the report notes. In a comparison the working tree takes the statistics of those tables from the base for every column that holds the same values on both sides, and the report lists the others. This needs PostgreSQL 18. At full size `resources` and `audit_events` of the tenants data are that large.

Each known-query measurement uses a fresh connection to a disposable copy of its frozen dataset and rolls back everything it runs. Read measurements share one copy of each dataset, and the copy a write measurement ran in is dropped after it, so the dead rows a rolled-back write leaves reach no later measurement. The counted measurement includes two warmup executions and a third measured execution in one copy.
