//! The acceptance cases of the check, each on its own databases of the
//! server `PERF_DATABASE_URL` names, which `perf/run.sh test` starts.

use std::{
    fs,
    path::PathBuf,
    sync::{Mutex, MutexGuard, PoisonError},
    time::{Duration, Instant},
};

use connetto_schema_perf::{
    assess::{Assertion, TupleGrowth},
    database::{self, Revision, Server},
    error::Error,
    generate::{
        Anchor, Core, Extension, Generator, Pass, Persona, Sizes,
        copy::{Batch, Value},
        organization::Organization,
    },
    measure::{Options, Session},
    report::{Finding, Report},
    revision::{Base, Comparison},
    run::{Phase, Settings, compare, run},
    smith::Smith,
    timing::{self, Cell, Outcome},
};
use postgres::Client;

/// Serializes loaders for the test's lifetime.
fn loading() -> MutexGuard<'static, ()> {
    // Concurrent loads in one cluster change heap placement and the `correlation` statistic.
    static LOADS: Mutex<()> = Mutex::new(());
    LOADS.lock().unwrap_or_else(PoisonError::into_inner)
}

/// Runs the known queries `queries` after `prepare` on smoke-sized data.
fn check(prefix: &str, prepare: &str, queries: &[(&str, &str)]) -> Report {
    check_large(prefix, prepare, queries, 10_000.0)
}

/// Runs [`check`] with tables of at least `large_table_rows` rows counted as large.
fn check_large(
    prefix: &str,
    prepare: &str,
    queries: &[(&str, &str)],
    large_table_rows: f32,
) -> Report {
    let settings = Settings {
        large_table_rows,
        ..settings(prefix, prepare, queries)
    };
    run(&settings, &Core).expect("the check runs")
}

/// The server the tests share, with databases named after `prefix`.
fn server(prefix: &str) -> Server {
    Server {
        url: std::env::var("PERF_DATABASE_URL")
            .expect("PERF_DATABASE_URL names the server perf/run.sh test starts"),
        prefix: prefix.to_owned(),
        template: "schema_template".to_owned(),
    }
}

/// Writes `queries` to a directory of their own named `name`.
fn query_files(name: &str, queries: &[(&str, &str)]) -> PathBuf {
    let directory = PathBuf::from(env!("CARGO_TARGET_TMPDIR")).join(name);
    let _ = fs::remove_dir_all(&directory);
    fs::create_dir_all(&directory).expect("the target directory is writable");
    for (name, text) in queries {
        fs::write(directory.join(format!("{name}.sql")), text)
            .expect("the target directory is writable");
    }
    directory
}

/// A smoke-sized run of the known queries `queries` after `prepare`.
fn settings(prefix: &str, prepare: &str, queries: &[(&str, &str)]) -> Settings {
    Settings {
        server: server(prefix),
        seed: 1,
        sizes: Sizes::smoke(),
        smith: Smith {
            prefix: Vec::new(),
            server: String::new(),
            max_queries: 0,
            seconds: 0,
        },
        comparison_timeout: Duration::from_secs(1),
        known_timeout: Duration::from_secs(60),
        attribution_budget: Duration::from_secs(600),
        phase: Phase::Known,
        queries: vec![query_files(prefix, queries)],
        helper_schemas: Vec::new(),
        large_table_rows: 10_000.0,
        reduce_budget: 0,
        prepare: prepare.to_owned(),
    }
}

fn finding<'a>(report: &'a Report, source: &str) -> Option<&'a Finding> {
    report
        .findings
        .iter()
        .find(|finding| finding.source == source)
}

fn broken(finding: Option<&Finding>, assertion: Assertion, mentioning: &str) -> bool {
    finding.is_some_and(|finding| {
        finding
            .failures
            .iter()
            .any(|failure| failure.assertion == assertion && failure.detail.contains(mentioning))
    })
}

/// The tuples `relation` touched on base and on reach where it broke `ReachBounded`.
fn reach_tuples(finding: Option<&Finding>, relation: &str) -> Option<TupleGrowth> {
    finding?
        .failures
        .iter()
        .find(|failure| failure.assertion == Assertion::ReachBounded && failure.subject == relation)
        .and_then(|failure| failure.tuples)
}

const POINT_READ: &str = "-- persona: broad_admin\n-- class: point read\nSELECT namespace_id, id, kind FROM resources WHERE namespace_id = {ownable_namespace} AND id = {ownable}\n";

const SHARE: &str = "-- persona: broad_admin\n-- class: single-row write\nUPDATE resources SET writers_can_share = TRUE WHERE namespace_id = {ownable_namespace} AND id = {ownable}\n";

#[test]
fn measurement_databases_are_removed_after_errors() {
    let server = server("perf_failed_measurement");
    let measure = || -> Result<(), Error> {
        let copy = server.measurement_copy(
            &server.template,
            "perf_failed_measurement_measurement".to_owned(),
        )?;
        let mut connection = server.connect(copy.name())?;
        connection
            .client
            .batch_execute("SELECT missing_measurement_function()")?;
        Ok(())
    };
    assert!(measure().is_err());
    let mut connection = server.connect("postgres").expect("database connects");
    let remains: bool = connection.client.query_one(
        "SELECT EXISTS (SELECT FROM pg_database WHERE datname = 'perf_failed_measurement_measurement')",
        &[],
    ).expect("databases load").get(0);
    assert!(!remains);
}

#[test]
fn measurement_cleanup_reports_a_backend_exit_timeout() {
    let server = server("perf_retained_connection");
    let mut copy = server
        .measurement_copy(
            &server.template,
            "perf_retained_connection_measurement".to_owned(),
        )
        .expect("the copy is created");
    let retained = server.connect(copy.name()).expect("database connects");
    let failed = matches!(copy.remove(), Err(Error::BackendExitTimeout { .. }));
    drop(copy);
    drop(retained);
    let mut administrator = server.connect("postgres").expect("database connects");
    let remains: bool = administrator
        .client
        .query_one(
            "SELECT EXISTS (SELECT FROM pg_database WHERE datname = 'perf_retained_connection_measurement')",
            &[],
        )
        .expect("databases load")
        .get(0);
    administrator
        .client
        .batch_execute("DROP DATABASE IF EXISTS perf_retained_connection_measurement WITH (FORCE)")
        .expect("the retained database is removed");
    assert!(failed, "a live backend must produce a cleanup error");
    assert!(remains, "a timed-out cleanup must not force removal");
}

#[test]
fn loaded_tables_disable_background_maintenance() {
    let _loading = loading();
    let report = check("perf_maintenance", "", &[]);
    assert_eq!(report.broken, []);
    let server = server("perf_maintenance");
    for pass in connetto_schema_perf::generate::Pass::ALL {
        let mut connection = server
            .connect(&server.database(pass))
            .expect("database connects");
        let enabled: Vec<String> = connection.client.query(
            "SELECT relation.oid::regclass::text FROM pg_class relation
             JOIN pg_namespace namespace ON namespace.oid = relation.relnamespace
             WHERE relation.relkind = 'r' AND namespace.nspname NOT IN ('pg_catalog', 'information_schema', 'pg_toast')
               AND NOT coalesce(relation.reloptions @> ARRAY['autovacuum_enabled=false'], false)",
            &[],
        ).expect("maintenance settings load").iter().map(|row| row.get(0)).collect();
        assert!(enabled.is_empty(), "{pass:?} {enabled:?}");
    }
}

#[test]
fn reports_when_analyze_samples_instead_of_reading_every_row() {
    let _loading = loading();
    let prepare = |rows| {
        format!(
            "CREATE TABLE statistics_probe (value INTEGER);
             INSERT INTO statistics_probe SELECT generate_series(1, {rows});
             ALTER TABLE statistics_probe ALTER COLUMN value SET STATISTICS 1"
        )
    };
    let complete = check("perf_complete_statistics", &prepare(301), &[]);
    let sampled = check("perf_sampled_statistics", &prepare(3_000_001), &[]);
    let warns = |report: &Report| {
        report
            .notes
            .iter()
            .any(|note| note.contains("finding identities may vary"))
    };
    assert!(!warns(&complete));
    assert!(warns(&sampled));
    let server = server("perf_complete_statistics");
    let target: i32 = server
        .connect(&server.database(Pass::Base))
        .expect("database connects")
        .client
        .query_one(
            "SELECT attstattarget::integer FROM pg_attribute
             WHERE attrelid = 'statistics_probe'::regclass AND attname = 'value'",
            &[],
        )
        .expect("the target loads")
        .get(0);
    assert_eq!(target, 1, "the table keeps its own target");
}

#[test]
fn loaded_data_and_statistics_repeat_for_the_same_seed() {
    let _loading = loading();
    let server = server("perf_repeated_load");
    let mut previous = None;
    for _ in 0..2 {
        server
            .load(7, Sizes::smoke(), "", &Core, Revision::Current)
            .expect("data loads");
        let mut state = Vec::new();
        for pass in connetto_schema_perf::generate::Pass::ALL {
            let mut connection = server
                .connect(&server.database(pass))
                .expect("database connects");
            let tables = connection
                .client
                .query(
                    "SELECT format('%I.%I', schemaname, tablename) FROM pg_tables
                 WHERE schemaname NOT IN ('pg_catalog', 'information_schema') ORDER BY 1",
                    &[],
                )
                .expect("tables load");
            for table in tables {
                let table: String = table.get(0);
                let checksum: String = connection.client.query_one(
                    &format!("SELECT md5(coalesce(string_agg(row_to_json(record)::text, E'\\n' ORDER BY row_to_json(record)::text), '')) FROM {table} record"),
                    &[],
                ).expect("rows hash").get(0);
                state.push((pass, table, checksum));
            }
            let statistics: String = connection.client.query_one(
                "SELECT md5(string_agg(row_to_json(statistics)::text, E'\\n' ORDER BY schemaname, tablename, attname, inherited))
                 FROM pg_stats statistics WHERE schemaname NOT IN ('pg_catalog', 'information_schema')",
                &[],
            ).expect("statistics hash").get(0);
            state.push((pass, "statistics".to_owned(), statistics));
        }
        if let Some(previous) = &previous {
            assert_eq!(previous, &state);
        }
        previous = Some(state);
    }
}

/// Populates a table larger than the default `ANALYZE` sample.
struct Large;

impl Extension for Large {
    fn organizations(&self, _: Revision, _: Pass, _: &[Organization], _: &mut Batch) {}

    fn finish(
        &self,
        _: Revision,
        _: Pass,
        _: &Generator,
        _: &mut Batch,
    ) -> (Vec<Persona>, Vec<Anchor>) {
        (Vec::new(), Vec::new())
    }

    fn populate(
        &self,
        _: Revision,
        pass: Pass,
        _: &Generator,
        client: &mut Client,
    ) -> Result<(Vec<Persona>, Vec<Anchor>), Error> {
        // The other passes start as copies of the base database.
        if pass == Pass::Base {
            client.batch_execute(
                "CREATE TABLE large (id INTEGER PRIMARY KEY, value INTEGER NOT NULL);
                 INSERT INTO large SELECT id, id % 977 FROM generate_series(1, 40000) id;
                 GRANT SELECT ON large TO authenticated;
                 ALTER TABLE large ENABLE ROW LEVEL SECURITY;
                 CREATE POLICY large_select ON large FOR SELECT TO authenticated USING (value >= 0)",
            )?;
        }
        Ok((Vec::new(), Vec::new()))
    }
}

#[test]
fn both_sides_of_a_comparison_hold_the_same_statistics_of_a_large_table() {
    const LARGE: &str = "-- persona: broad_admin\n-- class: reach read\nSELECT count(*) FROM large WHERE value = 1\n";
    let _loading = loading();
    let settings = settings("perf_large", "", &[("large", LARGE)]);
    let base = Base {
        template: settings.server.template.clone(),
        queries: settings.queries.clone(),
        ratio: 1.2,
        floor_ms: 5.0,
    };
    compare(&settings, &base, &Large).expect("the comparison runs");
    let earlier = server("perf_large_compared");
    let statistics = |database: &str| -> Vec<(String, String)> {
        settings
            .server
            .connect(database)
            .expect("database connects")
            .client
            .query(
                "SELECT format('%I.%I.%I', schemaname, tablename, attname), row_to_json(statistics)::text
                 FROM pg_stats statistics WHERE schemaname NOT IN ('pg_catalog', 'information_schema') ORDER BY 1",
                &[],
            )
            .expect("statistics load")
            .iter()
            .map(|row| (row.get(0), row.get(1)))
            .collect()
    };
    for pass in Pass::ALL {
        for (current, before) in [
            (settings.server.database(pass), earlier.database(pass)),
            (settings.server.comparator(pass), earlier.comparator(pass)),
        ] {
            let (current, before) = (statistics(&current), statistics(&before));
            for column in ["public.large.value", "reach.\"public.large.select\".id"] {
                assert!(
                    current.iter().any(|(name, _)| name == column),
                    "{pass:?} has no statistics of {column}"
                );
            }
            let differing: Vec<_> = current
                .iter()
                .zip(&before)
                .filter(|(current, before)| current != before)
                .map(|((name, _), _)| name)
                .collect();
            assert!(differing.is_empty(), "{pass:?} {differing:?}");
            assert_eq!(current.len(), before.len());
        }
    }
}

/// Populates a table `ANALYZE` cannot read whole, with a column whose values
/// differ on the base side and one the base side lacks.
struct Oversized;

impl Extension for Oversized {
    fn organizations(&self, _: Revision, _: Pass, _: &[Organization], _: &mut Batch) {}

    fn finish(
        &self,
        _: Revision,
        _: Pass,
        _: &Generator,
        _: &mut Batch,
    ) -> (Vec<Persona>, Vec<Anchor>) {
        (Vec::new(), Vec::new())
    }

    fn populate(
        &self,
        revision: Revision,
        pass: Pass,
        _: &Generator,
        client: &mut Client,
    ) -> Result<(Vec<Persona>, Vec<Anchor>), Error> {
        if pass == Pass::Reach {
            let compared = revision == Revision::Earlier;
            client.batch_execute(&format!(
                "CREATE TABLE oversized (id INTEGER, value INTEGER, tags INTEGER[], note TEXT, changed INTEGER);
                 INSERT INTO oversized SELECT id, hashint4(id) % 100000, ARRAY[id % 5, id % 11],
                     CASE WHEN id % 3 = 0 THEN 'N' || id END, {}
                   FROM generate_series(1, 3100000) id;
                 CREATE INDEX oversized_lower ON oversized (lower(note)) WHERE id > 1000;",
                if compared { 1 } else { 2 }
            ))?;
            if !compared {
                client.batch_execute("ALTER TABLE oversized ADD COLUMN added INTEGER DEFAULT 3")?;
            }
        }
        Ok((Vec::new(), Vec::new()))
    }
}

#[test]
fn sides_share_the_sampled_statistics_of_equal_columns_only() {
    let _loading = loading();
    let settings = settings("perf_oversized", "", &[("point", POINT_READ)]);
    let base = Base {
        template: settings.server.template.clone(),
        queries: settings.queries.clone(),
        ratio: 1.2,
        floor_ms: 5.0,
    };
    let comparison = compare(&settings, &base, &Oversized).expect("the comparison runs");
    assert_eq!(
        comparison.sampled,
        [
            "public.oversized.added on reach",
            "public.oversized.changed on reach"
        ]
    );
    assert!(comparison.markdown().contains("public.oversized.changed"));
    let earlier = server("perf_oversized_compared");
    let statistics = |database: &str| -> Vec<(String, String)> {
        settings
            .server
            .connect(database)
            .expect("database connects")
            .client
            .query(
                "SELECT tablename || '.' || attname, row_to_json(statistics)::text
                 FROM pg_stats statistics WHERE tablename LIKE 'oversized%'
                 UNION ALL
                 SELECT relname, concat_ws(' ', relpages, reltuples, relallvisible)
                 FROM pg_class WHERE relname = 'oversized_lower'
                 ORDER BY 1",
                &[],
            )
            .expect("statistics load")
            .iter()
            .map(|row| (row.get(0), row.get(1)))
            .collect()
    };
    for (current, before) in [
        (
            settings.server.database(Pass::Reach),
            earlier.database(Pass::Reach),
        ),
        (
            settings.server.comparator(Pass::Reach),
            earlier.comparator(Pass::Reach),
        ),
    ] {
        let (current, before) = (statistics(&current), statistics(&before));
        let shared: Vec<_> = current
            .iter()
            .filter(|column| before.contains(column))
            .map(|(name, _)| name.as_str())
            .collect();
        assert_eq!(
            shared,
            [
                "oversized.id",
                "oversized.note",
                "oversized.tags",
                "oversized.value",
                "oversized_lower",
                "oversized_lower.lower"
            ]
        );
        let (_, changed) = current
            .iter()
            .find(|(name, _)| name == "oversized.changed")
            .expect("the changed column has statistics");
        assert!(changed.contains(r#""most_common_vals":[2]"#), "{changed}");
    }
}

#[test]
fn views_of_an_extension_are_left_out_and_keyless_views_of_the_schema_refused() {
    let _loading = loading();
    let extension = settings("perf_extension_views", "CREATE EXTENSION pgtap", &[]);
    run(&extension, &Core).expect("the views pgTAP grants to everyone are left out");
    let keyless = settings(
        "perf_keyless_view",
        "CREATE VIEW keyless AS SELECT kind FROM resources; GRANT SELECT ON keyless TO authenticated",
        &[],
    );
    assert!(matches!(
        run(&keyless, &Core),
        Err(Error::NoKey { relation }) if relation == "public.keyless"
    ));
}

#[test]
fn a_public_helper_built_twice_fails_and_passes_built_once() {
    const ONCE: &str =
        "-- persona: broad_admin\n-- class: reach read\nSELECT count(*) FROM granted_rows() once\n";
    const TWICE: &str = "-- persona: broad_admin\n-- class: reach read\nSELECT count(*) FROM granted_rows() once FULL JOIN granted_rows() twice USING (namespace_id, id)\n";
    let _loading = loading();
    // Only the helper's owner reads `helper_only`, so a copy owned by anyone else is refused.
    let prepare = "CREATE EXTENSION pgtap;
      DO $role$ BEGIN
        IF to_regrole('perf_helper_owner') IS NULL THEN CREATE ROLE perf_helper_owner NOLOGIN BYPASSRLS; END IF;
      END $role$;
      CREATE TABLE helper_only (id INTEGER PRIMARY KEY);
      INSERT INTO helper_only VALUES (1);
      ALTER TABLE helper_only OWNER TO perf_helper_owner;
      GRANT SELECT ON user_grants TO perf_helper_owner;
      CREATE FUNCTION granted_rows() RETURNS TABLE (namespace_id UUID, id UUID)
        LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
          SELECT resource_namespace_id, resource_id FROM public.user_grants
          WHERE user_id = nullif(current_setting('app.user_id', true), '')::uuid
            AND EXISTS (SELECT FROM public.helper_only)
        $$;
      ALTER FUNCTION granted_rows() OWNER TO perf_helper_owner;
      GRANT EXECUTE ON FUNCTION granted_rows() TO authenticated";
    let settings = Settings {
        helper_schemas: vec!["public".to_owned()],
        ..settings(
            "perf_public_helper",
            prepare,
            &[("once", ONCE), ("twice", TWICE)],
        )
    };
    let report = run(&settings, &Core).expect("the check runs");
    assert_eq!(report.broken, []);
    let repeated = |source: &str| {
        broken(
            finding(&report, source),
            Assertion::NoRepeatedReachBuild,
            "public.granted_rows()",
        )
    };
    assert!(
        repeated("known query twice (single)"),
        "{:#?}",
        report.findings
    );
    assert!(
        !repeated("known query once (single)"),
        "{:#?}",
        report.findings
    );

    let misspelt = Settings {
        helper_schemas: vec!["pubic".to_owned()],
        ..settings
    };
    assert!(matches!(
        run(&misspelt, &Core),
        Err(Error::MissingSchema(name)) if name == "pubic"
    ));
}

/// Makes an update of a resource sleep 50 ms in a check deferred to the commit.
const SLOW_COMMIT: &str = "CREATE FUNCTION slow_check() RETURNS TRIGGER
    LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
    BEGIN PERFORM pg_sleep(0.05); RETURN NULL; END $$;
  CREATE CONSTRAINT TRIGGER slow_commit AFTER UPDATE ON resources
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION slow_check()";

/// `query` with a limit of `milliseconds`.
fn limited(query: &str, milliseconds: u32) -> String {
    format!("-- limit: {milliseconds} ms\n{query}")
}

#[test]
fn a_deferred_check_is_timed_and_counts_toward_the_limit() {
    let _loading = loading();
    let report = check(
        "perf_deferred",
        SLOW_COMMIT,
        &[
            ("over", &limited(SHARE, 20)),
            ("under", &limited(SHARE, 60_000)),
            ("unlimited", SHARE),
        ],
    );
    assert_eq!(report.broken, []);
    let timed: Vec<_> = report
        .timings
        .iter()
        .filter(|timing| timing.source == "over (reachable)")
        .collect();
    assert_eq!(timed.len(), Pass::ALL.len());
    for timing in timed {
        let median = |latency: &Option<connetto_schema_perf::timing::Latency>| {
            latency.as_ref().expect("the write finishes").median_ms
        };
        assert!(median(&timing.deferred) >= 50.0, "{timing:?}");
        assert!(
            median(&timing.rls) >= median(&timing.deferred),
            "{timing:?}"
        );
        assert!(
            timing
                .planning_ms
                .is_some_and(|planning| planning > 0.0 && planning < median(&timing.rls)),
            "{timing:?}"
        );
    }
    let over = finding(&report, "known query over (reachable)").expect("the limit is broken");
    let exceeded: Vec<_> = over
        .failures
        .iter()
        .filter(|failure| failure.assertion == Assertion::WithinLimit)
        .collect();
    assert_eq!(exceeded.len(), Pass::ALL.len(), "{over:#?}");
    assert!(
        exceeded.iter().all(|failure| {
            failure.detail.contains("against a limit of 20 ms")
                && failure.detail.contains("median planning time")
        }),
        "{exceeded:#?}"
    );
    for source in [
        "known query under (reachable)",
        "known query unlimited (reachable)",
    ] {
        assert!(!broken(
            finding(&report, source),
            Assertion::WithinLimit,
            ""
        ));
    }

    let server = server("perf_deferred");
    let mut connection = server
        .connect(&server.database(Pass::Base))
        .expect("database connects");
    let persona = database::personas(&mut connection.client)
        .expect("personas load")
        .into_iter()
        .find(|persona| persona.name == "broad_admin")
        .expect("a core persona");
    let run = Session::new(connection, &[])
        .expect("the session opens")
        .run(&persona, &over.statement, &Options::default())
        .expect("the statement runs");
    assert!(run.measurement.elapsed >= Duration::from_millis(50));
}

/// Records what the database looks like when an extension populates it.
struct Populating;

impl Extension for Populating {
    fn organizations(&self, _: Revision, _: Pass, _: &[Organization], _: &mut Batch) {}

    fn finish(
        &self,
        _: Revision,
        _: Pass,
        _: &Generator,
        _: &mut Batch,
    ) -> (Vec<Persona>, Vec<Anchor>) {
        (Vec::new(), Vec::new())
    }

    fn populate(
        &self,
        _: Revision,
        _: Pass,
        _: &Generator,
        client: &mut Client,
    ) -> Result<(Vec<Persona>, Vec<Anchor>), Error> {
        client.batch_execute("UPDATE resources SET writers_can_share = TRUE WHERE id = (SELECT id FROM resources WHERE kind = 'ownable' LIMIT 1)")?;
        let row = client.query_one(
            "SELECT reltuples = (SELECT count(*) FROM resources) FROM pg_class WHERE oid = 'resources'::regclass",
            &[],
        )?;
        assert!(row.get::<_, bool>(0), "the loaded rows are analyzed");
        let anchor = Anchor {
            persona: "broad_admin".to_owned(),
            name: "populated".to_owned(),
            reachable: "here".to_owned(),
            unreachable: "there".to_owned(),
        };
        Ok((Vec::new(), vec![anchor]))
    }
}

#[test]
fn an_extension_populates_loaded_rows_and_no_load_writes_audit_rows() {
    let _loading = loading();
    let server = server("perf_populated");
    server
        .load(1, Sizes::smoke(), "", &Populating, Revision::Current)
        .expect("data loads");
    for pass in Pass::ALL {
        let mut client = server
            .connect(&server.database(pass))
            .expect("database connects")
            .client;
        let anchors = database::anchors(&mut client).expect("anchors load");
        assert!(anchors.iter().any(|anchor| anchor.name == "populated"));
        // The generator dates its own audit rows from the start of 2026.
        let written: i64 = client
            .query_one(
                "SELECT count(*) FROM audit_events WHERE at >= now() - interval '1 day'",
                &[],
            )
            .expect("audit rows load")
            .get(0);
        assert_eq!(written, 0, "{pass:?}");
    }
}

/// Writes rows whose second column and second table only the new revision has.
struct Growing;

impl Extension for Growing {
    fn organizations(&self, _: Revision, _: Pass, _: &[Organization], _: &mut Batch) {}

    fn finish(
        &self,
        _: Revision,
        pass: Pass,
        _: &Generator,
        batch: &mut Batch,
    ) -> (Vec<Persona>, Vec<Anchor>) {
        if pass == Pass::Base {
            batch.push_extra(
                "COPY public.growing (note, id) FROM STDIN",
                &[Value::Text("a\tb"), "1".into()],
            );
            batch.push_extra("COPY public.fresh (id) FROM STDIN", &["1".into()]);
        }
        (Vec::new(), Vec::new())
    }
}

/// Compares the template `revision` with `base` as [`Growing`] loads them.
fn compared(
    prefix: &str,
    revision: &str,
    queries: &[(&str, &str)],
    base: &str,
    base_queries: &[(&str, &str)],
) -> Comparison {
    let mut settings = settings(prefix, "", queries);
    settings.server.template = revision.to_owned();
    let base = Base {
        template: base.to_owned(),
        queries: vec![query_files(&format!("{prefix}_base"), base_queries)],
        ratio: 1.2,
        floor_ms: 5.0,
    };
    compare(&settings, &base, &Growing).expect("the comparison runs")
}

#[test]
fn a_revision_is_compared_with_its_base_and_a_copy_of_it_adds_nothing() {
    const GROWING: &str = "-- persona: broad_admin\n-- class: reach read\nSELECT id FROM growing\n";
    const FRESH: &str = "-- persona: broad_admin\n-- class: reach read\nSELECT id FROM fresh\n";
    let _loading = loading();
    template(
        "perf_revisions_old",
        "CREATE TABLE growing (id INTEGER PRIMARY KEY); GRANT SELECT ON growing TO authenticated",
    );
    template(
        "perf_revisions_new",
        &format!(
            "CREATE TABLE growing (id INTEGER PRIMARY KEY, note TEXT NOT NULL);
             CREATE TABLE fresh (id INTEGER PRIMARY KEY);
             GRANT SELECT ON growing, fresh TO authenticated;
             CREATE POLICY teams_hidden ON teams AS RESTRICTIVE FOR SELECT TO authenticated USING (false);
             {SLOW_COMMIT}"
        ),
    );
    let share = limited(SHARE, 20);
    let team = include_str!("../queries/broad_admin_team.sql");
    let new = [
        ("share", share.as_str()),
        ("team", team),
        ("growing", GROWING),
        ("fresh", FRESH),
    ];
    let old = [("share", SHARE), ("team", team), ("growing", GROWING)];

    let same = compared(
        "perf_same",
        "perf_revisions_new",
        &new,
        "perf_revisions_new",
        &new,
    );
    assert!(same.is_clean(), "{}", same.markdown());
    assert_eq!(same.alone, [] as [String; 0]);

    let grown = compared(
        "perf_grown",
        "perf_revisions_new",
        &new,
        "perf_revisions_old",
        &old,
    );
    let markdown = grown.markdown();
    assert_eq!(grown.broken, [], "{markdown}");
    assert!(
        grown
            .added
            .iter()
            .any(|finding| finding.source == "known query share (reachable)"
                && broken(Some(finding), Assertion::WithinLimit, "20 ms")),
        "{markdown}"
    );
    let slower: Vec<_> = grown
        .slower
        .iter()
        .map(|slower| slower.source.as_str())
        .collect();
    assert_eq!(slower, ["share (reachable)"; 3], "{markdown}");
    assert!(
        grown
            .changed
            .iter()
            .any(|changed| changed.source == "team (reachable)"),
        "{markdown}"
    );
    assert!(
        !grown
            .changed
            .iter()
            .any(|changed| changed.source.starts_with("growing")),
        "{markdown}"
    );
    assert_eq!(grown.alone, ["fresh (single)"]);
}

#[test]
fn finding_identities_do_not_depend_on_preceding_queries() {
    let _loading = loading();
    let change = include_str!("../queries/broad_admin_change_grant.sql");
    let isolated = check("perf_isolated", "", &[("broad_admin_change_grant", change)]);
    let preceded = check(
        "perf_preceded",
        "",
        &[
            (
                "broad_admin_archive_wide_folder",
                include_str!("../queries/broad_admin_archive_wide_folder.sql"),
            ),
            ("broad_admin_change_grant", change),
        ],
    );
    let identities = |report: &Report| {
        report
            .findings
            .iter()
            .filter(|finding| finding.source.contains("broad_admin_change_grant"))
            .flat_map(|finding| {
                finding.failures.iter().map(|failure| {
                    (
                        finding.source.clone(),
                        finding.persona.clone(),
                        failure.assertion,
                        failure.pass,
                        failure.subject.clone(),
                    )
                })
            })
            .collect::<std::collections::BTreeSet<_>>()
    };
    assert_eq!(identities(&isolated), identities(&preceded));
}

#[test]
fn resources_select_before_pr_37_fails_naming_its_policy_and_helper() {
    let _loading = loading();
    let report = check(
        "perf_pr37",
        "CREATE FUNCTION authz.resources_with(min_role authz.role) RETURNS TABLE (namespace_id UUID, id UUID)
        LANGUAGE sql STABLE STRICT SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
          SELECT resource.namespace_id, resource.id FROM public.resources resource
          WHERE (resource.organization_namespace_id, resource.organization_id, resource.kind)
            IN (SELECT * FROM authz_private.organization_kinds_with(authz.caller_kind(), min_role))
          UNION
          SELECT * FROM authz.residual_reader_resources
        $$;
        ALTER FUNCTION authz.resources_with(authz.role) OWNER TO authz_owner;
        GRANT EXECUTE ON FUNCTION authz.resources_with(authz.role) TO authenticated, anon, bot_installation, delegated, authz_writer;
        ALTER POLICY resources_select ON resources USING ((namespace_id, id) IN (SELECT * FROM authz.resources_with('reader')))",
        &[("point", POINT_READ)],
    );
    let failed = finding(&report, "known query point (reachable)").expect("the point read fails");
    assert!(
        failed
            .failures
            .iter()
            .any(|failure| failure.assertion == Assertion::ReachBounded)
    );
    assert!(
        failed
            .blamed
            .iter()
            .any(|blamed| blamed == "policy resources_select on public.resources"),
        "{failed:#?}"
    );
    assert!(
        failed
            .helper
            .as_deref()
            .is_some_and(|helper| helper.starts_with("authz.resources_with(reader)")),
        "{failed:#?}"
    );
}

#[test]
fn a_point_read_listing_the_residual_view_scans_and_one_probing_it_does_not() {
    const MEMBER_POINT: &str = "-- persona: member\n-- class: point read\nSELECT namespace_id, id, kind FROM resources WHERE namespace_id = {ownable_namespace} AND id = {ownable}\n";
    let _loading = loading();
    // Under `OR` the planner cannot join the set by key, so `IN` builds all of it.
    let listing = "ALTER POLICY resources_select ON resources
      USING ((organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.organization_kinds_with('reader'))
        OR (namespace_id, id) IN (SELECT * FROM authz.residual_reader_resources))";
    let scans = |prefix: &str, prepare: &str| {
        let report = check_large(prefix, prepare, &[("point", MEMBER_POINT)], 1_000.0);
        broken(
            finding(&report, "known query point (reachable)"),
            Assertion::NoSequentialScan,
            "public.resources",
        )
    };
    assert!(scans("perf_residual_listed", listing));
    assert!(!scans("perf_residual_probed", ""));
}

#[test]
fn a_session_helper_unwrapped_in_a_row_filter_fails_and_passes_wrapped() {
    let _loading = loading();
    let unwrap = "DO $unwrap$
      DECLARE
        wrapped CONSTANT TEXT := '(SELECT authz.acting_installation_id()) IS NULL';
        kinds TEXT := pg_get_functiondef('authz_private.organization_kinds_with(text, authz.role)'::regprocedure);
        residual TEXT := pg_get_functiondef('authz_private.residual_reach(text, authz.role, boolean)'::regprocedure);
      BEGIN
        ASSERT strpos(kinds, wrapped) > 0 AND strpos(residual, wrapped) > 0, 'the fixture must unwrap a session helper';
        EXECUTE replace(kinds, wrapped, 'authz.acting_installation_id() IS NULL');
        EXECUTE replace(residual, wrapped, 'authz.acting_installation_id() IS NULL');
      END $unwrap$";
    let mutated = check("perf_unwrapped", unwrap, &[("share", SHARE)]);
    assert!(
        broken(
            finding(&mutated, "known query share (reachable)"),
            Assertion::CallsFlat,
            "authz.acting_installation_id()"
        ),
        "{:#?}",
        mutated.findings
    );
    let head = check("perf_wrapped", "", &[("share", SHARE)]);
    assert!(
        !broken(
            finding(&head, "known query share (reachable)"),
            Assertion::CallsFlat,
            "authz.acting_installation_id()"
        ),
        "{:#?}",
        head.findings
    );
}

#[test]
fn a_private_helper_called_in_a_row_filter_fails_and_passes_wrapped() {
    let _loading = loading();
    let per_row = "DO $per_row$
      DECLARE
        definition TEXT := pg_get_functiondef('authz_private.organization_kinds_with(text, authz.role)'::regprocedure);
        called TEXT := replace(definition,
          '(SELECT authz.acting_installation_id()) IS NULL',
          '(SELECT authz.acting_installation_id()) IS NULL AND authz_private.list_allows(caller_kind, ''resources'', ''read''::authz.list_verb)');
      BEGIN
        ASSERT called <> definition, 'the fixture must call a private helper per row';
        EXECUTE called;
      END $per_row$";
    let mutated = check("perf_private_per_row", per_row, &[("share", SHARE)]);
    assert!(
        broken(
            finding(&mutated, "known query share (reachable)"),
            Assertion::CallsFlat,
            "authz_private.list_allows("
        ),
        "{:#?}",
        mutated.findings
    );
    let head = check("perf_private_once", "", &[("share", SHARE)]);
    assert!(
        !broken(
            finding(&head, "known query share (reachable)"),
            Assertion::CallsFlat,
            "authz_private.list_allows("
        ),
        "{:#?}",
        head.findings
    );
}

#[test]
fn a_private_helper_built_twice_fails_and_passes_built_once() {
    let _loading = loading();
    let twice = "DO $twice$
      DECLARE
        definition TEXT := pg_get_functiondef(
          'authz_private.organization_resources_with(text, authz.resource_kind, authz.role)'::regprocedure);
        doubled TEXT := replace(definition,
          'FROM authz_private.organization_grants(caller_kind, min_role, true) organization',
          'FROM (SELECT * FROM authz_private.organization_grants(caller_kind, min_role, true)
            UNION ALL SELECT * FROM authz_private.organization_grants(caller_kind, min_role, true)) organization');
      BEGIN
        ASSERT doubled <> definition, 'the fixture must build a private helper twice';
        EXECUTE doubled;
      END $twice$";
    let mutated = check("perf_private_twice", twice, &[("point", POINT_READ)]);
    assert!(
        broken(
            finding(&mutated, "known query point (reachable)"),
            Assertion::NoRepeatedReachBuild,
            "authz_private.organization_grants("
        ),
        "{:#?}",
        mutated.findings
    );
    let head = check("perf_private_built_once", "", &[("point", POINT_READ)]);
    assert!(
        !broken(
            finding(&head, "known query point (reachable)"),
            Assertion::NoRepeatedReachBuild,
            "authz_private.organization_grants("
        ),
        "{:#?}",
        head.findings
    );
}

#[test]
fn organizations_with_joining_every_grant_fails_and_reading_organization_grants_passes() {
    const MEMBERSHIP: &str = "-- persona: broad_admin\n-- class: point read\nSELECT state FROM memberships WHERE organization_namespace_id = {organization_namespace} AND organization_id = {organization} AND user_id = {user}\n";
    let _loading = loading();
    let joined = "CREATE OR REPLACE FUNCTION authz_private.organizations_with(caller_kind TEXT, min_role authz.role)
        RETURNS TABLE (namespace_id UUID, id UUID)
        LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
          SELECT resource.organization_namespace_id, resource.organization_id FROM public.resources resource
          WHERE resource.kind = 'organization'::authz.resource_kind
            AND (resource.namespace_id, resource.id) IN (SELECT * FROM authz_private.granted_resources(caller_kind, min_role, true))
            AND ((SELECT authz.acting_installation_id()) IS NULL
              OR (resource.organization_namespace_id, resource.organization_id, resource.kind)
                IN (SELECT * FROM authz_private.capped_kinds(caller_kind, min_role)))
        $$";
    let source = "known query membership (unreachable)";
    let mutated = check(
        "perf_organizations_joined",
        joined,
        &[("membership", MEMBERSHIP)],
    );
    assert!(
        broken(
            finding(&mutated, source),
            Assertion::ReachBounded,
            "public.resources"
        ),
        "{:#?}",
        mutated.findings
    );
    let head = check(
        "perf_organizations_granted",
        "",
        &[("membership", MEMBERSHIP)],
    );
    assert!(
        !broken(
            finding(&head, source),
            Assertion::ReachBounded,
            "public.resources"
        ),
        "{:#?}",
        head.findings
    );
}

#[test]
fn a_view_scanning_every_resource_fails_and_an_index_driven_one_passes() {
    const READABLE: &str = "-- persona: member\n-- class: reach read\nSELECT namespace_id, id FROM readable_resources\n";
    let _loading = loading();
    let source = "known query readable (single)";
    let view = |condition: &str| {
        format!(
            "CREATE VIEW readable_resources WITH (security_barrier = true) AS
              SELECT namespace_id, id FROM resources
              WHERE {condition}
                AND ((organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.organization_kinds_with('reader'))
                  OR EXISTS (SELECT 1 FROM authz.residual_reader_resources reached
                    WHERE reached.namespace_id = resources.namespace_id AND reached.id = resources.id));
            GRANT SELECT ON readable_resources TO authenticated"
        )
    };
    let scanned = check(
        "perf_view_scanned",
        &view("NOT archived"),
        &[("readable", READABLE)],
    );
    assert!(
        broken(
            finding(&scanned, source),
            Assertion::TenantsFlat,
            "public.resources"
        ),
        "{:#?}",
        scanned.findings
    );
    let index_driven = check(
        "perf_view_driven",
        &view(
            "NOT archived
                AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.resource_organizations('reader'))",
        ),
        &[("readable", READABLE)],
    );
    assert!(
        !broken(
            finding(&index_driven, source),
            Assertion::TenantsFlat,
            "public.resources"
        ),
        "{:#?}",
        index_driven.findings
    );
}

#[test]
fn organizations_reaching_building_the_residual_closure_fails_and_reading_grant_roots_passes() {
    const ORGANIZATION: &str = "-- persona: team_wide\n-- class: point read\nSELECT namespace_id, id, founded_at FROM organizations WHERE namespace_id = {organization_namespace} AND id = {organization}\n";
    let _loading = loading();
    let closure = "CREATE OR REPLACE FUNCTION authz_private.organizations_reaching(caller_kind TEXT, min_role authz.role)
        RETURNS TABLE (namespace_id UUID, id UUID)
        LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
          SELECT organization.namespace_id, organization.id FROM authz_private.organization_kinds_with(caller_kind, min_role) organization
          WHERE EXISTS (
            SELECT 1 FROM public.resources resource
            WHERE resource.organization_namespace_id = organization.namespace_id AND resource.organization_id = organization.id
              AND resource.kind = organization.kind
          )
          UNION
          SELECT resource.organization_namespace_id, resource.organization_id FROM public.resources resource
          WHERE (resource.namespace_id, resource.id) IN (SELECT * FROM authz.residual_reader_resources)
        $$";
    let source = "known query organization (reachable)";
    let walked = check(
        "perf_reaching_closure",
        closure,
        &[("organization", ORGANIZATION)],
    );
    let closure_tuples = reach_tuples(finding(&walked, source), "public.resources")
        .unwrap_or_else(|| panic!("{:#?}", walked.findings));
    let roots = check("perf_reaching_roots", "", &[("organization", ORGANIZATION)]);
    // Grant roots still grow with the caller's grants, so the bound is the closure's base count.
    let roots_reach =
        reach_tuples(finding(&roots, source), "public.resources").map_or(0, |tuples| tuples.grown);
    assert!(
        roots_reach < closure_tuples.base,
        "{closure_tuples:?} {:#?}",
        roots.findings
    );
}

#[test]
fn listing_every_resource_scans_and_joining_the_reach_does_not() {
    const PLAIN: &str =
        "-- persona: member\n-- class: reach read\nSELECT namespace_id, id, kind FROM resources\n";
    const JOINED: &str = "-- persona: member\n-- class: reach read\nSELECT namespace_id, id, kind FROM resources WHERE (organization_namespace_id, organization_id) IN (SELECT * FROM authz.resource_organizations('reader'))\n";
    let _loading = loading();
    // Smoke data holds about 2,000 resources on base, which the default threshold leaves small.
    // The planner rightly scans that base table, so only the ten times larger tenants table counts.
    let report = check_large(
        "perf_listing",
        "",
        &[("plain", PLAIN), ("joined", JOINED)],
        1_000.0,
    );
    let scans_tenants = |source: &str| {
        finding(&report, source).is_some_and(|finding| {
            finding.failures.iter().any(|failure| {
                failure.assertion == Assertion::NoSequentialScan
                    && failure.pass == Pass::Tenants
                    && failure.subject == "public.resources"
            })
        })
    };
    assert!(
        scans_tenants("known query plain (single)"),
        "{:#?}",
        report.findings
    );
    assert!(
        !scans_tenants("known query joined (single)"),
        "{:#?}",
        report.findings
    );
}

#[test]
fn residual_reads_walking_an_array_fail_and_hashed_ones_pass() {
    const LIST: &str =
        "-- persona: member\n-- class: reach read\nSELECT namespace_id, id, kind FROM resources\n";
    let _loading = loading();
    let walked = "ALTER POLICY resources_select ON resources
      USING ((kind = 'ownable'::authz.resource_kind
          AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organization_resources_with('ownable', 'reader')))
        OR (kind IN ('organization'::authz.resource_kind, 'folder'::authz.resource_kind, 'project'::authz.resource_kind)
          AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('reader'))
          AND ((SELECT authz.acting_installation_id()) IS NULL
            OR (organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.capped_kinds('reader'))))
        OR ROW(namespace_id, id) = ANY (ARRAY(SELECT ROW(namespace_id, id) FROM authz.residual_reader_resources))
        OR ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.founded_organizations())
          AND (SELECT authz.acting_installation_id()) IS NULL))";
    let source = "known query list (single)";
    let mutated = check("perf_array_walked", walked, &[("list", LIST)]);
    assert!(
        broken(
            finding(&mutated, source),
            Assertion::NoArrayWalk,
            "Seq Scan on resources"
        ),
        "{:#?}",
        mutated.findings
    );
    let head = check("perf_array_hashed", "", &[("list", LIST)]);
    assert!(
        !broken(
            finding(&head, source),
            Assertion::NoArrayWalk,
            "Seq Scan on resources"
        ),
        "{:#?}",
        head.findings
    );
}

#[test]
fn sharing_reads_bulk_writes_and_moves_hash_the_sets_they_test() {
    let _loading = loading();
    let head = check(
        "perf_sets_hashed",
        "",
        &[
            ("grants", include_str!("../queries/broad_admin_grants.sql")),
            (
                "user_grants",
                include_str!("../queries/broad_admin_user_grants.sql"),
            ),
            (
                "share",
                include_str!("../queries/broad_admin_share_wide_folder_children.sql"),
            ),
            (
                "folders",
                include_str!("../queries/broad_admin_create_folders.sql"),
            ),
            (
                "ownables",
                include_str!("../queries/broad_admin_create_ownables.sql"),
            ),
            ("moves", include_str!("../queries/broad_admin_move.sql")),
        ],
    );
    assert!(head.broken.is_empty(), "{:#?}", head.broken);
    let walks: Vec<_> = head
        .findings
        .iter()
        .filter(|finding| broken(Some(finding), Assertion::NoArrayWalk, ""))
        .map(|finding| (&finding.source, &finding.failures))
        .collect();
    assert!(walks.is_empty(), "{walks:#?}");
}

#[test]
fn an_audit_plan_cached_from_a_one_row_update_fails_and_a_hashed_one_passes() {
    let _loading = loading();
    let queries = [(
        "share",
        include_str!("../queries/broad_admin_share_wide_folder_children.sql"),
    )];
    let rescanned = |report: &Report| {
        broken(
            finding(report, "known query share (reachable)"),
            Assertion::NoTransitionLoop,
            "by rescanning it per row",
        )
    };
    let cached = check(
        "perf_transition_loop",
        "ALTER FUNCTION authz_write.record_resource_update_audit_events() RESET enable_nestloop",
        &queries,
    );
    assert!(rescanned(&cached), "{:#?}", cached.findings);
    let head = check("perf_transition_hash", "", &queries);
    assert!(!rescanned(&head), "{:#?}", head.findings);
}

/// Loads `filled`, whose required column differs between the sides, from a
/// batch and from a statement.
struct Siding;

impl Extension for Siding {
    fn organizations(&self, _: Revision, _: Pass, _: &[Organization], _: &mut Batch) {}

    fn finish(
        &self,
        revision: Revision,
        pass: Pass,
        _: &Generator,
        batch: &mut Batch,
    ) -> (Vec<Persona>, Vec<Anchor>) {
        if pass == Pass::Base {
            let statement = match revision {
                Revision::Current => "COPY public.filled (id, note) FROM STDIN",
                Revision::Earlier => "COPY public.filled (id, dropped) FROM STDIN",
            };
            batch.push_extra(statement, &["1".into(), "batch".into()]);
        }
        (Vec::new(), Vec::new())
    }

    fn populate(
        &self,
        revision: Revision,
        pass: Pass,
        _: &Generator,
        client: &mut Client,
    ) -> Result<(Vec<Persona>, Vec<Anchor>), Error> {
        if pass == Pass::Base {
            client.batch_execute(match revision {
                Revision::Current => "INSERT INTO filled (id, note) VALUES (2, 'statement')",
                Revision::Earlier => "INSERT INTO filled (id, dropped) VALUES (2, 'statement')",
            })?;
        }
        Ok((Vec::new(), Vec::new()))
    }
}

/// Creates the template `name` as the schema after `statements`.
fn template(name: &str, statements: &str) {
    let server = server(name);
    server
        .create(name, "schema_template")
        .expect("the template is created");
    server
        .connect(name)
        .expect("database connects")
        .client
        .batch_execute(statements)
        .expect("the template is prepared");
}

#[test]
fn each_side_of_a_comparison_is_filled_as_its_schema_requires() {
    const FILLED: &str = "-- persona: broad_admin\n-- class: reach read\nSELECT id FROM filled\n";
    let _loading = loading();
    for (name, column) in [("perf_sides_old", "dropped"), ("perf_sides_new", "note")] {
        template(
            name,
            &format!(
                "CREATE TABLE filled (id INTEGER PRIMARY KEY, {column} TEXT NOT NULL);
                 GRANT SELECT ON filled TO authenticated"
            ),
        );
    }
    let mut settings = settings("perf_sides", "", &[("filled", FILLED)]);
    settings.server.template = "perf_sides_new".to_owned();
    let base = Base {
        template: "perf_sides_old".to_owned(),
        queries: settings.queries.clone(),
        ratio: 1.2,
        floor_ms: 5.0,
    };
    let comparison = compare(&settings, &base, &Siding).expect("both sides load");
    let markdown = comparison.markdown();
    assert_eq!(comparison.broken, [], "{markdown}");
    assert_eq!(comparison.changed, [], "{markdown}");
    assert!(
        comparison
            .revision_report
            .timings
            .iter()
            .all(|timing| timing.outcome == Outcome::Rows(2)),
        "{markdown}"
    );
}

const BUILT_TWICE: &str = "-- persona: broad_admin\n-- class: reach read\nSELECT (SELECT count(*) FROM teams), count(*) FROM authz.granted_rows() once FULL JOIN authz.granted_rows() twice USING (namespace_id, id)\n";

/// Creates a helper whose result grows with the reach, running `first` before
/// it reads.
fn granted_rows(first: &str) -> String {
    format!(
        "CREATE FUNCTION authz.granted_rows() RETURNS TABLE (namespace_id UUID, id UUID)
           LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
           BEGIN
             {first}
             RETURN QUERY SELECT resource_namespace_id, resource_id FROM public.user_grants
               WHERE user_id = nullif(current_setting('app.user_id', true), '')::uuid;
           END $$;
         GRANT EXECUTE ON FUNCTION authz.granted_rows() TO authenticated"
    )
}

/// A cut-off while the helper builds are recorded is no difference in counts,
/// and fails the revision alone when the base recorded them in time.
#[test]
fn helper_builds_cut_off_on_one_side_are_not_compared_by_their_counts() {
    let _loading = loading();
    template("perf_builds_quick", &granted_rows(""));
    // `perf_authz` exists only while the builds are recorded.
    template(
        "perf_builds_slow",
        &granted_rows(
            "IF to_regnamespace('perf_authz') IS NOT NULL THEN PERFORM pg_sleep(10); END IF;",
        ),
    );
    let compared = |prefix: &str, revision: &str, base: &str| {
        let mut settings = Settings {
            known_timeout: Duration::from_secs(3),
            ..settings(prefix, "", &[("twice", BUILT_TWICE)])
        };
        settings.server.template = revision.to_owned();
        let base = Base {
            template: base.to_owned(),
            queries: settings.queries.clone(),
            ratio: 1.2,
            floor_ms: 5.0,
        };
        compare(&settings, &base, &Core).expect("the comparison runs")
    };

    let base_cut = compared("perf_base_cut", "perf_builds_quick", "perf_builds_slow");
    let markdown = base_cut.markdown();
    assert!(
        broken(
            finding(&base_cut.revision_report, "known query twice (single)"),
            Assertion::NoRepeatedReachBuild,
            "authz.granted_rows()"
        ),
        "{}",
        base_cut.revision_report.markdown()
    );
    assert!(base_cut.added.is_empty(), "{markdown}");
    assert!(
        base_cut
            .revision_report
            .findings
            .iter()
            .all(|finding| finding.blamed.is_empty() && finding.nested.is_empty()),
        "nothing is attributed"
    );
    assert_eq!(base_cut.uncompared().count(), Pass::ALL.len(), "{markdown}");

    let revision_cut = compared("perf_revision_cut", "perf_builds_slow", "perf_builds_quick");
    let markdown = revision_cut.markdown();
    assert!(
        revision_cut.added.iter().all(|finding| finding
            .failures
            .iter()
            .all(|failure| failure.assertion == Assertion::Finishes
                && failure.subject == "helper builds")),
        "{markdown}"
    );
    assert!(!revision_cut.added.is_empty(), "{markdown}");
    assert!(
        revision_cut.cut_off.iter().all(|cut_off| cut_off.fails),
        "{markdown}"
    );
}

#[test]
fn an_attribution_out_of_time_reports_what_it_measured() {
    let _loading = loading();
    let report = run(
        &Settings {
            attribution_budget: Duration::ZERO,
            ..settings("perf_budget", &granted_rows(""), &[("twice", BUILT_TWICE)])
        },
        &Core,
    )
    .expect("the check runs");
    let found = finding(&report, "known query twice (single)");
    assert!(
        broken(
            found,
            Assertion::NoRepeatedReachBuild,
            "authz.granted_rows()"
        ),
        "{}",
        report.markdown()
    );
    let unfinished = found
        .and_then(|finding| finding.unfinished)
        .expect("the budget ran out");
    assert_eq!(unfinished.measured, 0);
    assert!(unfinished.candidates > 0);
    assert!(
        report.markdown().contains(&format!(
            "time budget after 0 of {} policies and views",
            unfinished.candidates
        )),
        "{}",
        report.markdown()
    );
}

#[test]
fn a_warm_up_is_cut_off_and_an_answer_may_time_out_late() {
    let server = server("perf_cut_off");
    let mut copy = server
        .measurement_copy(&server.template, "perf_cut_off_measurement".to_owned())
        .expect("the copy is created");
    let mut connection = server.connect(copy.name()).expect("database connects");
    connection
        .client
        .batch_execute("CREATE SEQUENCE runs; GRANT USAGE ON SEQUENCE runs TO anon")
        .expect("the sequence is created");
    let persona = Persona {
        name: "anonymous".to_owned(),
        settings: Vec::new(),
    };
    // A sequence keeps its value when a run is rolled back.
    let answers = timing::rls(
        &mut [Cell {
            client: &mut connection.client,
            persona: &persona,
            statement: "SELECT pg_sleep(CASE WHEN nextval('runs') > 8 THEN 30 ELSE 0 END)",
        }],
        Duration::from_secs(1),
    )
    .expect("a late time-out is an answer");
    assert_eq!(answers[0].outcome, Outcome::TimedOut);
    assert_eq!(answers[0].rls, None);
    assert!(answers[0].timed_out_ms.is_some_and(|after| after >= 1000.0));

    let mut session = Session::new(connection, &[]).expect("the session opens");
    let options = Options {
        timeout: Some(Duration::from_secs(1)),
        ..Options::default()
    };
    let warmed = session
        .run(
            &persona,
            "SELECT 1",
            &Options {
                warm: Some("SELECT pg_sleep(30)"),
                ..options.clone()
            },
        )
        .expect("a cut-off is a measurement");
    assert!(warmed.measurement.cancelled());
    assert!(warmed.measurement.elapsed >= Duration::from_secs(1));
    let next = session
        .run(&persona, "SELECT 1", &options)
        .expect("the session goes on");
    assert!(!next.measurement.cancelled());
    let expired = session
        .run(
            &persona,
            "SELECT pg_sleep(30)",
            &Options {
                deadline: Some(Instant::now()),
                ..Options::default()
            },
        )
        .expect("a cut-off is a measurement");
    assert!(expired.measurement.cancelled());
    drop(session);
    copy.remove().expect("the copy is removed");
}
