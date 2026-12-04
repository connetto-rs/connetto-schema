use crate::sqlippy::prelude::{
    Constrainer, DefaultConstrainer, ParserDB, ReferentialEvent, TargetName,
};

const CALLER_HELPERS: &[&str] = &[
    "administered_teams",
    "blocking_organizations",
    "caller_namespace",
    "capped_kinds",
    "co_member_users",
    "founded_organizations",
    "granted_resources",
    "is_platform_operator",
    "member_organizations",
    "organization_resources_with",
    "organizations_reaching",
    "organizations_with",
    "pending_invitations",
    "publish_list_version",
    "redeem_registration_code",
    "residual_read_resources",
    "resources_with",
    "scope_allows",
    "sharable_grants",
    "sharable_resources",
    "team_admin_organizations",
    "visible_apps",
    "visible_installations",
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
        "resources",
        "resources_organization_namespace_id_organization_id_fkey",
    ),
    (
        "teams",
        "teams_organization_namespace_id_organization_id_fkey",
    ),
    (
        "team_members",
        "team_members_organization_namespace_id_organization_id_tea_fkey",
    ),
    (
        "team_members",
        "team_members_organization_namespace_id_organization_id_use_fkey",
    ),
];

/// Applies the caller-bound access and entity-lifetime contract.
pub(super) fn allow(constrainer: &mut DefaultConstrainer<ParserDB>) {
    let table = |name| TargetName::new(name, false);
    constrainer.allow_table("nullable_unique_column", table("memberships"));
    // Owner-rights helpers constrain their results and mutations to the bound caller.
    for name in CALLER_HELPERS {
        constrainer.allow_function(
            "exposed_definer_over_protected_table",
            table(name).with_schema("authz", false),
        );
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
    for (name, key) in [
        ("grants", "grants_pkey"),
        ("user_grants", "user_grants_pkey"),
    ] {
        constrainer.allow_index("unique_key_existence_oracle", table(name), key);
    }
}
