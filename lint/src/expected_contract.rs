use crate::{
    PgDieselDatabase,
    sqlippy::prelude::{Constrainer, DefaultConstrainer, ReferentialEvent, TargetName},
};

const CALLER_HELPERS: &[&str] = &[
    "administered_teams",
    "blocking_organizations",
    "caller_namespace",
    "capped_kinds",
    "co_member_users",
    "founded_organizations",
    "granted_resources",
    "invited_organizations",
    "is_platform_operator",
    "member_organizations",
    "newest_revision_of",
    "newest_revisions",
    "organization_kinds_with",
    "organization_resources_with",
    "organizations_reaching",
    "organizations_with",
    "pending_invitations",
    "publish_list_version",
    "redeem_registration_code",
    "residual_reach",
    "resource_organizations",
    "scope_allows",
    "team_admin_organizations",
    "visible_apps",
    "visible_installations",
    "writer_sharable_resources",
];

const RESIDUAL_VIEWS: &[&str] = &[
    "residual_admin_resources",
    "residual_reader_resources",
    "residual_writer_resources",
];

const OWNED_CHILDREN: &[(&str, &str)] = &[
    (
        "agent_consents",
        "agent_consents_organization_namespace_id_organization_id_i_fkey",
    ),
    (
        "app_installations",
        "app_installations_organization_namespace_id_organization_i_fkey",
    ),
    (
        "app_list_versions",
        "app_list_versions_organization_namespace_id_organization_i_fkey",
    ),
    (
        "app_registration_codes",
        "app_registration_codes_organization_namespace_id_organizat_fkey",
    ),
    (
        "app_wake_endpoints",
        "app_wake_endpoints_organization_namespace_id_organization__fkey",
    ),
    (
        "apps",
        "apps_organization_namespace_id_organization_id_fkey",
    ),
    ("edit_claims", "edit_claims_installation_fkey"),
    ("field_claims", "field_claims_installation_fkey"),
    (
        "installation_optional_tables",
        "installation_optional_tables_organization_namespace_id_org_fkey",
    ),
    (
        "installation_permissions",
        "installation_permissions_organization_namespace_id_organiz_fkey",
    ),
    (
        "invitations",
        "invitations_organization_namespace_id_organization_id_fkey",
    ),
    (
        "memberships",
        "memberships_organization_namespace_id_organization_id_fkey",
    ),
    (
        "resources",
        "resources_organization_namespace_id_organization_id_fkey",
    ),
    (
        "share_links",
        "share_links_organization_namespace_id_organization_id_fkey",
    ),
    (
        "team_members",
        "team_members_organization_namespace_id_organization_id_tea_fkey",
    ),
    (
        "teams",
        "teams_organization_namespace_id_organization_id_fkey",
    ),
    (
        "teams",
        "teams_organization_namespace_id_organization_id_parent_nam_fkey",
    ),
];

const PARENT_KEYS: &[(&str, &str)] = &[
    (
        "app_installations",
        "app_installations_app_namespace_id_app_id_accepted_version_fkey",
    ),
    (
        "app_installations",
        "app_installations_owned_namespace_id_fkey",
    ),
    (
        "resources",
        "resources_organization_namespace_id_organization_id_fkey",
    ),
    (
        "teams",
        "teams_organization_namespace_id_organization_id_fkey",
    ),
    (
        "team_members",
        "team_members_organization_namespace_id_organization_id_use_fkey",
    ),
];

/// The key an insert into each table names, checked past the read cap of a caller whose list holds the insert alone.
const INSERT_ONLY_KEYS: &[(&str, &str)] = &[
    ("co_edited_states", "co_edited_states_pkey"),
    ("edit_claims", "edit_claims_holder_key"),
    (
        "edit_claims",
        "edit_claims_resource_namespace_id_resource_id_user_id_insta_key",
    ),
    ("field_claims", "field_claims_editor_key"),
    ("grants", "grants_pkey"),
    ("installation_blocks", "installation_blocks_pkey"),
    ("team_members", "team_members_pkey"),
    ("user_blocks", "user_blocks_pkey"),
    ("user_grants", "user_grants_pkey"),
];

/// The parent an insert into each table names, checked past the read cap of a caller whose list holds the insert alone.
const INSERT_ONLY_PARENTS: &[(&str, &str)] = &[
    ("co_edited_states", "co_edited_states_column_fkey"),
    ("edit_claims", "edit_claims_installation_fkey"),
    ("edit_claims", "edit_claims_user_id_fkey"),
    ("field_claims", "field_claims_column_fkey"),
    ("field_claims", "field_claims_installation_fkey"),
    ("field_claims", "field_claims_user_id_fkey"),
    ("resources", "resources_parent_fkey"),
    (
        "teams",
        "teams_organization_namespace_id_organization_id_parent_nam_fkey",
    ),
];

/// Applies the caller-bound access and entity-lifetime contract.
pub(super) fn allow(constrainer: &mut DefaultConstrainer<PgDieselDatabase>) {
    let table = |name| TargetName::new(name, false);
    constrainer.allow_table("nullable_unique_column", table("memberships"));
    // Owner-rights helpers constrain their results and mutations to the bound caller.
    for name in CALLER_HELPERS {
        constrainer.allow_function(
            "exposed_definer_over_protected_table",
            table(name).with_schema("authz", false),
        );
    }
    // Each view lists only what its caller reaches, and reads as its owner because the policies on `resources` probe it.
    for name in RESIDUAL_VIEWS {
        for rule in ["owner_rights_view", "owner_rights_view_exposed"] {
            constrainer.allow_view(rule, table(name).with_schema("authz", false));
        }
    }
    // Deleting an owner deletes its children regardless of their individual policies.
    for (name, key) in OWNED_CHILDREN {
        constrainer.allow_referential_action(
            "cascade_into_row_level_security_table",
            table(name),
            key,
            ReferentialEvent::Delete,
        );
    }
    // Parent-key existence is accepted where authorization does not expose parent contents.
    for (name, key) in PARENT_KEYS {
        constrainer.allow_foreign_key("foreign_key_existence_oracle", table(name), key);
    }
    // The insert policies admit only rows the caller holds the authority to write, so it learns whether such a row exists.
    for (name, key) in INSERT_ONLY_KEYS {
        constrainer.allow_index("unique_key_existence_oracle", table(name), key);
    }
    for (name, key) in INSERT_ONLY_PARENTS {
        constrainer.allow_foreign_key("foreign_key_existence_oracle", table(name), key);
    }
    // A registration code is redeemed by its secret alone, and a repeated hash tells of a code only to who knows that hash.
    // An installation's namespace is a random UUID its client picks, and a repeated one tells of it only to who knows that UUID.
    for (name, key) in [
        (
            "app_registration_codes",
            "app_registration_codes_code_hash_key",
        ),
        (
            "app_installations",
            "app_installations_owned_namespace_id_key",
        ),
    ] {
        for rule in [
            "unique_key_existence_oracle",
            "unscoped_unique_constraint_on_row_level_security_table",
        ] {
            constrainer.allow_index(rule, table(name), key);
        }
    }
}
