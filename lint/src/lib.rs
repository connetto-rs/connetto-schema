//! The `SQLippy` configuration connetto-schema is written for, shared with
//! schemas applied on top of it.
//!
//! A downstream schema reads its cluster and its database through
//! `pg_diesel`, extends [`deployment()`] with its own tenant tables, builds
//! the constrainer with [`constrainer()`], adds its own allowances, and reads
//! the remaining diagnostics with `diagnostics`. [`requests()`] holds the
//! settings a request carries.

pub use pg_diesel;
use pg_diesel::PgDieselDatabase;
pub use sql_traits;
use sql_traits::structs::{
    Deployment as Requests, RowField, SessionSetting, SetPacking, SettingValue,
};
pub use sqlippy;
use sqlippy::prelude::*;
pub use sqlparser;
use sqlparser::ast::DataType;

mod expected_contract;
mod expected_core;
mod expected_layer;

pub const ACTING_ROLES: [&str; 5] = [
    "anon",
    "authenticated",
    "bot_installation",
    "bot",
    "delegated",
];
pub const READER_ROLE: &str = "schema_reader";

pub const SCHEMAS: [&str; 4] = ["public", "authz", "authz_private", "authz_write"];

const DOCUMENTATION_RULES: [&str; 8] = [
    "missing_column_doc",
    "missing_function_doc",
    "missing_table_doc",
    "missing_trigger_doc",
    "missing_view_doc",
    "missing_type_doc",
    "missing_sequence_doc",
    "missing_index_doc",
];

/// The table whose `id` names a tenant.
pub const TENANT_ROOT: &str = "organizations";

/// Columns whose value, once set, is never cleared, each beside its table.
pub const IRREVERSIBLE_COLUMNS: &[(&str, &str)] = &[("share_links", "revoked_at")];

/// Tables whose rows belong to the organization named by their
/// `organization_namespace_id` and `organization_id` together.
pub const TENANT_TABLES: &[&str] = &[
    "invitations",
    "memberships",
    "teams",
    "team_members",
    "resources",
    "grants",
    "user_grants",
    "share_links",
    "user_blocks",
    "installation_blocks",
    "apps",
    "app_wake_endpoints",
    "app_registration_codes",
    "app_list_versions",
    "app_list_entries",
    "app_installations",
    "installation_permissions",
    "installation_optional_tables",
    "agent_consents",
    "audit_events",
    "edit_claims",
    "field_claims",
    "co_edited_states",
];

/// Lint groups raised to [`Level::Warn`] beside the default ones.
pub const RAISED_GROUPS: [LintGroup; 2] = [LintGroup::Pedantic, LintGroup::Restriction];

/// Role thresholds nest, organization resources share their organization's key and reader entry cap, and team admins hold active memberships.
/// The thresholds of `authz.residual_read_resources` do not nest, since each leaves out the resources of organizations granted at its own role and audiences.
pub const SETS_WITHIN: &[(&str, &str)] = &[
    (
        "authz.organization_resources_with('organization', 'admin')",
        "authz.organization_resources_with('organization', 'reader')",
    ),
    (
        "authz.organization_resources_with('organization', 'writer')",
        "authz.organization_resources_with('organization', 'reader')",
    ),
    (
        "authz.organization_resources_with('organization', 'reader')",
        "authz.organizations_with('reader')",
    ),
    (
        "authz.organization_resources_with('folder', 'admin')",
        "authz.organization_resources_with('folder', 'reader')",
    ),
    (
        "authz.organization_resources_with('folder', 'writer')",
        "authz.organization_resources_with('folder', 'reader')",
    ),
    (
        "authz.organization_resources_with('folder', 'reader')",
        "authz.organizations_with('reader')",
    ),
    (
        "authz.organization_resources_with('project', 'admin')",
        "authz.organization_resources_with('project', 'reader')",
    ),
    (
        "authz.organization_resources_with('project', 'writer')",
        "authz.organization_resources_with('project', 'reader')",
    ),
    (
        "authz.organization_resources_with('project', 'reader')",
        "authz.organizations_with('reader')",
    ),
    (
        "authz.organizations_with('reader')",
        "authz.granted_resources('reader', true)",
    ),
    (
        "authz.organization_resources_with('ownable', 'reader')",
        "authz.organizations_with('reader')",
    ),
    (
        "authz.granted_resources('admin', true)",
        "authz.granted_resources('writer', true)",
    ),
    (
        "authz.granted_resources('writer', true)",
        "authz.granted_resources('reader', true)",
    ),
    (
        "authz.organization_resources_with('ownable', 'admin')",
        "authz.organization_resources_with('ownable', 'writer')",
    ),
    (
        "authz.organization_resources_with('ownable', 'writer')",
        "authz.organization_resources_with('ownable', 'reader')",
    ),
    (
        "authz.residual_read_resources('admin', false)",
        "authz.residual_read_resources('admin', true)",
    ),
    (
        "authz.granted_resources('admin', false)",
        "authz.granted_resources('admin', true)",
    ),
    (
        "authz.granted_resources('writer', false)",
        "authz.granted_resources('writer', true)",
    ),
    (
        "authz.granted_resources('reader', false)",
        "authz.granted_resources('reader', true)",
    ),
    (
        "authz.organizations_with('admin')",
        "authz.organizations_with('reader')",
    ),
    (
        "authz.organizations_with('reader')",
        "authz.organizations_reaching('reader')",
    ),
    (
        "authz.organizations_reaching('admin')",
        "authz.organizations_reaching('writer')",
    ),
    (
        "authz.organizations_reaching('writer')",
        "authz.organizations_reaching('reader')",
    ),
    (
        "authz.team_admin_organizations()",
        "authz.member_organizations()",
    ),
    (
        "authz.organization_kinds_with('admin')",
        "authz.organization_kinds_with('writer')",
    ),
    (
        "authz.organization_kinds_with('writer')",
        "authz.organization_kinds_with('reader')",
    ),
    (
        "authz.capped_kinds('admin')",
        "authz.capped_kinds('writer')",
    ),
    (
        "authz.capped_kinds('writer')",
        "authz.capped_kinds('reader')",
    ),
];

pub const READABLE_ROWS: &[(&str, &str)] = &[
    (
        "resources",
        "(organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.organization_kinds_with('reader')) \
         OR (namespace_id, id) IN (SELECT * FROM authz.residual_read_resources('reader', true))",
    ),
    (
        "resources",
        "(namespace_id, id) IN (SELECT * FROM authz.residual_read_resources('writer', true))",
    ),
    (
        "resources",
        "(namespace_id, id) IN (SELECT * FROM authz.residual_read_resources('admin', true))",
    ),
];

/// The roles requests run as and the typed session settings they carry. A
/// request names its installation by both installation settings or by
/// neither, and `app.link_ids` holds the share links it presents as a JSON
/// array of objects keyed by `namespace_id` and `id`.
///
/// # Panics
///
/// Panics if sql-traits refuses one of the settings or the pair.
#[must_use]
pub fn requests() -> Requests {
    let unset = |name: &str, value| {
        SessionSetting::value(name, value)
            .expect("session setting")
            .may_be_unset()
    };
    let key = |name: &str| RowField {
        name: name.into(),
        data_type: DataType::Uuid,
    };
    Requests::new(
        READER_ROLE,
        ACTING_ROLES,
        [
            unset("app.user_id", SettingValue::Caller(DataType::Uuid)),
            unset(
                "app.installation_namespace_id",
                SettingValue::Scalar(DataType::Uuid),
            ),
            unset(
                "app.installation_id",
                SettingValue::Principal {
                    kind: "installation".into(),
                    identity: DataType::Uuid,
                },
            ),
            unset("app.app_namespace_id", SettingValue::Scalar(DataType::Uuid)),
            unset("app.app_id", SettingValue::Scalar(DataType::Uuid)),
            unset(
                "app.bot_list",
                SettingValue::Set {
                    element: DataType::Text,
                    packing: SetPacking::Delimited(",".into()),
                },
            ),
            unset(
                "app.link_ids",
                SettingValue::RowSet {
                    fields: vec![key("namespace_id"), key("id")],
                },
            ),
            unset("app.verified_email", SettingValue::Scalar(DataType::Text)),
        ],
    )
    .expect("requests")
    .with_settings_set_together(["app.installation_namespace_id", "app.installation_id"])
    .expect("both installation settings are declared")
    .with_settings_set_together(["app.app_namespace_id", "app.app_id"])
    .expect("both app settings are declared")
}

/// Provisions the deployment reader with explicit, non-inheriting role switches.
#[must_use]
pub fn reader_bootstrap() -> String {
    format!(
        "CREATE ROLE {READER_ROLE} LOGIN NOINHERIT; \
         GRANT {}, identity_writer, app_registrar TO {READER_ROLE} \
         WITH INHERIT FALSE, SET TRUE;",
        ACTING_ROLES.join(", ")
    )
}

/// Revokes the reader's possible rewrites of the audit trail, run once the
/// schema exists.
#[must_use]
pub fn reader_revokes() -> String {
    format!("REVOKE UPDATE, DELETE, TRUNCATE ON public.account_events FROM {READER_ROLE};")
}

/// The deployment connetto-schema is written for, over `cluster`, a read of
/// the server made after `cluster/roles.sql` and [`reader_bootstrap()`] ran
/// and before any migration.
///
/// # Panics
///
/// Panics if a credential expression cannot be parsed.
#[must_use]
pub fn deployment(cluster: &PgDieselDatabase) -> Deployment {
    let mut deployment = Deployment::default()
        .with_cluster_bootstrap(cluster)
        .with_app_role("identity_writer")
        .with_app_role("app_registrar")
        .with_app_role("account_service")
        .with_app_role("enrolment_service")
        .with_app_role("account_auditor")
        .with_app_role("abuse_service")
        .with_app_role("claim_service")
        .with_pooled(true)
        .with_tenant_key("public", TENANT_ROOT, ["namespace_id", "id"])
        .with_audit_function(
            "authz_write",
            "record_audit_event",
            [WriteEvent::Insert, WriteEvent::Update, WriteEvent::Delete],
        )
        .with_audit_function(
            "authz_write",
            "record_resource_audit_event",
            [WriteEvent::Insert, WriteEvent::Delete],
        )
        .with_audit_function(
            "authz_write",
            "record_grant_audit_event",
            [WriteEvent::Insert, WriteEvent::Update, WriteEvent::Delete],
        )
        .with_audit_function(
            "authz_write",
            "record_owned_audit_event",
            [WriteEvent::Insert, WriteEvent::Update, WriteEvent::Delete],
        )
        .with_audit_function(
            "authz_write",
            "record_resource_update_audit_events",
            [WriteEvent::Update],
        )
        .with_audit_function(
            "authz_write",
            "record_platform_audit_event",
            [WriteEvent::Insert, WriteEvent::Update, WriteEvent::Delete],
        )
        .with_audit_function(
            "authz_write",
            "record_login_session_audit_event",
            [WriteEvent::Insert, WriteEvent::Update, WriteEvent::Delete],
        )
        // Only service functions append account events, which record who did what and need no audit of their own
        .with_audit_trail("public", "account_events")
        .without_self_asserted_sources()
        .without_binary_replication_tables();
    for role in ACTING_ROLES {
        deployment = deployment.with_app_role(role);
    }
    for (table, column) in IRREVERSIBLE_COLUMNS {
        deployment = deployment.with_irreversible_column("public", *table, *column);
    }
    for table in TENANT_TABLES {
        deployment = deployment.with_tenant_key(
            "public",
            *table,
            ["organization_namespace_id", "organization_id"],
        );
    }
    // The server sets the acting installation only after authenticating it, by its bot key or by the app session.
    for credential in [
        "authz.caller_id()",
        "authz.user_id()",
        "NULLIF(current_setting('app.user_id', true), '')::uuid",
        "authz.verified_email()",
        "authz.acting_installation_id()",
        "authz.acting_installation_namespace_id()",
    ] {
        deployment = deployment
            .with_credential(credential)
            .expect("credential parses");
    }
    for (narrower, wider) in SETS_WITHIN {
        deployment = deployment
            .with_set_within(narrower, wider)
            .expect("helper set parses");
    }
    for (table, condition) in READABLE_ROWS {
        deployment = deployment
            .with_readable_rows("public", *table, condition)
            .expect("readable rows condition parses");
    }
    deployment
        .with_requests(requests())
        .with_principal_accessor("authz.caller_namespace()")
        .expect("principal accessor parses")
        .with_principal_accessor("authz.caller_id()")
        .expect("principal accessor parses")
}

/// The roles the connetto layer's services run as.
pub const LAYER_SERVICE_ROLES: [&str; 3] = [
    "connetto_sync_service",
    "connetto_log_service",
    "connetto_file_service",
];

/// [`deployment()`] over a cluster read made after the connetto layer's
/// roles were also created, with the layer's services among the application
/// roles.
///
/// # Panics
///
/// Panics if a credential expression cannot be parsed.
#[must_use]
pub fn layer_deployment(cluster: &PgDieselDatabase) -> Deployment {
    let mut deployment = deployment(cluster);
    for role in LAYER_SERVICE_ROLES {
        deployment = deployment.with_app_role(role);
    }
    deployment
}

/// A constrainer reading `deployment` at the levels connetto-schema runs,
/// with the findings it keeps on purpose excused.
#[must_use]
pub fn constrainer(deployment: Deployment) -> DefaultConstrainer<PgDieselDatabase> {
    let mut constrainer = DefaultConstrainer::<PgDieselDatabase>::default();
    constrainer.set_deployment(deployment);
    for group in RAISED_GROUPS {
        constrainer.set_group_level(group, Level::Warn);
    }
    for rule in DOCUMENTATION_RULES {
        constrainer.set_rule_level(rule, Level::Allow);
    }
    allow(&mut constrainer);
    constrainer
}

/// [`constrainer()`] with the findings the connetto layer keeps on purpose
/// also excused, for a schema that applies the layer.
#[must_use]
pub fn layer_constrainer(deployment: Deployment) -> DefaultConstrainer<PgDieselDatabase> {
    let mut constrainer = constrainer(deployment);
    expected_layer::allow(&mut constrainer);
    constrainer
}

/// Excuses the findings the schema keeps on purpose.
fn allow(constrainer: &mut DefaultConstrainer<PgDieselDatabase>) {
    expected_contract::allow(constrainer);
    expected_core::allow(constrainer);
    let table = |name| TargetName::new(name, false);
    // An organization installs apps that other organizations publish
    constrainer.allow_foreign_key(
        "tenant_local_reference",
        table("app_installations"),
        "app_installations_app_namespace_id_app_id_accepted_version_fkey",
    );
    // Uninstalling removes the installation's blocks, which belong to the organization whose admins uninstall it
    constrainer.allow_referential_action(
        "cascade_into_row_level_security_table",
        table("installation_blocks"),
        "installation_blocks_organization_namespace_id_organization_fkey",
        ReferentialEvent::Delete,
    );
    // Removing a membership removes its team memberships
    constrainer.allow_referential_action(
        "cascade_into_row_level_security_table",
        table("team_members"),
        "team_members_organization_namespace_id_organization_id_use_fkey",
        ReferentialEvent::Delete,
    );
    // Deleting a resource, an archived root included, takes its subtree, its grants, its edit claims, the states of its texts and the records of its copies
    for (key_table, key) in [
        ("edit_claims", "edit_claims_resource_fkey"),
        ("field_claims", "field_claims_resource_fkey"),
        ("co_edited_states", "co_edited_states_resource_fkey"),
        ("grants", "grants_resource_fkey"),
        ("user_grants", "user_grants_resource_fkey"),
        ("resources", "resources_parent_fkey"),
        ("savepoints", "savepoints_namespace_id_id_kind_fkey"),
        (
            "savepoints",
            "savepoints_namespace_id_id_fork_namespace_id_fork_id_fkey",
        ),
        ("proposals", "proposals_namespace_id_id_kind_fkey"),
        (
            "proposals",
            "proposals_namespace_id_id_submission_namespace_id_submissi_fkey",
        ),
        (
            "proposals",
            "proposals_submission_namespace_id_submission_id_fork_names_fkey",
        ),
        ("revisions", "revisions_namespace_id_id_kind_fkey"),
        (
            "revisions",
            "revisions_namespace_id_id_root_namespace_id_root_id_fkey",
        ),
        (
            "submission_decisions",
            "submission_decisions_namespace_id_id_kind_fkey",
        ),
    ] {
        constrainer.allow_referential_action(
            "cascade_into_row_level_security_table",
            table(key_table),
            key,
            ReferentialEvent::Delete,
        );
    }
    // An audit event outlives the resource it concerns, so no foreign key checks that resource
    constrainer.allow_table("polymorphic_reference", table("audit_events"));
    // It repeats the version of the live state a fork's state contains, which only the client merging the two knows
    constrainer.allow_column(
        "client_chosen_timestamp",
        table("co_edited_states"),
        "live_updated_at",
    );
    // A bearer reads back only the link ids it presented, kept while unrevoked and unexpired, which share_links_select shows it
    constrainer.allow_function(
        "exposed_definer_over_protected_table",
        table("caller_grantees").with_schema("authz", false),
    );
    // A policy cannot compare the old parent with the new one, so a trigger holds the rules of a move
    constrainer.allow_table("authorization_in_trigger", table("resources"));
    // The same trigger refuses a hidden parent and a missing one alike before the key is checked
    constrainer.allow_foreign_key(
        "foreign_key_existence_oracle",
        table("resources"),
        "resources_parent_archive_fkey",
    );
}
