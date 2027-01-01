use crate::{
    PgDieselDatabase,
    sqlippy::prelude::{Constrainer, DefaultConstrainer, TargetName},
};

/// Applies the service authority expectations recorded under Q1 and Q7.
pub(super) fn allow(constrainer: &mut DefaultConstrainer<PgDieselDatabase>) {
    for function in [
        "account_events_for_session",
        "create_login_session",
        "delete_provider_tokens",
        "device_certificates_for_key",
        "device_enrolment",
        "device_enrolment_scopes",
        "devices_for_user",
        "enrol_device",
        "impose_platform_user_block",
        "issue_device_certificate",
        "lift_platform_user_block",
        "lock_login_session",
        "login_session",
        "login_sessions_of",
        "next_device_certificate_number",
        "platform_user_block",
        "provider_tokens",
        "purge_expired_claims",
        "purge_revoked_device_certificates",
        "record_account_event",
        "refresh_login_session",
        "renew_device",
        "revoke_device",
        "revoke_every_login_session",
        "revoke_login_session",
        "revoke_login_sessions",
        "revoked_device_certificates",
        "store_provider_tokens",
    ] {
        constrainer.allow_function(
            "exposed_definer_over_protected_table",
            TargetName::new(function, false).with_schema("authz", false),
        );
    }
    for function in [
        "devices_for_user",
        "lift_platform_user_block",
        "login_sessions_of",
        "platform_user_block",
    ] {
        constrainer.allow_function(
            "definer_takes_acting_user",
            TargetName::new(function, false).with_schema("authz", false),
        );
    }
    constrainer.allow_table(
        "definer_maintained_column_client_writable",
        TargetName::new("platform_user_blocks", false),
    );
}
