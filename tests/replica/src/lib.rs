//! Runs the connetto-schema core on the SQLite replica pg2sqlite translates it
//! into, beside PostgreSQL.
//!
//! `cluster/roles.sql` and every slice under `sql/`, with the connetto layer
//! when [`Selection`] names it, translate once for every caller kind, over the
//! catalog of a PostgreSQL database the source runs on, under the options the
//! replica runs under. A scenario under `tests/replica/scenarios` then drives a
//! PostgreSQL database holding the same source and one replica per acting
//! principal, whose [`ROLE_FUNCTION`] answers the principal's kind, through the
//! same steps. A client step runs on its principal's replica and,
//! reverse translated, as its caller kind on PostgreSQL, and both engines have
//! to give the verdict the step expects and show the principal the same rows. A write
//! only the server can refuse, because it rests on rows the principal never
//! receives, has to be accepted by the replica and refused by PostgreSQL.
//! After every step the server commits, each replica receives the rows its
//! principal reads on PostgreSQL, the way connetto delivers them, which also
//! reverts a write the server refused.

mod cluster;
mod error;
mod model;
mod replica;
mod scenario;
mod server;

use std::sync::LazyLock;

pub use cluster::{Template, lease, with_database};
use connetto_schema_lint::{
    SCHEMAS,
    pg_diesel::{PgDieselDatabase, test_support::MAJOR},
    reader_bootstrap, reader_revokes, requests,
};

pub use error::HarnessError;
pub use model::{
    CLOCK_SKEW_SECONDS, Cell, ColumnKind, Mismatch, Moment, Principal, PrincipalError, TableShape,
    Verdict, ViewRows,
};
use pg2sqlite::{
    postgres,
    prelude::{
        ArrayRepresentation, CaseFoldFunctions, JsonbFunctions, Pg2Sqlite, Pg2SqliteOptions,
        RegexFunctions, RolePermissions, Script, SessionVariableMapping, TableManifestEntry,
        TranslationWarning, UuidRepresentation,
    },
};
pub use replica::Replica;
pub use scenario::{Failure, Outcome, Scenario, Step};
pub use server::Server;

/// The schema one run of the harness translates and runs, named by the
/// `REPLICA_SCHEMA` environment variable.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Selection {
    /// The core alone, `REPLICA_SCHEMA=core`.
    Core,
    /// The core with the connetto layer, `REPLICA_SCHEMA=layer`.
    CoreWithLayer,
}

/// The selection `REPLICA_SCHEMA` names.
///
/// # Panics
///
/// Panics on first use when `REPLICA_SCHEMA` is neither `core` nor `layer`.
pub static SELECTION: LazyLock<Selection> =
    LazyLock::new(|| match std::env::var("REPLICA_SCHEMA").as_deref() {
        Ok("core") => Selection::Core,
        Ok("layer") => Selection::CoreWithLayer,
        other => panic!("REPLICA_SCHEMA must be core or layer, not {other:?}"),
    });

impl Selection {
    /// The source SQL the replica translates and the scenarios run on, with
    /// the reader role the harness connects as.
    ///
    /// # Panics
    ///
    /// Panics if a source file cannot be read.
    #[must_use]
    pub fn source(self) -> String {
        let schema = match self {
            Self::Core => connetto_schema_source::schema(),
            Self::CoreWithLayer => connetto_schema_source::schema_with_layer(),
        }
        .expect("schema source");
        format!("{schema}\n{}\n{}", reader_bootstrap(), reader_revokes())
    }

    /// The file holding the translation warnings this selection is held to.
    #[must_use]
    pub const fn warnings(self) -> &'static str {
        match self {
            Self::Core => "warnings.txt",
            Self::CoreWithLayer => "warnings-layer.txt",
        }
    }
}

/// The session settings a request carries, each beside the key a scenario
/// names it by.
pub const SETTINGS: [(&str, &str); 8] = [
    ("user", "app.user_id"),
    ("installation_namespace", "app.installation_namespace_id"),
    ("installation", "app.installation_id"),
    ("app_namespace", "app.app_namespace_id"),
    ("app", "app.app_id"),
    ("bot_list", "app.bot_list"),
    ("links", "app.link_ids"),
    ("email", "app.verified_email"),
];

/// The function a replica registers to mark the rows the server delivers,
/// which lifts row-level security from them, reads and writes alike, as for
/// the table owner, and fires no translated trigger on them, as a PostgreSQL
/// subscriber applies replicated rows.
pub const RLS_EXEMPTION_FUNCTION: &str = "replica_rls_exempt";

/// The function a replica registers to answer the role its principal acts as,
/// which the translation reads wherever caller kinds differ.
pub const ROLE_FUNCTION: &str = "replica_acting_role";

/// The tables only the server writes, whose rows a replica receives and never
/// derives from its own writes.
pub const SERVER_DERIVED_TABLES: &[&str] = &[
    "account_events",
    "app_list_entries",
    "app_list_versions",
    "audit_events",
    "connetto_file_manifests",
    "device_certificate_numbers",
    "device_certificates",
    "device_enrolment_scopes",
    "device_enrolments",
    "grantees",
    "login_provider_tokens",
    "login_sessions",
    "platform_audit_events",
    "revoked_device_certificates",
];

/// The SQLite function that answers `setting` on the replica.
#[must_use]
pub fn setting_function(setting: &str) -> String {
    setting.replace('.', "_")
}

/// The functions and collation the replica's `jsonb` columns use.
#[must_use]
pub fn jsonb_functions() -> JsonbFunctions {
    JsonbFunctions::new("pg_jsonb", "pg_jsonb_text", "pg_jsonb")
}

/// The functions the replica's `lower` and `upper` call, folding as the
/// server's glibc `en_US.utf8` collation does.
#[must_use]
pub fn case_fold_functions() -> CaseFoldFunctions {
    CaseFoldFunctions::new("pg_lower", "pg_upper")
}

/// The function the replica's `~` and `!~` call, matching as the server does.
#[must_use]
pub fn regex_functions() -> RegexFunctions {
    RegexFunctions::new("pg_regex_match")
}

/// The options the source and a client's statement translate under.
///
/// # Panics
///
/// Panics if the pool's PostgreSQL major does not fit a `u16`.
#[must_use]
pub fn query_options() -> Pg2SqliteOptions {
    let mut options = Pg2SqliteOptions::default()
        .with_postgres_major(u16::try_from(MAJOR).expect("the major fits u16"))
        .with_uuid_representation(UuidRepresentation::Blob)
        .with_array_representation(ArrayRepresentation::Json)
        .with_rls_audit_table_name("rls_violations")
        .with_rls_exemption_function(RLS_EXEMPTION_FUNCTION)
        .with_delivery_function(RLS_EXEMPTION_FUNCTION)
        .with_jsonb_functions(jsonb_functions())
        .with_case_fold_functions(case_fold_functions())
        .with_regex_functions(regex_functions())
        .with_server_derived_write_function("replica_server_derived_write")
        .with_runtime_role_function(ROLE_FUNCTION)
        .with_deployment(requests());
    for (_, setting) in SETTINGS {
        options = options.with_session_variable(SessionVariableMapping::new(
            setting,
            setting_function(setting),
        ));
    }
    options
}

/// The [`SELECTION`] source translated once for every caller kind, and what
/// reverse translates a client's statement.
pub struct Translation {
    /// The parsed source, which also reverse translates.
    pub translator: Pg2Sqlite,
    /// The catalog of the database the source ran on, which reverse
    /// translation resolves names against.
    pub catalog: PgDieselDatabase,
    /// The options a client's statement reverse translates under.
    pub query_options: Pg2SqliteOptions,
    /// The replica's statements.
    pub script: Script,
    /// Every warning, as the translation reports it.
    pub warnings: Vec<TranslationWarning>,
    /// Each table the replica holds, with the view a client reads it through
    /// and what each caller kind may do with it.
    pub manifest: Vec<TableManifestEntry>,
}

impl Translation {
    /// Each table the caller kind `kind` holds a privilege on, with those
    /// privileges.
    pub fn tables(
        &self,
        kind: &str,
    ) -> impl Iterator<Item = (&TableManifestEntry, &RolePermissions)> {
        self.manifest.iter().filter_map(move |entry| {
            let permissions = entry
                .permissions
                .iter()
                .find(|permissions| permissions.role == kind)?;
            let held = !permissions.select.is_empty()
                || !permissions.insert.is_empty()
                || !permissions.update.is_empty()
                || permissions.delete
                || permissions.truncate;
            held.then_some((entry, permissions))
        })
    }
}

/// The translation of the [`SELECTION`] source, which runs once on a database
/// of its own.
///
/// # Panics
///
/// Panics on first use if no cluster comes free or the source cannot be
/// translated.
pub static TRANSLATION: LazyLock<Translation> = LazyLock::new(|| {
    let translator = Pg2Sqlite::default()
        .sql(&SELECTION.source())
        .expect("source parses");
    let query_options = query_options();
    with_database(|database| {
        let mut connection = database.connect().expect("the database accepts");
        let (report, manifest) = translator
            .on_server(&mut postgres::Server::new(&mut connection, SCHEMAS))
            .translate_with_manifest(&query_options)
            .expect("source translates");
        let catalog = database.read(SCHEMAS).expect("catalog reads");
        Translation {
            translator,
            catalog,
            query_options,
            script: report.script,
            warnings: report.warnings,
            manifest: manifest.tables,
        }
    })
    .expect("a cluster comes free")
});
