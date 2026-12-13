//! The acceptance cases of the check, each on its own databases of the
//! server `PERF_DATABASE_URL` names, which `perf/run.sh test` starts.

use std::{
    fs,
    path::PathBuf,
    sync::{Mutex, MutexGuard, PoisonError},
    time::Duration,
};

use connetto_schema_perf::{
    assess::{Assertion, TupleGrowth},
    database::Server,
    generate::{Core, Pass, Sizes},
    report::{Finding, Report},
    run::{Phase, Settings, run},
    smith::Smith,
};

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
    let url = std::env::var("PERF_DATABASE_URL")
        .expect("PERF_DATABASE_URL names the server perf/run.sh test starts");
    let directory = PathBuf::from(env!("CARGO_TARGET_TMPDIR")).join(prefix);
    let _ = fs::remove_dir_all(&directory);
    fs::create_dir_all(&directory).expect("the target directory is writable");
    for (name, text) in queries {
        fs::write(directory.join(format!("{name}.sql")), text)
            .expect("the target directory is writable");
    }
    let settings = Settings {
        server: Server {
            url,
            prefix: prefix.to_owned(),
            template: "schema_template".to_owned(),
        },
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
        phase: Phase::Known,
        queries: vec![directory],
        large_table_rows,
        reduce_budget: 0,
        prepare: prepare.to_owned(),
    };
    run(&settings, &Core).expect("the check runs")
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
    let server = Server {
        url: std::env::var("PERF_DATABASE_URL").expect("PERF_DATABASE_URL names the server"),
        prefix: "perf_failed_measurement".to_owned(),
        template: "schema_template".to_owned(),
    };
    let outcome = server.isolated(&server.template, |mut connection| {
        connection
            .client
            .batch_execute("SELECT missing_measurement_function()")?;
        Ok(())
    });
    assert!(outcome.is_err());
    let mut connection = server.connect("postgres").expect("database connects");
    let remains: bool = connection.client.query_one(
        "SELECT EXISTS (SELECT FROM pg_database WHERE datname = 'perf_failed_measurement_measurement')",
        &[],
    ).expect("databases load").get(0);
    assert!(!remains);
}

#[test]
fn measurement_cleanup_reports_a_backend_exit_timeout() {
    let server = Server {
        url: std::env::var("PERF_DATABASE_URL").expect("PERF_DATABASE_URL names the server"),
        prefix: "perf_retained_connection".to_owned(),
        template: "schema_template".to_owned(),
    };
    let outcome = server.isolated(&server.template, Ok);
    let failed = matches!(
        outcome,
        Err(connetto_schema_perf::error::Error::BackendExitTimeout { .. })
    );
    drop(outcome);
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
    assert_eq!(report.broken, [] as [String; 0]);
    let server = Server {
        url: std::env::var("PERF_DATABASE_URL").expect("PERF_DATABASE_URL names the server"),
        prefix: "perf_maintenance".to_owned(),
        template: "schema_template".to_owned(),
    };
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
    let complete = check("perf_complete_statistics", &prepare(300), &[]);
    let sampled = check("perf_sampled_statistics", &prepare(301), &[]);
    let warns = |report: &Report| {
        report
            .notes
            .iter()
            .any(|note| note.contains("finding identities may vary"))
    };
    assert!(!warns(&complete));
    assert!(warns(&sampled));
}

#[test]
fn loaded_data_and_statistics_repeat_for_the_same_seed() {
    let _loading = loading();
    let server = Server {
        url: std::env::var("PERF_DATABASE_URL").expect("PERF_DATABASE_URL names the server"),
        prefix: "perf_repeated_load".to_owned(),
        template: "schema_template".to_owned(),
    };
    let mut previous = None;
    for _ in 0..2 {
        server
            .load(7, Sizes::smoke(), "", &Core)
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
          SELECT * FROM authz_private.residual_read_resources(authz.caller_kind(), min_role, true)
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
fn a_session_helper_unwrapped_in_a_row_filter_fails_and_passes_wrapped() {
    let _loading = loading();
    let unwrap = "DO $unwrap$
      DECLARE
        wrapped CONSTANT TEXT := '(SELECT authz.acting_installation_id()) IS NULL';
        kinds TEXT := pg_get_functiondef('authz_private.organization_kinds_with(text, authz.role)'::regprocedure);
        residual TEXT := pg_get_functiondef('authz_private.residual_read_resources(text, authz.role, boolean)'::regprocedure);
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
fn resource_moves_fails_for_building_its_admin_set_twice_and_passes_built_once() {
    const MOVES: &str = "-- persona: broad_admin\n-- class: reach read\nSELECT namespace_id, id, parent_namespace_id, parent_id FROM resource_moves\n";
    let _loading = loading();
    let twice = check("perf_moves_twice", "", &[("moves", MOVES)]);
    assert!(
        broken(
            finding(&twice, "known query moves (single)"),
            Assertion::NoRepeatedReachBuild,
            "authz.organization_kinds_with(admin)"
        ),
        "{:#?}",
        twice.findings
    );
    let once = "ALTER VIEW resource_moves RESET (check_option);
        CREATE OR REPLACE VIEW resource_moves WITH (security_barrier = true) AS
        SELECT resource.namespace_id, resource.id, resource.kind, resource.parent_namespace_id, resource.parent_id, resource.parent_kind
        FROM resources resource
        CROSS JOIN (SELECT ARRAY(SELECT ROW(pair.namespace_id, pair.id, pair.kind)
          FROM authz.organization_kinds_with('admin'::authz.role) pair) AS pairs OFFSET 0) admin
        WHERE ((resource.organization_namespace_id, resource.organization_id, resource.kind)
            IN (SELECT * FROM authz.organization_kinds_with('reader'::authz.role))
          OR (resource.namespace_id, resource.id) IN (SELECT * FROM authz.residual_read_resources('reader', true)))
          AND NOT resource.archived AND NOT resource.parent_archived
          AND ((resource.kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind)
              AND (ROW(resource.organization_namespace_id, resource.organization_id, resource.parent_kind) = ANY (admin.pairs)
                OR (resource.parent_namespace_id, resource.parent_id) IN (SELECT * FROM authz.residual_read_resources('admin', true))))
            OR (resource.kind = 'ownable'::authz.resource_kind
              AND (ROW(resource.organization_namespace_id, resource.organization_id, resource.kind) = ANY (admin.pairs)
                OR (resource.namespace_id, resource.id) IN (SELECT * FROM authz.residual_read_resources('admin', true)))
              AND ((resource.organization_namespace_id, resource.organization_id, resource.parent_kind)
                  IN (SELECT * FROM authz.organization_kinds_with('writer'::authz.role))
                OR (resource.parent_namespace_id, resource.parent_id) IN (SELECT * FROM authz.residual_read_resources('writer', true)))))";
    let built_once = check("perf_moves_once", once, &[("moves", MOVES)]);
    assert!(
        !broken(
            finding(&built_once, "known query moves (single)"),
            Assertion::NoRepeatedReachBuild,
            "authz.organization_kinds_with(admin)"
        ),
        "{:#?}",
        built_once.findings
    );
}

#[test]
fn resource_moves_scanning_every_resource_fails_and_index_driven_passes() {
    const MOVES: &str = "-- persona: member\n-- class: reach read\nSELECT namespace_id, id, parent_namespace_id, parent_id FROM resource_moves\n";
    let _loading = loading();
    let source = "known query moves (single)";
    let scanning = "CREATE OR REPLACE VIEW resource_moves WITH (check_option = cascaded, security_barrier = true) AS
        SELECT namespace_id, id, kind, parent_namespace_id, parent_id, parent_kind
        FROM resources
        WHERE ((organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.organization_kinds_with('reader'))
            OR (namespace_id, id) IN (SELECT * FROM authz.residual_read_resources('reader', true)))
          AND NOT archived AND NOT parent_archived
          AND ((kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind)
              AND ((organization_namespace_id, organization_id, parent_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
                OR (parent_namespace_id, parent_id) IN (SELECT * FROM authz.residual_read_resources('admin', true))))
            OR (kind = 'ownable'::authz.resource_kind
              AND ((organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
                OR (namespace_id, id) IN (SELECT * FROM authz.residual_read_resources('admin', true)))
              AND ((organization_namespace_id, organization_id, parent_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
                OR (parent_namespace_id, parent_id) IN (SELECT * FROM authz.residual_read_resources('writer', true)))))";
    let scanned = check("perf_moves_scanned", scanning, &[("moves", MOVES)]);
    assert!(
        broken(
            finding(&scanned, source),
            Assertion::TenantsFlat,
            "public.resources"
        ),
        "{:#?}",
        scanned.findings
    );
    let index_driven = check("perf_moves_driven", "", &[("moves", MOVES)]);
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
          WHERE (resource.namespace_id, resource.id) IN (SELECT * FROM authz_private.residual_read_resources(caller_kind, min_role, true))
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
        OR ROW(namespace_id, id) = ANY (ARRAY(SELECT ROW(namespace_id, id) FROM authz.residual_read_resources('reader', true)))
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
            (
                "moves",
                include_str!("../queries/broad_admin_resource_moves.sql"),
            ),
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
