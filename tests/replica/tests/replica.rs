//! The core schema on its SQLite replica.

use std::{fmt::Write, path::Path, sync::LazyLock};

use connetto_schema_lint::{
    ACTING_ROLES, IRREVERSIBLE_COLUMNS, RAISED_GROUPS, TENANT_ROOT, TENANT_TABLES,
    sqlippy::prelude::{Constrainer, DefaultConstrainer, Deployment, Level, ParserDB, TargetName},
};
use connetto_schema_replica::{
    Principal, Replica, SELECTION, SERVER_DERIVED_TABLES, Scenario, Selection, TRANSLATIONS,
    Template, Translation, lease, regex_functions, setting_function,
};
use pg2sqlite::prelude::{Placement, TranslationWarning};
use sql_traits::prelude::{ColumnLike, DatabaseLike, ForeignKeyLike, ParseOptions, TableLike};
use sqlparser::dialect::SQLiteDialect;

/// The translation loads into SQLite, passes both PRAGMA checks and reports
/// exactly the committed warnings. `UPDATE_EXPECT=1` rewrites the list.
#[test]
fn translation_loads() {
    let warnings = SELECTION.warnings();
    let path = Path::new(env!("CARGO_MANIFEST_DIR")).join(warnings);
    let mut actual = String::new();
    for kind in ACTING_ROLES {
        let principal = Principal::new(kind, []).expect("declared caller kind");
        let mut replica = Replica::new(&principal).expect("replica loads");
        assert_eq!(replica.integrity().expect("checks run"), Vec::new());
        writeln!(actual, "[{kind}]").expect("writing to a String succeeds");
        for warning in &principal.translation().warnings {
            writeln!(actual, "{warning}").expect("writing to a String succeeds");
        }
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

/// A caller kind's replica holds, of the connetto layer, only the file
/// attachments, file manifests and principal keys, and only on the core with the layer.
#[test]
fn replicas_hold_only_file_tables_of_the_layer() {
    for kind in ACTING_ROLES {
        let principal = Principal::new(kind, []).expect("declared caller kind");
        let mut layer_tables: Vec<&str> = principal
            .translation()
            .manifest
            .iter()
            .map(|entry| entry.logical.as_str())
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
        assert_eq!(layer_tables, expected, "the {kind} replica's layer tables");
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
    LazyLock::force(&TRANSLATIONS);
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
fn physical<'a>(translation: &'a Translation, logical: &str) -> &'a str {
    held(translation, logical).unwrap_or_else(|| panic!("the replica does not hold {logical}"))
}

/// The table holding the rows of the source table `logical` on the replica,
/// if the caller kind's replica holds it.
fn held<'a>(translation: &'a Translation, logical: &str) -> Option<&'a str> {
    let entry = translation
        .manifest
        .iter()
        .find(|entry| entry.logical == logical)?;
    assert_eq!(entry.physical_placement, Placement::Main);
    Some(&entry.physical)
}

/// The deployment the replica serves, as its SQLite schema names it.
fn replica_deployment(translation: &Translation) -> Deployment {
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
        .expect("installation parses")
        .with_regex_function(regex_functions().matches);
    if let Some(table) = held(translation, TENANT_ROOT) {
        deployment = deployment.with_tenant_key("main", table, ["namespace_id", "id"]);
    }
    for table in TENANT_TABLES {
        if let Some(table) = held(translation, table) {
            deployment = deployment.with_tenant_key(
                "main",
                table,
                ["organization_namespace_id", "organization_id"],
            );
        }
    }
    for (table, column) in IRREVERSIBLE_COLUMNS {
        if let Some(table) = held(translation, table) {
            deployment = deployment.with_irreversible_column("main", table, *column);
        }
    }
    for entry in &translation.manifest {
        // Connetto applies the server's changesets to every replica table.
        deployment =
            deployment.with_subscribed_table("main", physical(translation, &entry.logical));
        if !SERVER_DERIVED_TABLES.contains(&entry.logical.as_str()) {
            deployment =
                deployment.with_client_written_table("main", physical(translation, &entry.logical));
        }
    }
    let schema = &TRANSLATIONS.catalog;
    for warning in &translation.warnings {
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
        // A table the acting role holds no privilege on is left off the replica, so no key there can name it.
        let Some(referenced_table) = held(translation, referenced.table_name()) else {
            continue;
        };
        deployment = deployment.with_external_foreign_key(
            "main",
            physical(translation, table),
            foreign_key
                .host_columns(schema)
                .expect("host columns resolve")
                .map(ColumnLike::column_name),
            "main",
            referenced_table,
            foreign_key
                .referenced_columns(schema)
                .expect("referenced columns resolve")
                .map(ColumnLike::column_name),
        );
    }
    deployment
}

/// `SQLippy` reports nothing on the SQLite schema the replica runs.
#[test]
fn sqlippy_reports_nothing() {
    for kind in ACTING_ROLES {
        let principal = Principal::new(kind, []).expect("declared caller kind");
        let translation = principal.translation();
        let mut script = String::new();
        for statement in translation.script.iter() {
            writeln!(script, "{statement};").expect("writing to a String succeeds");
        }
        let database = ParseOptions::default()
            .parse(&SQLiteDialect {}, &script)
            .expect("the replica parses as SQLite");
        let mut constrainer = DefaultConstrainer::<ParserDB>::default();
        constrainer.set_deployment(replica_deployment(translation));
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
            "connetto_file_attachments",
            "grants",
            "resources",
            "user_grants",
        ]
        .into_iter()
        .filter_map(|table| held(translation, table))
        {
            constrainer.allow_table("polymorphic_reference", TargetName::new(table, false));
        }
        // An audit event outlives the resource it concerns, as the lint allows on the source
        if let Some(table) = held(translation, "audit_events") {
            constrainer.allow_table("polymorphic_reference", TargetName::new(table, false));
        }
        // A membership names the invitation that admitted it, and none when it was not invited, as the lint allows on the source.
        if held(translation, "memberships").is_some() {
            constrainer.allow_table(
                "nullable_unique_column",
                TargetName::new("memberships_rls", false),
            );
        }
        // An upload's key and a principal key treat a missing arm as equal, which the server enforces
        for table in ["connetto_file_manifests", "connetto_file_principal_keys"] {
            if held(translation, table).is_some() {
                constrainer.allow_table(
                    "nullable_unique_column",
                    TargetName::new(&format!("{table}_rls"), false),
                );
            }
        }
        let findings: Vec<String> = constrainer
            .diagnostics(&database)
            .iter()
            .map(ToString::to_string)
            .collect();
        assert!(
            findings.is_empty(),
            "{} SQLippy findings on the {kind} replica\n{}",
            findings.len(),
            findings.join("\n")
        );
    }
}
