use crate::{
    PgDieselDatabase,
    sqlippy::prelude::{Constrainer, DefaultConstrainer, ReferentialEvent, TargetName},
};

/// The policy of each layer table that belongs whole to one service role, which reads and writes every row (U2).
const SERVICE_POLICIES: &[(&str, &str)] = &[
    ("connetto_epoch", "connetto_epoch_sync_service"),
    ("connetto_writers", "connetto_writers_sync_service"),
    ("connetto_settlements", "connetto_settlements_sync_service"),
    (
        "connetto_session_writers",
        "connetto_session_writers_sync_service",
    ),
    (
        "connetto_courier_notices",
        "connetto_courier_notices_sync_service",
    ),
    (
        "connetto_sync_events",
        "connetto_sync_events_sync_service_insert",
    ),
    (
        "connetto_sync_event_writes",
        "connetto_sync_event_writes_sync_service_insert",
    ),
    (
        "connetto_sync_event_downloads",
        "connetto_sync_event_downloads_sync_service_insert",
    ),
    (
        "connetto_oplog_entries",
        "connetto_oplog_entries_log_service",
    ),
    (
        "connetto_oplog_commits",
        "connetto_oplog_commits_log_service",
    ),
    ("connetto_oplog_xids", "connetto_oplog_xids_log_service"),
    (
        "connetto_oplog_refusals",
        "connetto_oplog_refusals_log_service",
    ),
    ("connetto_oplog_rules", "connetto_oplog_rules_log_service"),
    (
        "connetto_durable_receipts",
        "connetto_durable_receipts_log_service",
    ),
    (
        "connetto_durable_instances",
        "connetto_durable_instances_log_service",
    ),
    (
        "connetto_durable_retirements",
        "connetto_durable_retirements_log_service",
    ),
    (
        "connetto_durable_unread_changes",
        "connetto_durable_unread_changes_log_service",
    ),
    (
        "connetto_durable_notified_changes",
        "connetto_durable_notified_changes_log_service",
    ),
    (
        "connetto_durable_failures",
        "connetto_durable_failures_log_service",
    ),
    (
        "connetto_file_manifests",
        "connetto_file_manifests_file_service",
    ),
    (
        "connetto_file_manifest_chunks",
        "connetto_file_manifest_chunks_file_service",
    ),
    ("connetto_file_chunks", "connetto_file_chunks_file_service"),
    (
        "connetto_file_traffic_days",
        "connetto_file_traffic_days_file_service",
    ),
];

/// Applies the connetto layer expectations recorded under U1 to U10.
pub(super) fn allow(constrainer: &mut DefaultConstrainer<PgDieselDatabase>) {
    let table = |name| TargetName::new(name, false);
    for &(policy_table, policy) in SERVICE_POLICIES {
        constrainer.allow_policy(
            "unconditional_client_write_policy",
            table(policy_table),
            policy,
        );
    }
    // Deleting a resource deletes its attachments, deleting an upload deletes its chunk list, and acknowledging a change deletes its notified mark
    for (child, key) in [
        (
            "connetto_file_attachments",
            "connetto_file_attachments_organization_namespace_id_organi_fkey",
        ),
        (
            "connetto_file_manifest_chunks",
            "connetto_file_manifest_chunks_manifest_id_fkey",
        ),
        (
            "connetto_durable_notified_changes",
            "connetto_durable_notified_changes_major_instance_fkey",
        ),
    ] {
        constrainer.allow_referential_action(
            "cascade_into_row_level_security_table",
            table(child),
            key,
            ReferentialEvent::Delete,
        );
    }
    // A caller attaches only to a resource it writes, and so reads, as with grants
    constrainer.allow_index(
        "unique_key_existence_oracle",
        table("connetto_file_attachments"),
        "connetto_file_attachments_pkey",
    );
    // Only the file service writes uploads, and an uploader arm opens only the upload's own state
    constrainer.allow_table(
        "unaudited_authority_table",
        table("connetto_file_manifests"),
    );
    // A number writer has no device key, so many rows hold NULL there
    constrainer.allow_table("nullable_unique_column", table("connetto_writers"));
    // The epoch is one row
    constrainer.allow_table("singular_table_name", table("connetto_epoch"));
    // One-row tables key on a true singleton, and the commit log and the waking-query receipts keep one row per major as their sibling log tables do
    for (key_table, column) in [
        ("connetto_epoch", "singleton"),
        ("connetto_policy_changes", "singleton"),
        ("connetto_oplog_commits", "major"),
        ("connetto_durable_receipts", "major"),
    ] {
        constrainer.allow_column("primary_key_not_named_id", table(key_table), column);
    }
    // An array column holds a collection, so its name is plural
    for column in ["binds", "tables"] {
        constrainer.allow_column(
            "plural_column_name",
            table("connetto_durable_instances"),
            column,
        );
    }
}
