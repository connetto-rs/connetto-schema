//! The core schema on its SQLite replica.

use std::{fmt::Write, path::Path, sync::LazyLock};

use connetto_schema_lint::{
    ACTING_ROLES, IRREVERSIBLE_COLUMNS, RAISED_GROUPS, TENANT_ROOT, TENANT_TABLES,
    sqlippy::prelude::{Constrainer, DefaultConstrainer, Deployment, Level, ParserDB, TargetName},
};
use connetto_schema_replica::{
    Principal, Replica, SELECTION, SERVER_DERIVED_TABLES, Scenario, Selection, TRANSLATION,
    Template, lease, setting_function,
};
use pg2sqlite::prelude::{Placement, TranslationWarning};
use sql_traits::prelude::{ColumnLike, DatabaseLike, ForeignKeyLike, ParseOptions, TableLike};
use sqlparser::{dialect::SQLiteDialect, parser::Parser};

/// The translation loads into SQLite, passes both PRAGMA checks and reports
/// exactly the committed warnings. `UPDATE_EXPECT=1` rewrites the list.
#[test]
fn translation_loads() {
    let warnings = SELECTION.warnings();
    let path = Path::new(env!("CARGO_MANIFEST_DIR")).join(warnings);
    for kind in ACTING_ROLES {
        let principal = Principal::new(kind, []).expect("declared caller kind");
        let mut replica = Replica::new(&principal).expect("replica loads");
        assert_eq!(replica.integrity().expect("checks run"), Vec::new());
    }
    let mut actual = String::new();
    for warning in &TRANSLATION.warnings {
        writeln!(actual, "{warning}").expect("writing to a String succeeds");
    }
    if std::env::var_os("UPDATE_EXPECT").is_some() {
        std::fs::write(&path, &actual).expect("warning list written");
    }
    let expected = std::fs::read_to_string(&path).unwrap_or_default();
    assert!(
        expected == actual,
        "the translation's warnings differ from {warnings}, rerun with UPDATE_EXPECT=1 and review the diff\n{actual}"
    );
}

/// A caller kind holds privileges, of the connetto layer, only on the file
/// attachments, file manifests and principal keys, and only on the core with the layer.
#[test]
fn replicas_hold_only_file_tables_of_the_layer() {
    for kind in ACTING_ROLES {
        let mut layer_tables: Vec<&str> = TRANSLATION
            .tables(kind)
            .map(|(entry, _)| entry.logical.as_str())
            .filter(|table| table.starts_with("connetto_"))
            .collect();
        layer_tables.sort_unstable();
        let expected: &[&str] = match (*SELECTION, kind) {
            (
                Selection::CoreWithLayer,
                "anon" | "authenticated" | "bot_installation" | "delegated",
            ) => &[
                "connetto_file_attachments",
                "connetto_file_manifests",
                "connetto_file_principal_keys",
            ],
            _ => &[],
        };
        assert_eq!(
            layer_tables, expected,
            "the layer tables {kind} holds privileges on"
        );
    }
}

/// Every scenario agrees on both engines.
#[test]
fn scenarios() {
    let scenarios = Scenario::all().expect("scenarios load");
    assert!(
        !scenarios.is_empty(),
        "no scenario under tests/replica/scenarios"
    );
    // The translation takes the pool's one cluster too, so it runs before this lease.
    LazyLock::force(&TRANSLATION);
    let lease = lease().expect("a cluster comes free");
    let template = Template::create(&lease).expect("the source applies");
    let mut failures = Vec::new();
    for scenario in &scenarios {
        match scenario.run(&template) {
            Ok(None) => {}
            Ok(Some(failure)) => failures.push(failure.to_string()),
            Err(error) => failures.push(format!("{}: {error}", scenario.path.display())),
        }
    }
    assert!(
        failures.is_empty(),
        "{} of {} scenarios fail\n\n{}",
        failures.len(),
        scenarios.len(),
        failures.join("\n\n")
    );
}

/// The table holding the rows of the source table `logical` on the replica.
fn physical(logical: &str) -> &'static str {
    held(logical).unwrap_or_else(|| panic!("the replica does not hold {logical}"))
}

/// The table holding the rows of the source table `logical` on the replica,
/// if the replica holds it.
fn held(logical: &str) -> Option<&'static str> {
    let entry = TRANSLATION
        .manifest
        .iter()
        .find(|entry| entry.logical == logical)?;
    assert_eq!(entry.physical_placement, Placement::Main);
    Some(&entry.physical)
}

/// The deployment the replica serves, as its SQLite schema names it.
fn replica_deployment() -> Deployment {
    let caller = format!(
        "unhex(replace(replace(replace(NULLIF({}(), ''), '-', ''), '{{', ''), '}}', ''))",
        setting_function("app.user_id")
    );
    let mut deployment = Deployment::default()
        .without_anonymous_roles()
        .without_app_roles()
        .without_binary_replication_tables()
        .without_self_asserted_sources()
        // The server alone writes the audit trail, so the replica omits it.
        .without_audit_functions()
        .with_credential(&caller)
        .expect("caller parses")
        .with_credential(&format!("{}()", setting_function("app.verified_email")))
        .expect("verified email parses")
        .with_request_setting(&format!("{}()", setting_function("app.installation_id")))
        .expect("installation parses");
    if let Some(table) = held(TENANT_ROOT) {
        deployment = deployment.with_tenant_key("main", table, ["namespace_id", "id"]);
    }
    for table in TENANT_TABLES {
        if let Some(table) = held(table) {
            deployment = deployment.with_tenant_key(
                "main",
                table,
                ["organization_namespace_id", "organization_id"],
            );
        }
    }
    for (table, column) in IRREVERSIBLE_COLUMNS {
        if let Some(table) = held(table) {
            deployment = deployment.with_irreversible_column("main", table, *column);
        }
    }
    for entry in &TRANSLATION.manifest {
        // Connetto applies the server's changesets to every replica table.
        deployment = deployment.with_subscribed_table("main", physical(&entry.logical));
        if !SERVER_DERIVED_TABLES.contains(&entry.logical.as_str()) {
            deployment = deployment.with_client_written_table("main", physical(&entry.logical));
        }
    }
    let schema = &TRANSLATION.catalog;
    for warning in &TRANSLATION.warnings {
        let TranslationWarning::HiddenReferencedRows { name, table, .. } = warning else {
            continue;
        };
        let host = schema
            .table_by_stored_identity(Some("public"), table)
            .unwrap_or_else(|| panic!("source table {table} for foreign key {name} is missing"));
        let foreign_key = host
            .foreign_keys(schema)
            .expect("source foreign keys resolve")
            .find(|foreign_key| {
                foreign_key
                    .constraint_name(schema)
                    .expect("source foreign key name resolves")
                    .as_deref()
                    == Some(name.as_str())
            })
            .unwrap_or_else(|| panic!("source foreign key {name} on {table} is missing"));
        let referenced = foreign_key
            .referenced_table(schema)
            .expect("referenced source table resolves");
        deployment = deployment.with_external_foreign_key(
            "main",
            physical(table),
            foreign_key
                .host_columns(schema)
                .expect("host columns resolve")
                .map(ColumnLike::column_name),
            "main",
            physical(referenced.table_name()),
            foreign_key
                .referenced_columns(schema)
                .expect("referenced columns resolve")
                .map(ColumnLike::column_name),
        );
    }
    deployment
}

/// The tables no caller kind may read, which pg2sqlite creates bare and which stay empty.
const UNREAD_TABLES: &[&str] = &[
    "connetto_courier_notices",
    "connetto_durable_failures",
    "connetto_durable_instances",
    "connetto_durable_notified_changes",
    "connetto_durable_receipts",
    "connetto_durable_retirements",
    "connetto_durable_unread_changes",
    "connetto_epoch",
    "connetto_file_chunks",
    "connetto_file_manifest_chunks",
    "connetto_file_traffic_days",
    "connetto_oplog_commits",
    "connetto_oplog_entries",
    "connetto_oplog_refusals",
    "connetto_oplog_rules",
    "connetto_oplog_xids",
    "connetto_policy_changes",
    "connetto_session_writers",
    "connetto_settlements",
    "connetto_sync_event_downloads",
    "connetto_sync_event_writes",
    "connetto_sync_events",
    "connetto_writers",
    "device_certificate_numbers",
    "login_provider_tokens",
    "revoked_device_certificates",
];

/// Rules, and the table and column pairs they are allowed on.
type ColumnAllowance = (
    &'static [&'static str],
    &'static [(&'static str, &'static str)],
);

/// The rules allowed on columns of [`UNREAD_TABLES`].
const UNREAD_COLUMN_ALLOWANCES: &[ColumnAllowance] = &[
    (
        &["unbounded_text_column", "empty_text_allowed"],
        &[
            ("connetto_courier_notices", "outcome"),
            ("connetto_courier_notices", "detail"),
            ("connetto_durable_failures", "cause"),
            ("connetto_durable_instances", "name"),
            ("connetto_durable_instances", "query"),
            ("connetto_durable_instances", "binds"),
            ("connetto_durable_instances", "alert"),
            ("connetto_durable_instances", "tables"),
            ("connetto_durable_instances", "registered_at"),
            ("connetto_durable_receipts", "operation"),
            ("connetto_durable_retirements", "retired_at"),
            ("connetto_durable_retirements", "cause"),
            ("connetto_epoch", "system_identifier"),
            ("connetto_file_chunks", "state"),
            ("connetto_file_traffic_days", "id"),
            ("connetto_oplog_entries", "table_name"),
            ("connetto_oplog_entries", "op"),
            ("connetto_oplog_entries", "appended_at"),
            ("connetto_oplog_refusals", "table_name"),
            ("connetto_oplog_rules", "table_name"),
            ("connetto_oplog_rules", "fingerprint"),
            ("connetto_session_writers", "bound_at"),
            ("connetto_settlements", "outcome"),
            ("connetto_settlements", "detail"),
            ("connetto_settlements", "path"),
            ("connetto_settlements", "settled_at"),
            ("connetto_sync_event_downloads", "operation"),
            ("connetto_sync_event_writes", "operation"),
            ("connetto_sync_event_writes", "path"),
            ("connetto_sync_event_writes", "other_path"),
            ("connetto_sync_events", "at"),
            ("connetto_sync_events", "operation"),
            ("connetto_writers", "retired_at"),
            ("login_provider_tokens", "token_issuer"),
            ("login_provider_tokens", "access_token"),
            ("login_provider_tokens", "refresh_token"),
            ("login_provider_tokens", "expires_at"),
            ("revoked_device_certificates", "revoked_at"),
            ("revoked_device_certificates", "expires_at"),
        ],
    ),
    (
        &["moment_stored_as_text"],
        &[
            ("connetto_durable_instances", "registered_at"),
            ("connetto_durable_retirements", "retired_at"),
            ("connetto_oplog_entries", "appended_at"),
            ("connetto_session_writers", "bound_at"),
            ("connetto_settlements", "settled_at"),
            ("connetto_sync_events", "at"),
            ("connetto_writers", "retired_at"),
            ("login_provider_tokens", "expires_at"),
            ("revoked_device_certificates", "revoked_at"),
            ("revoked_device_certificates", "expires_at"),
        ],
    ),
    (
        &["flag_not_boolean"],
        &[("connetto_oplog_entries", "is_tombstone")],
    ),
    (
        &["plural_column_name"],
        &[
            ("connetto_durable_instances", "binds"),
            ("connetto_durable_instances", "tables"),
        ],
    ),
];

/// Allows what the one schema for every caller kind cannot avoid, each rule on the tables and columns it reports.
fn allow_role_schema(constrainer: &mut DefaultConstrainer<ParserDB>) {
    for table in UNREAD_TABLES.iter().filter_map(|table| held(table)) {
        constrainer.allow_table("missing_primary_key", TargetName::new(table, false));
    }
    for (rules, columns) in UNREAD_COLUMN_ALLOWANCES {
        for (table, column) in *columns {
            let Some(table) = held(table) else { continue };
            for rule in *rules {
                constrainer.allow_column(rule, TargetName::new(table, false), column);
            }
        }
    }
}

/// `SQLippy` reports nothing on the SQLite schema the replica runs.
#[test]
fn sqlippy_reports_nothing() {
    let mut script = String::new();
    for statement in TRANSLATION.script.iter() {
        writeln!(script, "{statement};").expect("writing to a String succeeds");
    }
    let statements = Parser::new(&SQLiteDialect {})
        .with_recursion_limit(200)
        .try_with_sql(&script)
        .and_then(|mut parser| parser.parse_statements())
        .expect("the replica parses as SQLite");
    let database = ParseOptions::default()
        .from_statements_with_dialect(&SQLiteDialect {}, statements, "replica".to_owned())
        .expect("the replica is a SQLite schema");
    let mut constrainer = DefaultConstrainer::<ParserDB>::default();
    constrainer.set_deployment(replica_deployment());
    for group in RAISED_GROUPS {
        constrainer.set_group_level(group, Level::Warn);
    }
    // The replica is generated and never read, so the source lint alone holds the documentation
    for rule in [
        "missing_table_doc",
        "missing_column_doc",
        "missing_view_doc",
        "missing_index_doc",
        "missing_sequence_doc",
        "missing_type_doc",
        "missing_function_doc",
        "missing_trigger_doc",
    ] {
        constrainer.set_rule_level(rule, Level::Allow);
    }
    // The replica holds only the rows the acting role reads, so pg2sqlite leaves the reference check of each foreign key to the server
    for table in [
        "co_edited_states",
        "connetto_file_attachments",
        "edit_claims",
        "field_claims",
        "grants",
        "resources",
        "user_grants",
    ]
    .into_iter()
    .filter_map(|table| held(table))
    {
        constrainer.allow_table("polymorphic_reference", TargetName::new(table, false));
    }
    // An audit event outlives the resource it concerns, as the lint allows on the source
    if let Some(table) = held("audit_events") {
        constrainer.allow_table("polymorphic_reference", TargetName::new(table, false));
    }
    // A membership names the invitation that admitted it, and none when it was not invited, as the lint allows on the source.
    if held("memberships").is_some() {
        constrainer.allow_table(
            "nullable_unique_column",
            TargetName::new("memberships_rls", false),
        );
    }
    // An upload's key and a principal key treat a missing arm as equal, which the server enforces
    for table in ["connetto_file_manifests", "connetto_file_principal_keys"] {
        if held(table).is_some() {
            constrainer.allow_table(
                "nullable_unique_column",
                TargetName::new(&format!("{table}_rls"), false),
            );
        }
    }
    // An edit claim names no installation when a user acts without an app, and pg2sqlite adds an index that treats absent editors as equal
    for (claims, stored) in [
        ("edit_claims", "edit_claims_rls"),
        ("field_claims", "field_claims_rls"),
    ] {
        if held(claims).is_some() {
            constrainer.allow_table("nullable_unique_column", TargetName::new(stored, false));
        }
    }
    // A trigger fills the times of a field claim, so pg2sqlite enforces the checks of its table with triggers, which SQLippy does not read
    if held("field_claims").is_some() {
        for column in ["table_schema", "table_name", "column_name"] {
            for rule in ["unbounded_text_column", "empty_text_allowed"] {
                constrainer.allow_column(rule, TargetName::new("field_claims_rls", false), column);
            }
        }
    }
    // pg2sqlite queues every deferred check in one table, as wide as the widest check, so SQLite compiles each write faster
    let deferred_checks = || TargetName::new("pg2sqlite_deferred_checks", false);
    constrainer.allow_table("numbered_columns", deferred_checks());
    // Only generated triggers write the source, and pg2sqlite#1047 is to bound it
    for rule in ["unbounded_text_column", "empty_text_allowed"] {
        constrainer.allow_column(rule, deferred_checks(), "source");
    }
    // No caller kind may read the email, so pg2sqlite creates its column without the checks and it stays NULL
    if let Some(table) = held("login_sessions") {
        for rule in ["unbounded_text_column", "empty_text_allowed"] {
            constrainer.allow_column(rule, TargetName::new(table, false), "verified_email");
        }
    }
    allow_role_schema(&mut constrainer);
    let findings: Vec<String> = constrainer
        .diagnostics(&database)
        .iter()
        .map(ToString::to_string)
        .collect();
    assert!(
        findings.is_empty(),
        "{} SQLippy findings on the replica\n{}",
        findings.len(),
        findings.join("\n")
    );
}
