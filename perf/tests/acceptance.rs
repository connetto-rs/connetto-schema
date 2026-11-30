//! The acceptance cases of the check, each on its own databases of the
//! server `PERF_DATABASE_URL` names, which `perf/run.sh test` starts.

use std::{fs, path::PathBuf, time::Duration};

use connetto_schema_perf::{
    assess::Assertion,
    database::Server,
    generate::{Core, Sizes},
    report::{Finding, Report},
    run::{Phase, Settings, run},
    smith::Smith,
};

/// Runs the known queries `queries` after `prepare` on smoke-sized data.
fn check(prefix: &str, prepare: &str, queries: &[(&str, &str)]) -> Report {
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
        large_table_rows: 10_000.0,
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

const POINT_READ: &str = "-- persona: broad_admin\n-- class: point read\nSELECT namespace_id, id, kind FROM resources WHERE namespace_id = {ownable_namespace} AND id = {ownable}\n";

#[test]
fn resources_select_before_pr_37_fails_naming_its_policy_and_helper() {
    let report = check(
        "perf_pr37",
        "ALTER POLICY resources_select ON resources USING ((namespace_id, id) IN (SELECT * FROM authz.resources_with('reader')))",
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
    const SHARE: &str = "-- persona: broad_admin\n-- class: single-row write\nUPDATE resources SET writers_can_share = TRUE WHERE namespace_id = {ownable_namespace} AND id = {ownable}\n";
    let unwrap = "DO $unwrap$ BEGIN EXECUTE replace(pg_get_functiondef('authz.resources_with(authz.role)'::regprocedure),
        '(SELECT authz.acting_installation_id()) IS NULL', 'authz.acting_installation_id() IS NULL'); END $unwrap$";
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
fn resource_moves_fails_for_building_its_admin_set_twice_and_passes_built_once() {
    const MOVES: &str = "-- persona: broad_admin\n-- class: reach read\nSELECT namespace_id, id, parent_namespace_id, parent_id FROM resource_moves\n";
    let twice = check("perf_moves_twice", "", &[("moves", MOVES)]);
    assert!(
        broken(
            finding(&twice, "known query moves (single)"),
            Assertion::NoRepeatedReachBuild,
            "authz.resources_with(admin)"
        ),
        "{:#?}",
        twice.findings
    );
    let once = "ALTER VIEW resource_moves RESET (check_option);
        CREATE OR REPLACE VIEW resource_moves WITH (security_barrier = true) AS
        SELECT resource.namespace_id, resource.id, resource.kind, resource.parent_namespace_id, resource.parent_id, resource.parent_kind
        FROM resources resource
        CROSS JOIN (SELECT ARRAY(SELECT ROW(namespace_id, id) FROM authz.resources_with('admin'::authz.role)) AS ids OFFSET 0) admin
        WHERE (resource.namespace_id, resource.id) IN (SELECT * FROM authz.resources_with('reader'::authz.role))
          AND NOT resource.archived AND NOT resource.parent_archived
          AND ((resource.kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind)
              AND ROW(resource.parent_namespace_id, resource.parent_id) = ANY (admin.ids))
            OR (resource.kind = 'ownable'::authz.resource_kind AND ROW(resource.namespace_id, resource.id) = ANY (admin.ids)
              AND (resource.parent_namespace_id, resource.parent_id) IN (SELECT * FROM authz.resources_with('writer'::authz.role))))";
    let built_once = check("perf_moves_once", once, &[("moves", MOVES)]);
    assert!(
        !broken(
            finding(&built_once, "known query moves (single)"),
            Assertion::NoRepeatedReachBuild,
            "authz.resources_with(admin)"
        ),
        "{:#?}",
        built_once.findings
    );
}

#[test]
fn residual_reads_walking_an_array_fail_and_hashed_ones_pass() {
    const LIST: &str =
        "-- persona: member\n-- class: reach read\nSELECT namespace_id, id, kind FROM resources\n";
    let walked = "ALTER POLICY resources_select ON resources
      USING ((kind = 'ownable'::authz.resource_kind
          AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organization_resources_with('ownable')))
        OR (kind IN ('organization'::authz.resource_kind, 'folder'::authz.resource_kind, 'project'::authz.resource_kind)
          AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('reader'))
          AND ((SELECT authz.acting_installation_id()) IS NULL
            OR (organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.capped_kinds('reader'))))
        OR ROW(namespace_id, id) = ANY (ARRAY(SELECT ROW(namespace_id, id) FROM authz.residual_read_resources()))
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
