use connetto_schema_lint::{
    constrainer, deployment, reader_bootstrap,
    sqlippy::prelude::{Constrainer, Deployment, ParserDB},
    sqlparser::dialect::PostgreSqlDialect,
};
use connetto_schema_source::{bootstrap, slices};

fn report(sql: &str, deployment: Deployment, rule: &str) -> Vec<String> {
    let database = ParserDB::parse(&PostgreSqlDialect {}, sql).expect("schema parses");
    let mut configured = constrainer(deployment);
    for group in connetto_schema_lint::sqlippy::prelude::LintGroup::ALL {
        configured.set_group_level(group, connetto_schema_lint::sqlippy::prelude::Level::Allow);
    }
    configured.set_rule_level(rule, connetto_schema_lint::sqlippy::prelude::Level::Warn);
    let rule_marker = format!("::{rule}]");
    let findings: Vec<_> = configured
        .diagnostics(&database)
        .into_iter()
        .map(|finding| finding.to_string())
        .filter(|finding| finding.contains(&rule_marker))
        .collect();
    for finding in &findings {
        println!("{finding}");
    }
    println!("{rule} count {}", findings.len());
    findings
}

#[test]
fn unrevoked_privileges_expose_policy_inputs() {
    let sql = r"
CREATE ROLE delegated NOLOGIN;
CREATE TABLE consents (user_id UUID PRIMARY KEY);
CREATE TABLE documents (id UUID PRIMARY KEY);
ALTER TABLE consents ENABLE ROW LEVEL SECURITY;
ALTER TABLE consents FORCE ROW LEVEL SECURITY;
ALTER TABLE documents ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON consents, documents TO delegated;
CREATE POLICY own_consent ON consents FOR SELECT TO delegated
  USING (user_id = NULLIF(current_setting('app.user_id', true), '')::UUID);
CREATE POLICY consent_required ON documents FOR SELECT TO delegated
  USING (EXISTS (SELECT FROM consents
    WHERE user_id = NULLIF(current_setting('app.user_id', true), '')::UUID));
";
    let configuration = Deployment::default()
        .with_app_role("delegated")
        .with_credential("NULLIF(current_setting('app.user_id', true), '')::uuid")
        .unwrap();
    let findings = report(sql, configuration, "policy_reads_unprotected_table");
    assert_eq!(findings.len(), 1);
}

#[test]
fn full_schema_revokes_default_privileges() {
    let bootstrap = bootstrap().unwrap();
    let cluster = ParserDB::parse(&PostgreSqlDialect {}, &bootstrap).unwrap();
    let source = bootstrap + &reader_bootstrap() + &slices().unwrap();
    assert_eq!(
        report(
            &source,
            deployment(&cluster),
            "policy_reads_unprotected_table",
        ),
        [] as [String; 0]
    );
}
