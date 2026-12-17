use connetto_schema_lint::{sqlippy::prelude::*, sqlparser::dialect::PostgreSqlDialect};

fn findings(schema: &str, deployment: Deployment, rule: &str) -> Vec<String> {
    let database = ParserDB::parse(&PostgreSqlDialect {}, schema).expect("schema parses");
    let mut constrainer = DefaultConstrainer::<ParserDB>::default();
    constrainer.set_deployment(deployment);
    constrainer.set_group_level(LintGroup::Pedantic, Level::Warn);
    constrainer.set_group_level(LintGroup::Restriction, Level::Warn);
    constrainer
        .diagnostics(&database)
        .into_iter()
        .map(|finding| finding.to_string())
        .filter(|finding| finding.contains(rule))
        .inspect(|finding| println!("{finding}"))
        .collect()
}

#[test]
fn separately_bootstrapped_roles_report_ungranted_timestamp_writes() {
    let bootstrap =
        "CREATE ROLE authenticated NOLOGIN; CREATE ROLE authz_writer NOLOGIN BYPASSRLS;";
    let cluster = ParserDB::parse(&PostgreSqlDialect {}, bootstrap).expect("bootstrap parses");
    let schema = r"
CREATE TABLE organizations (id UUID PRIMARY KEY, founded_at TIMESTAMPTZ);
REVOKE ALL ON organizations FROM PUBLIC;
";
    let deployment = Deployment::default()
        .with_cluster_bootstrap(&cluster)
        .with_app_role("authenticated");
    assert_eq!(
        findings(schema, deployment.clone(), "client_chosen_timestamp").len(),
        1
    );
    let combined = format!(
        "{bootstrap}{schema} REVOKE ALL ON organizations FROM authenticated; \
         GRANT INSERT (id) ON organizations TO authenticated; \
         GRANT UPDATE (founded_at) ON organizations TO authz_writer;"
    );
    assert_eq!(
        findings(&combined, deployment, "client_chosen_timestamp"),
        [] as [String; 0]
    );
}

#[test]
fn installation_visibility_caches_caller_sets() {
    let schema = connetto_schema_source::bootstrap().expect("cluster bootstrap")
        + &connetto_schema_lint::reader_bootstrap()
        + &connetto_schema_source::slices().expect("schema slices");
    let uncached = findings(&schema, Deployment::default(), "uncached_helper_query");
    assert!(
        uncached
            .iter()
            .all(|finding| !finding.contains("installation_blocks_insert")),
        "{uncached:#?}"
    );
}
