#![allow(
    ambiguous_glob_reexports,
    reason = "TableModel trait names can collide across tables"
)]
extern crate self as connetto_schema_sync;
/// The description of the workspace, which `synql` parses as a
/// `BaseWorkspace` to generate another schema on top of it.
pub const DESCRIPTION: &str = include_str!("../synql.toml");
/// The SQL this workspace applies on top of its base, without
/// the SQL of its base, or its whole schema without a base.
pub const SQL: &str = include_str!("../synql.sql");
pub const PUBLISHED_TABLES: &[&str] = &[
    "public.namespaces",
    "public.grantees",
    "public.users",
    "public.platform_operators",
    "public.organizations",
    "public.invitations",
    "public.memberships",
    "public.teams",
    "public.team_members",
    "public.resources",
    "public.savepoints",
    "public.proposals",
    "public.revisions",
    "public.submission_decisions",
    "public.grants",
    "public.user_grants",
    "public.share_links",
    "public.user_blocks",
    "public.apps",
    "public.app_wake_endpoints",
    "public.app_registration_codes",
    "public.app_list_versions",
    "public.app_list_entries",
    "public.app_installations",
    "public.installation_permissions",
    "public.installation_blocks",
    "public.installation_optional_tables",
    "public.agent_consents",
    "public.app_blocks",
    "public.audit_events",
    "public.platform_audit_events",
    "public.platform_user_blocks",
    "public.login_sessions",
    "public.login_provider_tokens",
    "public.device_enrolments",
    "public.device_enrolment_scopes",
    "public.device_certificates",
    "public.device_certificate_numbers",
    "public.revoked_device_certificates",
    "public.account_events",
    "public.connetto_policy_changes",
    "public.connetto_writers",
    "public.connetto_settlements",
    "public.connetto_sync_events",
    "public.connetto_sync_event_writes",
    "public.connetto_sync_event_downloads",
    "public.connetto_file_principal_keys",
    "public.connetto_file_attachments",
];
#[cfg(feature = "models")]
pub mod public_connetto_change_op {
    pub mod sql_types {
        #[derive(
            Debug,
            Clone,
            Copy,
            ::diesel::query_builder::QueryId,
            ::diesel::sql_types::SqlType
        )]
        #[diesel(postgres_type(name = "connetto_change_op", schema = "public"))]
        #[cfg_attr(feature = "sqlite", diesel(sqlite_type(name = "Text")))]
        pub struct ConnettoChangeOp;
    }
    #[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(::diesel::AsExpression, ::diesel::FromSqlRow)]
    #[diesel(sql_type = self::sql_types::ConnettoChangeOp)]
    pub enum ConnettoChangeOp {
        #[serde(rename = "insert")]
        Insert,
        #[serde(rename = "update")]
        Update,
        #[serde(rename = "delete")]
        Delete,
        #[serde(rename = "truncate")]
        Truncate,
        #[serde(rename = "refused")]
        Refused,
        #[serde(rename = "rules")]
        Rules,
    }
    impl ::diesel::serialize::ToSql<self::sql_types::ConnettoChangeOp, ::diesel::pg::Pg>
    for ConnettoChangeOp {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::pg::Pg>,
        ) -> ::diesel::serialize::Result {
            let label: &[u8] = match *self {
                Self::Insert => b"insert",
                Self::Update => b"update",
                Self::Delete => b"delete",
                Self::Truncate => b"truncate",
                Self::Refused => b"refused",
                Self::Rules => b"rules",
            };
            ::std::io::Write::write_all(out, label)?;
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    impl ::diesel::deserialize::FromSql<
        self::sql_types::ConnettoChangeOp,
        ::diesel::pg::Pg,
    > for ConnettoChangeOp {
        fn from_sql(
            value: ::diesel::pg::PgValue<'_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.as_bytes() {
                b"insert" => Ok(Self::Insert),
                b"update" => Ok(Self::Update),
                b"delete" => Ok(Self::Delete),
                b"truncate" => Ok(Self::Truncate),
                b"refused" => Ok(Self::Refused),
                b"rules" => Ok(Self::Rules),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {}",
                            "public.connetto_change_op", String::from_utf8_lossy(unknown)
                        )
                            .into(),
                    )
                }
            }
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::serialize::ToSql<
        self::sql_types::ConnettoChangeOp,
        ::diesel::sqlite::Sqlite,
    > for ConnettoChangeOp {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::sqlite::Sqlite>,
        ) -> ::diesel::serialize::Result {
            out.set_value(
                match *self {
                    Self::Insert => "insert",
                    Self::Update => "update",
                    Self::Delete => "delete",
                    Self::Truncate => "truncate",
                    Self::Refused => "refused",
                    Self::Rules => "rules",
                },
            );
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::deserialize::FromSql<
        self::sql_types::ConnettoChangeOp,
        ::diesel::sqlite::Sqlite,
    > for ConnettoChangeOp {
        fn from_sql(
            mut value: ::diesel::sqlite::SqliteValue<'_, '_, '_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.read_text() {
                "insert" => Ok(Self::Insert),
                "update" => Ok(Self::Update),
                "delete" => Ok(Self::Delete),
                "truncate" => Ok(Self::Truncate),
                "refused" => Ok(Self::Refused),
                "rules" => Ok(Self::Rules),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {unknown}",
                            "public.connetto_change_op"
                        )
                            .into(),
                    )
                }
            }
        }
    }
}
#[cfg(feature = "models")]
pub mod public_connetto_chunk_state {
    pub mod sql_types {
        #[derive(
            Debug,
            Clone,
            Copy,
            ::diesel::query_builder::QueryId,
            ::diesel::sql_types::SqlType
        )]
        #[diesel(postgres_type(name = "connetto_chunk_state", schema = "public"))]
        #[cfg_attr(feature = "sqlite", diesel(sqlite_type(name = "Text")))]
        pub struct ConnettoChunkState;
    }
    #[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(::diesel::AsExpression, ::diesel::FromSqlRow)]
    #[diesel(sql_type = self::sql_types::ConnettoChunkState)]
    pub enum ConnettoChunkState {
        #[serde(rename = "pending")]
        Pending,
        #[serde(rename = "stored")]
        Stored,
        #[serde(rename = "deleting")]
        Deleting,
    }
    impl ::diesel::serialize::ToSql<
        self::sql_types::ConnettoChunkState,
        ::diesel::pg::Pg,
    > for ConnettoChunkState {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::pg::Pg>,
        ) -> ::diesel::serialize::Result {
            let label: &[u8] = match *self {
                Self::Pending => b"pending",
                Self::Stored => b"stored",
                Self::Deleting => b"deleting",
            };
            ::std::io::Write::write_all(out, label)?;
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    impl ::diesel::deserialize::FromSql<
        self::sql_types::ConnettoChunkState,
        ::diesel::pg::Pg,
    > for ConnettoChunkState {
        fn from_sql(
            value: ::diesel::pg::PgValue<'_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.as_bytes() {
                b"pending" => Ok(Self::Pending),
                b"stored" => Ok(Self::Stored),
                b"deleting" => Ok(Self::Deleting),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {}",
                            "public.connetto_chunk_state",
                            String::from_utf8_lossy(unknown)
                        )
                            .into(),
                    )
                }
            }
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::serialize::ToSql<
        self::sql_types::ConnettoChunkState,
        ::diesel::sqlite::Sqlite,
    > for ConnettoChunkState {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::sqlite::Sqlite>,
        ) -> ::diesel::serialize::Result {
            out.set_value(
                match *self {
                    Self::Pending => "pending",
                    Self::Stored => "stored",
                    Self::Deleting => "deleting",
                },
            );
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::deserialize::FromSql<
        self::sql_types::ConnettoChunkState,
        ::diesel::sqlite::Sqlite,
    > for ConnettoChunkState {
        fn from_sql(
            mut value: ::diesel::sqlite::SqliteValue<'_, '_, '_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.read_text() {
                "pending" => Ok(Self::Pending),
                "stored" => Ok(Self::Stored),
                "deleting" => Ok(Self::Deleting),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {unknown}",
                            "public.connetto_chunk_state"
                        )
                            .into(),
                    )
                }
            }
        }
    }
}
#[cfg(feature = "models")]
pub mod public_connetto_retirement_cause {
    pub mod sql_types {
        #[derive(
            Debug,
            Clone,
            Copy,
            ::diesel::query_builder::QueryId,
            ::diesel::sql_types::SqlType
        )]
        #[diesel(postgres_type(name = "connetto_retirement_cause", schema = "public"))]
        #[cfg_attr(feature = "sqlite", diesel(sqlite_type(name = "Text")))]
        pub struct ConnettoRetirementCause;
    }
    #[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(::diesel::AsExpression, ::diesel::FromSqlRow)]
    #[diesel(sql_type = self::sql_types::ConnettoRetirementCause)]
    pub enum ConnettoRetirementCause {
        #[serde(rename = "context")]
        Context,
        #[serde(rename = "feed_gap")]
        FeedGap,
        #[serde(rename = "denied")]
        Denied,
        #[serde(rename = "operator")]
        Operator,
        #[serde(rename = "engine")]
        Engine,
        #[serde(rename = "table_refused")]
        TableRefused,
        #[serde(rename = "policies_changed")]
        PoliciesChanged,
        #[serde(rename = "released")]
        Released,
        #[serde(rename = "replaced")]
        Replaced,
        #[serde(rename = "kept")]
        Kept,
    }
    impl ::diesel::serialize::ToSql<
        self::sql_types::ConnettoRetirementCause,
        ::diesel::pg::Pg,
    > for ConnettoRetirementCause {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::pg::Pg>,
        ) -> ::diesel::serialize::Result {
            let label: &[u8] = match *self {
                Self::Context => b"context",
                Self::FeedGap => b"feed_gap",
                Self::Denied => b"denied",
                Self::Operator => b"operator",
                Self::Engine => b"engine",
                Self::TableRefused => b"table_refused",
                Self::PoliciesChanged => b"policies_changed",
                Self::Released => b"released",
                Self::Replaced => b"replaced",
                Self::Kept => b"kept",
            };
            ::std::io::Write::write_all(out, label)?;
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    impl ::diesel::deserialize::FromSql<
        self::sql_types::ConnettoRetirementCause,
        ::diesel::pg::Pg,
    > for ConnettoRetirementCause {
        fn from_sql(
            value: ::diesel::pg::PgValue<'_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.as_bytes() {
                b"context" => Ok(Self::Context),
                b"feed_gap" => Ok(Self::FeedGap),
                b"denied" => Ok(Self::Denied),
                b"operator" => Ok(Self::Operator),
                b"engine" => Ok(Self::Engine),
                b"table_refused" => Ok(Self::TableRefused),
                b"policies_changed" => Ok(Self::PoliciesChanged),
                b"released" => Ok(Self::Released),
                b"replaced" => Ok(Self::Replaced),
                b"kept" => Ok(Self::Kept),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {}",
                            "public.connetto_retirement_cause",
                            String::from_utf8_lossy(unknown)
                        )
                            .into(),
                    )
                }
            }
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::serialize::ToSql<
        self::sql_types::ConnettoRetirementCause,
        ::diesel::sqlite::Sqlite,
    > for ConnettoRetirementCause {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::sqlite::Sqlite>,
        ) -> ::diesel::serialize::Result {
            out.set_value(
                match *self {
                    Self::Context => "context",
                    Self::FeedGap => "feed_gap",
                    Self::Denied => "denied",
                    Self::Operator => "operator",
                    Self::Engine => "engine",
                    Self::TableRefused => "table_refused",
                    Self::PoliciesChanged => "policies_changed",
                    Self::Released => "released",
                    Self::Replaced => "replaced",
                    Self::Kept => "kept",
                },
            );
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::deserialize::FromSql<
        self::sql_types::ConnettoRetirementCause,
        ::diesel::sqlite::Sqlite,
    > for ConnettoRetirementCause {
        fn from_sql(
            mut value: ::diesel::sqlite::SqliteValue<'_, '_, '_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.read_text() {
                "context" => Ok(Self::Context),
                "feed_gap" => Ok(Self::FeedGap),
                "denied" => Ok(Self::Denied),
                "operator" => Ok(Self::Operator),
                "engine" => Ok(Self::Engine),
                "table_refused" => Ok(Self::TableRefused),
                "policies_changed" => Ok(Self::PoliciesChanged),
                "released" => Ok(Self::Released),
                "replaced" => Ok(Self::Replaced),
                "kept" => Ok(Self::Kept),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {unknown}",
                            "public.connetto_retirement_cause"
                        )
                            .into(),
                    )
                }
            }
        }
    }
}
#[cfg(feature = "models")]
pub mod public_connetto_settle_outcome {
    pub mod sql_types {
        #[derive(
            Debug,
            Clone,
            Copy,
            ::diesel::query_builder::QueryId,
            ::diesel::sql_types::SqlType
        )]
        #[diesel(postgres_type(name = "connetto_settle_outcome", schema = "public"))]
        #[cfg_attr(feature = "sqlite", diesel(sqlite_type(name = "Text")))]
        pub struct ConnettoSettleOutcome;
    }
    #[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(::diesel::AsExpression, ::diesel::FromSqlRow)]
    #[diesel(sql_type = self::sql_types::ConnettoSettleOutcome)]
    pub enum ConnettoSettleOutcome {
        #[serde(rename = "applied")]
        Applied,
        #[serde(rename = "rejected")]
        Rejected,
        #[serde(rename = "conflict")]
        Conflict,
    }
    impl ::diesel::serialize::ToSql<
        self::sql_types::ConnettoSettleOutcome,
        ::diesel::pg::Pg,
    > for ConnettoSettleOutcome {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::pg::Pg>,
        ) -> ::diesel::serialize::Result {
            let label: &[u8] = match *self {
                Self::Applied => b"applied",
                Self::Rejected => b"rejected",
                Self::Conflict => b"conflict",
            };
            ::std::io::Write::write_all(out, label)?;
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    impl ::diesel::deserialize::FromSql<
        self::sql_types::ConnettoSettleOutcome,
        ::diesel::pg::Pg,
    > for ConnettoSettleOutcome {
        fn from_sql(
            value: ::diesel::pg::PgValue<'_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.as_bytes() {
                b"applied" => Ok(Self::Applied),
                b"rejected" => Ok(Self::Rejected),
                b"conflict" => Ok(Self::Conflict),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {}",
                            "public.connetto_settle_outcome",
                            String::from_utf8_lossy(unknown)
                        )
                            .into(),
                    )
                }
            }
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::serialize::ToSql<
        self::sql_types::ConnettoSettleOutcome,
        ::diesel::sqlite::Sqlite,
    > for ConnettoSettleOutcome {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::sqlite::Sqlite>,
        ) -> ::diesel::serialize::Result {
            out.set_value(
                match *self {
                    Self::Applied => "applied",
                    Self::Rejected => "rejected",
                    Self::Conflict => "conflict",
                },
            );
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::deserialize::FromSql<
        self::sql_types::ConnettoSettleOutcome,
        ::diesel::sqlite::Sqlite,
    > for ConnettoSettleOutcome {
        fn from_sql(
            mut value: ::diesel::sqlite::SqliteValue<'_, '_, '_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.read_text() {
                "applied" => Ok(Self::Applied),
                "rejected" => Ok(Self::Rejected),
                "conflict" => Ok(Self::Conflict),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {unknown}",
                            "public.connetto_settle_outcome"
                        )
                            .into(),
                    )
                }
            }
        }
    }
}
#[cfg(feature = "models")]
pub mod public_connetto_settle_path {
    pub mod sql_types {
        #[derive(
            Debug,
            Clone,
            Copy,
            ::diesel::query_builder::QueryId,
            ::diesel::sql_types::SqlType
        )]
        #[diesel(postgres_type(name = "connetto_settle_path", schema = "public"))]
        #[cfg_attr(feature = "sqlite", diesel(sqlite_type(name = "Text")))]
        pub struct ConnettoSettlePath;
    }
    #[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(::diesel::AsExpression, ::diesel::FromSqlRow)]
    #[diesel(sql_type = self::sql_types::ConnettoSettlePath)]
    pub enum ConnettoSettlePath {
        #[serde(rename = "direct")]
        Direct,
        #[serde(rename = "restore")]
        Restore,
        #[serde(rename = "courier")]
        Courier,
    }
    impl ::diesel::serialize::ToSql<
        self::sql_types::ConnettoSettlePath,
        ::diesel::pg::Pg,
    > for ConnettoSettlePath {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::pg::Pg>,
        ) -> ::diesel::serialize::Result {
            let label: &[u8] = match *self {
                Self::Direct => b"direct",
                Self::Restore => b"restore",
                Self::Courier => b"courier",
            };
            ::std::io::Write::write_all(out, label)?;
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    impl ::diesel::deserialize::FromSql<
        self::sql_types::ConnettoSettlePath,
        ::diesel::pg::Pg,
    > for ConnettoSettlePath {
        fn from_sql(
            value: ::diesel::pg::PgValue<'_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.as_bytes() {
                b"direct" => Ok(Self::Direct),
                b"restore" => Ok(Self::Restore),
                b"courier" => Ok(Self::Courier),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {}",
                            "public.connetto_settle_path",
                            String::from_utf8_lossy(unknown)
                        )
                            .into(),
                    )
                }
            }
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::serialize::ToSql<
        self::sql_types::ConnettoSettlePath,
        ::diesel::sqlite::Sqlite,
    > for ConnettoSettlePath {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::sqlite::Sqlite>,
        ) -> ::diesel::serialize::Result {
            out.set_value(
                match *self {
                    Self::Direct => "direct",
                    Self::Restore => "restore",
                    Self::Courier => "courier",
                },
            );
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::deserialize::FromSql<
        self::sql_types::ConnettoSettlePath,
        ::diesel::sqlite::Sqlite,
    > for ConnettoSettlePath {
        fn from_sql(
            mut value: ::diesel::sqlite::SqliteValue<'_, '_, '_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.read_text() {
                "direct" => Ok(Self::Direct),
                "restore" => Ok(Self::Restore),
                "courier" => Ok(Self::Courier),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {unknown}",
                            "public.connetto_settle_path"
                        )
                            .into(),
                    )
                }
            }
        }
    }
}
#[cfg(feature = "models")]
pub mod public_connetto_sync_operation {
    pub mod sql_types {
        #[derive(
            Debug,
            Clone,
            Copy,
            ::diesel::query_builder::QueryId,
            ::diesel::sql_types::SqlType
        )]
        #[diesel(postgres_type(name = "connetto_sync_operation", schema = "public"))]
        #[cfg_attr(feature = "sqlite", diesel(sqlite_type(name = "Text")))]
        pub struct ConnettoSyncOperation;
    }
    #[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(::diesel::AsExpression, ::diesel::FromSqlRow)]
    #[diesel(sql_type = self::sql_types::ConnettoSyncOperation)]
    pub enum ConnettoSyncOperation {
        #[serde(rename = "write_forked")]
        WriteForked,
        #[serde(rename = "write_redelivered")]
        WriteRedelivered,
        #[serde(rename = "write_couriered")]
        WriteCouriered,
        #[serde(rename = "data_downloaded")]
        DataDownloaded,
        #[serde(rename = "data_erased")]
        DataErased,
        #[serde(rename = "content_carried")]
        ContentCarried,
    }
    impl ::diesel::serialize::ToSql<
        self::sql_types::ConnettoSyncOperation,
        ::diesel::pg::Pg,
    > for ConnettoSyncOperation {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::pg::Pg>,
        ) -> ::diesel::serialize::Result {
            let label: &[u8] = match *self {
                Self::WriteForked => b"write_forked",
                Self::WriteRedelivered => b"write_redelivered",
                Self::WriteCouriered => b"write_couriered",
                Self::DataDownloaded => b"data_downloaded",
                Self::DataErased => b"data_erased",
                Self::ContentCarried => b"content_carried",
            };
            ::std::io::Write::write_all(out, label)?;
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    impl ::diesel::deserialize::FromSql<
        self::sql_types::ConnettoSyncOperation,
        ::diesel::pg::Pg,
    > for ConnettoSyncOperation {
        fn from_sql(
            value: ::diesel::pg::PgValue<'_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.as_bytes() {
                b"write_forked" => Ok(Self::WriteForked),
                b"write_redelivered" => Ok(Self::WriteRedelivered),
                b"write_couriered" => Ok(Self::WriteCouriered),
                b"data_downloaded" => Ok(Self::DataDownloaded),
                b"data_erased" => Ok(Self::DataErased),
                b"content_carried" => Ok(Self::ContentCarried),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {}",
                            "public.connetto_sync_operation",
                            String::from_utf8_lossy(unknown)
                        )
                            .into(),
                    )
                }
            }
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::serialize::ToSql<
        self::sql_types::ConnettoSyncOperation,
        ::diesel::sqlite::Sqlite,
    > for ConnettoSyncOperation {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::sqlite::Sqlite>,
        ) -> ::diesel::serialize::Result {
            out.set_value(
                match *self {
                    Self::WriteForked => "write_forked",
                    Self::WriteRedelivered => "write_redelivered",
                    Self::WriteCouriered => "write_couriered",
                    Self::DataDownloaded => "data_downloaded",
                    Self::DataErased => "data_erased",
                    Self::ContentCarried => "content_carried",
                },
            );
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::deserialize::FromSql<
        self::sql_types::ConnettoSyncOperation,
        ::diesel::sqlite::Sqlite,
    > for ConnettoSyncOperation {
        fn from_sql(
            mut value: ::diesel::sqlite::SqliteValue<'_, '_, '_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.read_text() {
                "write_forked" => Ok(Self::WriteForked),
                "write_redelivered" => Ok(Self::WriteRedelivered),
                "write_couriered" => Ok(Self::WriteCouriered),
                "data_downloaded" => Ok(Self::DataDownloaded),
                "data_erased" => Ok(Self::DataErased),
                "content_carried" => Ok(Self::ContentCarried),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {unknown}",
                            "public.connetto_sync_operation"
                        )
                            .into(),
                    )
                }
            }
        }
    }
}
#[cfg(feature = "models")]
pub mod connetto_courier_notices_model {
    #[derive(Clone, Debug, Hash, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Outcomes of couriered writes awaiting acknowledgement by their author.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[table_model(surrogate_key)]
    #[diesel(table_name = connetto_courier_notices)]
    pub struct ConnettoCourierNotice {
        ///Database-generated notice identifier.
        id: i64,
        ///Author of the couriered write.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        user_id: ::rosetta_uuid::Uuid,
        ///Account that couriered the write.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        courier_user_id: ::rosetta_uuid::Uuid,
        ///32-byte identifier of the author's device key.
        device_key: Vec<u8>,
        ///Positive sequence of the couriered write.
        seq: i64,
        ///Answer the server gave the couriered write.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema_sync::public_connetto_settle_outcome::sql_types::ConnettoSettleOutcome
        )]
        outcome: ::connetto_schema_sync::public_connetto_settle_outcome::ConnettoSettleOutcome,
        ///JSON object detailing a rejection or a conflict, `NULL` for an applied write.
        #[diesel(sql_type = ::diesel::sql_types::Jsonb)]
        detail: Option<::serde_json::Value>,
    }
    impl ::diesel_builders::ValidateColumn<connetto_courier_notices::device_key>
    for <connetto_courier_notices::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(device_key: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if device_key.len() != 32usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_courier_notices::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::connetto_courier_notices::device_key::NAME],
                        "octet_length(device_key) = 32",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_courier_notices::seq>
    for <connetto_courier_notices::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(seq: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if seq <= &0i64 {
                return Err(
                    ::validation_errors::ValidationError::strictly_greater_than_value(
                        <crate::connetto_courier_notices::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_courier_notices::seq::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_courier_notices::detail>
    for <connetto_courier_notices::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(detail: &::serde_json::Value) -> Result<(), Self::Error> {
            use diesel::Column;
            if (match detail {
                ::serde_json::Value::Null => "null",
                ::serde_json::Value::Bool(_) => "boolean",
                ::serde_json::Value::Number(_) => "number",
                ::serde_json::Value::String(_) => "string",
                ::serde_json::Value::Array(_) => "array",
                ::serde_json::Value::Object(_) => "object",
            }) != "object"
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_courier_notices::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::connetto_courier_notices::detail::NAME],
                        "jsonb_typeof(detail) = 'object'::TEXT",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateRecord<connetto_courier_notices::table>
    for <connetto_courier_notices::table as ::diesel_builders::TableExt>::NewValues {
        #[inline]
        fn validate_record(&self) -> Result<(), ::validation_errors::ValidationError> {
            use diesel::Column;
            if let (Some(outcome), Some(detail)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_courier_notices::outcome,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_courier_notices::detail,
                >>::may_get_column_ref(self),
            )
                && (*outcome
                    == ::connetto_schema_sync::public_connetto_settle_outcome::ConnettoSettleOutcome::Applied)
                    != detail.as_ref().is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_courier_notices::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_courier_notices::outcome::NAME,
                            crate::connetto_courier_notices::detail::NAME,
                        ],
                        "(outcome = 'applied'::connetto_settle_outcome) = (detail IS NULL)",
                    ),
                );
            }
            Ok(())
        }
    }
}
#[cfg(feature = "models")]
pub use connetto_courier_notices_model::*;
#[cfg(feature = "models")]
pub mod connetto_durable_failures_model {
    #[derive(Clone, Debug, Hash, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Failure that ended a waking query's wake guarantee.
    #[table_model(ancestors(connetto_schema_sync::connetto_durable_instances))]
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(major, instance))]
    #[table_model(
        foreign_key(
            (major, instance),
            (
                ::connetto_schema_sync::connetto_durable_instances::major,
                ::connetto_schema_sync::connetto_durable_instances::instance
            )
        )
    )]
    #[diesel(table_name = connetto_durable_failures)]
    pub struct ConnettoDurableFailure {
        ///Schema major whose engine recorded the failure.
        major: i64,
        ///Engine instance identifier.
        #[infallible]
        instance: i64,
        ///Commit position of the failing transaction.
        #[infallible]
        at_lsn: i64,
        ///Transaction identifier of the failing transaction.
        #[infallible]
        at_xid: i64,
        ///Commit position of the last boundary the query answered exactly.
        #[infallible]
        last_valid_lsn: i64,
        ///Transaction identifier of the last boundary the query answered exactly.
        #[infallible]
        last_valid_xid: i64,
        ///Encoded failure cause.
        #[infallible]
        #[diesel(sql_type = ::diesel::sql_types::Jsonb)]
        cause: ::serde_json::Value,
    }
    impl ::diesel_builders::ValidateColumn<connetto_durable_failures::major>
    for <connetto_durable_failures::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(major: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if major <= &0i64 {
                return Err(
                    ::validation_errors::ValidationError::strictly_greater_than_value(
                        <crate::connetto_durable_failures::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_durable_failures::major::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::GetColumn<
        connetto_schema_sync::connetto_durable_instances::major,
    > for ConnettoDurableFailure {
        fn get_column_ref(
            &self,
        ) -> &<connetto_durable_failures::major as ::diesel_builders::ColumnTyped>::ColumnType {
            &self.major
        }
    }
    impl ::diesel_builders::GetColumn<
        connetto_schema_sync::connetto_durable_instances::instance,
    > for ConnettoDurableFailure {
        fn get_column_ref(
            &self,
        ) -> &<connetto_durable_failures::instance as ::diesel_builders::ColumnTyped>::ColumnType {
            &self.instance
        }
    }
    impl ConnettoDurableFailure {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> ConnettoDurableFailureKey {
            ConnettoDurableFailureKey {
                major: self.major,
                instance: self.instance,
            }
        }
    }
    ///The primary key of a row of `connetto_durable_failures`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct ConnettoDurableFailureKey {
        ///The `major` column of the key.
        pub major: i64,
        ///The `instance` column of the key.
        pub instance: i64,
    }
    ///Sets the primary key of a `connetto_durable_failures` row from one key on its builder.
    pub trait SetConnettoDurableFailureKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: ConnettoDurableFailureKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: ConnettoDurableFailureKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetConnettoDurableFailureKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_durable_failures::table>
            + ::diesel_builders::SetColumn<connetto_durable_failures::major>
            + ::diesel_builders::SetColumn<connetto_durable_failures::instance>
            + ::diesel_builders::SetColumn<
                ::connetto_schema_sync::connetto_durable_instances::major,
            >
            + ::diesel_builders::SetColumn<
                ::connetto_schema_sync::connetto_durable_instances::instance,
            >,
    {
        #[inline]
        fn key_ref(&mut self, key: ConnettoDurableFailureKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                connetto_durable_failures::major,
            >::set_column(self, key.major);
            ::diesel_builders::SetColumn::<
                connetto_durable_failures::instance,
            >::set_column(self, key.instance);
            ::diesel_builders::SetColumn::<
                ::connetto_schema_sync::connetto_durable_instances::major,
            >::set_column(self, key.major);
            ::diesel_builders::SetColumn::<
                ::connetto_schema_sync::connetto_durable_instances::instance,
            >::set_column(self, key.instance);
            self
        }
    }
    ///Checks and sets the primary key of a `connetto_durable_failures` row from one key on its builder.
    pub trait TrySetConnettoDurableFailureKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: ConnettoDurableFailureKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: ConnettoDurableFailureKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetConnettoDurableFailureKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_durable_failures::table>
            + ::diesel_builders::TrySetColumn<connetto_durable_failures::major>
            + ::diesel_builders::TrySetColumn<connetto_durable_failures::instance>
            + ::diesel_builders::TrySetColumn<
                ::connetto_schema_sync::connetto_durable_instances::major,
            >
            + ::diesel_builders::TrySetColumn<
                ::connetto_schema_sync::connetto_durable_instances::instance,
            >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_durable_failures::major,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_durable_failures::instance,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                ::connetto_schema_sync::connetto_durable_instances::major,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                ::connetto_schema_sync::connetto_durable_instances::instance,
            >>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: ConnettoDurableFailureKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                connetto_durable_failures::major,
            >::try_set_column(self, key.major)?;
            ::diesel_builders::TrySetColumn::<
                connetto_durable_failures::instance,
            >::try_set_column(self, key.instance)?;
            ::diesel_builders::TrySetColumn::<
                ::connetto_schema_sync::connetto_durable_instances::major,
            >::try_set_column(self, key.major)?;
            ::diesel_builders::TrySetColumn::<
                ::connetto_schema_sync::connetto_durable_instances::instance,
            >::try_set_column(self, key.instance)?;
            Ok(self)
        }
    }
    impl From<ConnettoDurableFailureKey>
    for ::connetto_schema_sync::ConnettoDurableInstanceKey {
        #[inline]
        fn from(key: ConnettoDurableFailureKey) -> Self {
            Self {
                major: key.major,
                instance: key.instance,
            }
        }
    }
    impl ::diesel::expression_methods::EqAll<ConnettoDurableFailureKey>
    for (connetto_durable_failures::major, connetto_durable_failures::instance) {
        type Output = <(
            connetto_durable_failures::major,
            connetto_durable_failures::instance,
        ) as ::diesel::expression_methods::EqAll<(i64, i64)>>::Output;
        #[inline]
        fn eq_all(self, key: ConnettoDurableFailureKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(self, (key.major, key.instance))
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        connetto_durable_failures, ::connetto_schema_sync::connetto_durable_instances
    );
}
#[cfg(feature = "models")]
pub use connetto_durable_failures_model::*;
#[cfg(feature = "models")]
pub mod connetto_durable_instances_model {
    #[derive(Clone, Debug, Hash, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Waking queries each major's engine admitted, live or retired.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(major, instance))]
    #[diesel(table_name = connetto_durable_instances)]
    pub struct ConnettoDurableInstance {
        ///Schema major whose engine admitted the query.
        major: i64,
        ///Engine instance identifier.
        #[infallible]
        instance: i64,
        ///Session that registered the query.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        owner: ::rosetta_uuid::Uuid,
        ///Declared name of the query.
        name: String,
        ///Declared SQL of the query.
        query: String,
        ///Declared bind values of the query.
        #[infallible]
        #[diesel(sql_type = ::diesel::sql_types::Jsonb)]
        binds: ::serde_json::Value,
        ///Declared alert of the query.
        #[infallible]
        #[diesel(sql_type = ::diesel::sql_types::Jsonb)]
        alert: ::serde_json::Value,
        ///Tables the query reads under its owner's policies.
        #[infallible]
        tables: Vec<String>,
        ///Admission time, defaulting to the current transaction time.
        #[table_model(database_default)]
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        registered_at: ::rosetta_utc::TimestampUTC,
    }
    impl ::diesel_builders::ValidateColumn<connetto_durable_instances::major>
    for <connetto_durable_instances::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(major: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if major <= &0i64 {
                return Err(
                    ::validation_errors::ValidationError::strictly_greater_than_value(
                        <crate::connetto_durable_instances::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_durable_instances::major::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_durable_instances::name>
    for <connetto_durable_instances::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(name: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if name.is_empty() {
                return Err(
                    ::validation_errors::ValidationError::empty(
                        <crate::connetto_durable_instances::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_durable_instances::name::NAME,
                    ),
                );
            }
            if name.chars().count() > 256usize {
                return Err(
                    ::validation_errors::ValidationError::exceeds_max_length(
                        <crate::connetto_durable_instances::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_durable_instances::name::NAME,
                        256usize,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_durable_instances::query>
    for <connetto_durable_instances::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(query: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if query.is_empty() {
                return Err(
                    ::validation_errors::ValidationError::empty(
                        <crate::connetto_durable_instances::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_durable_instances::query::NAME,
                    ),
                );
            }
            if query.chars().count() > 65536usize {
                return Err(
                    ::validation_errors::ValidationError::exceeds_max_length(
                        <crate::connetto_durable_instances::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_durable_instances::query::NAME,
                        65536usize,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ConnettoDurableInstance {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> ConnettoDurableInstanceKey {
            ConnettoDurableInstanceKey {
                major: self.major,
                instance: self.instance,
            }
        }
    }
    ///The primary key of a row of `connetto_durable_instances`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct ConnettoDurableInstanceKey {
        ///The `major` column of the key.
        pub major: i64,
        ///The `instance` column of the key.
        pub instance: i64,
    }
    ///Sets the primary key of a `connetto_durable_instances` row from one key on its builder.
    pub trait SetConnettoDurableInstanceKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: ConnettoDurableInstanceKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: ConnettoDurableInstanceKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetConnettoDurableInstanceKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_durable_instances::table>
            + ::diesel_builders::SetColumn<connetto_durable_instances::major>
            + ::diesel_builders::SetColumn<connetto_durable_instances::instance>,
    {
        #[inline]
        fn key_ref(&mut self, key: ConnettoDurableInstanceKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                connetto_durable_instances::major,
            >::set_column(self, key.major);
            ::diesel_builders::SetColumn::<
                connetto_durable_instances::instance,
            >::set_column(self, key.instance);
            self
        }
    }
    ///Checks and sets the primary key of a `connetto_durable_instances` row from one key on its builder.
    pub trait TrySetConnettoDurableInstanceKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: ConnettoDurableInstanceKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: ConnettoDurableInstanceKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetConnettoDurableInstanceKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_durable_instances::table>
            + ::diesel_builders::TrySetColumn<connetto_durable_instances::major>
            + ::diesel_builders::TrySetColumn<connetto_durable_instances::instance>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_durable_instances::major,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_durable_instances::instance,
            >>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: ConnettoDurableInstanceKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                connetto_durable_instances::major,
            >::try_set_column(self, key.major)?;
            ::diesel_builders::TrySetColumn::<
                connetto_durable_instances::instance,
            >::try_set_column(self, key.instance)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<ConnettoDurableInstanceKey>
    for (connetto_durable_instances::major, connetto_durable_instances::instance) {
        type Output = <(
            connetto_durable_instances::major,
            connetto_durable_instances::instance,
        ) as ::diesel::expression_methods::EqAll<(i64, i64)>>::Output;
        #[inline]
        fn eq_all(self, key: ConnettoDurableInstanceKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(self, (key.major, key.instance))
        }
    }
}
#[cfg(feature = "models")]
pub use connetto_durable_instances_model::*;
#[cfg(feature = "models")]
pub mod connetto_durable_receipts_model {
    #[derive(Clone, Debug, Hash, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Current receipt of each major's waking-query engine, one row per major.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(major))]
    #[diesel(table_name = connetto_durable_receipts)]
    pub struct ConnettoDurableReceipt {
        ///Schema major whose engine stored the receipt.
        major: i64,
        ///Revision the next receipt replaces.
        revision: i64,
        ///Commit position of the receipt's boundary.
        #[infallible]
        commit_lsn: i64,
        ///Transaction identifier of the receipt's boundary, zero before a commit.
        #[infallible]
        xid: i64,
        ///Encoded engine state.
        #[infallible]
        checkpoint: Vec<u8>,
        ///Operation the receipt stored, or `NULL` for an installed engine.
        #[infallible]
        #[diesel(sql_type = ::diesel::sql_types::Jsonb)]
        operation: Option<::serde_json::Value>,
        ///Source generation the engine follows.
        #[infallible]
        source: Vec<u8>,
        ///Authority revision the engine judges by.
        #[infallible]
        authority: Vec<u8>,
    }
    impl ::diesel_builders::ValidateColumn<connetto_durable_receipts::major>
    for <connetto_durable_receipts::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(major: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if major <= &0i64 {
                return Err(
                    ::validation_errors::ValidationError::strictly_greater_than_value(
                        <crate::connetto_durable_receipts::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_durable_receipts::major::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_durable_receipts::revision>
    for <connetto_durable_receipts::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(revision: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if revision < &0i64 {
                return Err(
                    ::validation_errors::ValidationError::greater_than_value(
                        <crate::connetto_durable_receipts::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_durable_receipts::revision::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
}
#[cfg(feature = "models")]
pub use connetto_durable_receipts_model::*;
#[cfg(feature = "models")]
pub mod connetto_durable_retirements_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Retirement of an admitted waking query.
    #[table_model(ancestors(connetto_schema_sync::connetto_durable_instances))]
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(major, instance))]
    #[table_model(
        foreign_key(
            (major, instance),
            (
                ::connetto_schema_sync::connetto_durable_instances::major,
                ::connetto_schema_sync::connetto_durable_instances::instance
            )
        )
    )]
    #[diesel(table_name = connetto_durable_retirements)]
    pub struct ConnettoDurableRetirement {
        ///Schema major whose engine retired the query.
        major: i64,
        ///Engine instance identifier.
        #[infallible]
        instance: i64,
        ///Retirement time stamped by the database.
        #[table_model(generated)]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        retired_at: ::rosetta_utc::TimestampUTC,
        ///Cause that retired the query.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema_sync::public_connetto_retirement_cause::sql_types::ConnettoRetirementCause
        )]
        cause: ::connetto_schema_sync::public_connetto_retirement_cause::ConnettoRetirementCause,
    }
    impl ::diesel_builders::ValidateColumn<connetto_durable_retirements::major>
    for <connetto_durable_retirements::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(major: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if major <= &0i64 {
                return Err(
                    ::validation_errors::ValidationError::strictly_greater_than_value(
                        <crate::connetto_durable_retirements::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_durable_retirements::major::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::GetColumn<
        connetto_schema_sync::connetto_durable_instances::major,
    > for ConnettoDurableRetirement {
        fn get_column_ref(
            &self,
        ) -> &<connetto_durable_retirements::major as ::diesel_builders::ColumnTyped>::ColumnType {
            &self.major
        }
    }
    impl ::diesel_builders::GetColumn<
        connetto_schema_sync::connetto_durable_instances::instance,
    > for ConnettoDurableRetirement {
        fn get_column_ref(
            &self,
        ) -> &<connetto_durable_retirements::instance as ::diesel_builders::ColumnTyped>::ColumnType {
            &self.instance
        }
    }
    impl ConnettoDurableRetirement {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> ConnettoDurableRetirementKey {
            ConnettoDurableRetirementKey {
                major: self.major,
                instance: self.instance,
            }
        }
    }
    ///The primary key of a row of `connetto_durable_retirements`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct ConnettoDurableRetirementKey {
        ///The `major` column of the key.
        pub major: i64,
        ///The `instance` column of the key.
        pub instance: i64,
    }
    ///Sets the primary key of a `connetto_durable_retirements` row from one key on its builder.
    pub trait SetConnettoDurableRetirementKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: ConnettoDurableRetirementKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: ConnettoDurableRetirementKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetConnettoDurableRetirementKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_durable_retirements::table>
            + ::diesel_builders::SetColumn<connetto_durable_retirements::major>
            + ::diesel_builders::SetColumn<connetto_durable_retirements::instance>
            + ::diesel_builders::SetColumn<
                ::connetto_schema_sync::connetto_durable_instances::major,
            >
            + ::diesel_builders::SetColumn<
                ::connetto_schema_sync::connetto_durable_instances::instance,
            >,
    {
        #[inline]
        fn key_ref(&mut self, key: ConnettoDurableRetirementKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                connetto_durable_retirements::major,
            >::set_column(self, key.major);
            ::diesel_builders::SetColumn::<
                connetto_durable_retirements::instance,
            >::set_column(self, key.instance);
            ::diesel_builders::SetColumn::<
                ::connetto_schema_sync::connetto_durable_instances::major,
            >::set_column(self, key.major);
            ::diesel_builders::SetColumn::<
                ::connetto_schema_sync::connetto_durable_instances::instance,
            >::set_column(self, key.instance);
            self
        }
    }
    ///Checks and sets the primary key of a `connetto_durable_retirements` row from one key on its builder.
    pub trait TrySetConnettoDurableRetirementKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: ConnettoDurableRetirementKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: ConnettoDurableRetirementKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetConnettoDurableRetirementKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_durable_retirements::table>
            + ::diesel_builders::TrySetColumn<connetto_durable_retirements::major>
            + ::diesel_builders::TrySetColumn<connetto_durable_retirements::instance>
            + ::diesel_builders::TrySetColumn<
                ::connetto_schema_sync::connetto_durable_instances::major,
            >
            + ::diesel_builders::TrySetColumn<
                ::connetto_schema_sync::connetto_durable_instances::instance,
            >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_durable_retirements::major,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_durable_retirements::instance,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                ::connetto_schema_sync::connetto_durable_instances::major,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                ::connetto_schema_sync::connetto_durable_instances::instance,
            >>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: ConnettoDurableRetirementKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                connetto_durable_retirements::major,
            >::try_set_column(self, key.major)?;
            ::diesel_builders::TrySetColumn::<
                connetto_durable_retirements::instance,
            >::try_set_column(self, key.instance)?;
            ::diesel_builders::TrySetColumn::<
                ::connetto_schema_sync::connetto_durable_instances::major,
            >::try_set_column(self, key.major)?;
            ::diesel_builders::TrySetColumn::<
                ::connetto_schema_sync::connetto_durable_instances::instance,
            >::try_set_column(self, key.instance)?;
            Ok(self)
        }
    }
    impl From<ConnettoDurableRetirementKey>
    for ::connetto_schema_sync::ConnettoDurableInstanceKey {
        #[inline]
        fn from(key: ConnettoDurableRetirementKey) -> Self {
            Self {
                major: key.major,
                instance: key.instance,
            }
        }
    }
    impl ::diesel::expression_methods::EqAll<ConnettoDurableRetirementKey>
    for (connetto_durable_retirements::major, connetto_durable_retirements::instance) {
        type Output = <(
            connetto_durable_retirements::major,
            connetto_durable_retirements::instance,
        ) as ::diesel::expression_methods::EqAll<(i64, i64)>>::Output;
        #[inline]
        fn eq_all(self, key: ConnettoDurableRetirementKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(self, (key.major, key.instance))
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        connetto_durable_retirements, ::connetto_schema_sync::connetto_durable_instances
    );
}
#[cfg(feature = "models")]
pub use connetto_durable_retirements_model::*;
#[cfg(feature = "models")]
pub mod connetto_durable_unread_changes_model {
    #[derive(Copy, Clone, Default, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Newest unacknowledged answer change of each live waking query.
    #[table_model(ancestors(connetto_schema_sync::connetto_durable_instances))]
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(major, instance))]
    #[table_model(
        foreign_key(
            (major, instance),
            (
                ::connetto_schema_sync::connetto_durable_instances::major,
                ::connetto_schema_sync::connetto_durable_instances::instance
            )
        )
    )]
    #[diesel(table_name = connetto_durable_unread_changes)]
    pub struct ConnettoDurableUnreadChange {
        ///Schema major whose engine recorded the change.
        major: i64,
        ///Engine instance identifier.
        #[infallible]
        instance: i64,
        ///Commit position of the change.
        #[infallible]
        commit_lsn: i64,
        ///Transaction identifier of the change.
        #[infallible]
        xid: i64,
    }
    impl ::diesel_builders::ValidateColumn<connetto_durable_unread_changes::major>
    for <connetto_durable_unread_changes::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(major: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if major <= &0i64 {
                return Err(
                    ::validation_errors::ValidationError::strictly_greater_than_value(
                        <crate::connetto_durable_unread_changes::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_durable_unread_changes::major::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::GetColumn<
        connetto_schema_sync::connetto_durable_instances::major,
    > for ConnettoDurableUnreadChange {
        fn get_column_ref(
            &self,
        ) -> &<connetto_durable_unread_changes::major as ::diesel_builders::ColumnTyped>::ColumnType {
            &self.major
        }
    }
    impl ::diesel_builders::GetColumn<
        connetto_schema_sync::connetto_durable_instances::instance,
    > for ConnettoDurableUnreadChange {
        fn get_column_ref(
            &self,
        ) -> &<connetto_durable_unread_changes::instance as ::diesel_builders::ColumnTyped>::ColumnType {
            &self.instance
        }
    }
    impl ConnettoDurableUnreadChange {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> ConnettoDurableUnreadChangeKey {
            ConnettoDurableUnreadChangeKey {
                major: self.major,
                instance: self.instance,
            }
        }
    }
    ///The primary key of a row of `connetto_durable_unread_changes`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct ConnettoDurableUnreadChangeKey {
        ///The `major` column of the key.
        pub major: i64,
        ///The `instance` column of the key.
        pub instance: i64,
    }
    ///Sets the primary key of a `connetto_durable_unread_changes` row from one key on its builder.
    pub trait SetConnettoDurableUnreadChangeKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: ConnettoDurableUnreadChangeKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: ConnettoDurableUnreadChangeKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetConnettoDurableUnreadChangeKey for T
    where
        T: ::diesel::associations::HasTable<
                Table = connetto_durable_unread_changes::table,
            > + ::diesel_builders::SetColumn<connetto_durable_unread_changes::major>
            + ::diesel_builders::SetColumn<connetto_durable_unread_changes::instance>
            + ::diesel_builders::SetColumn<
                ::connetto_schema_sync::connetto_durable_instances::major,
            >
            + ::diesel_builders::SetColumn<
                ::connetto_schema_sync::connetto_durable_instances::instance,
            >,
    {
        #[inline]
        fn key_ref(&mut self, key: ConnettoDurableUnreadChangeKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                connetto_durable_unread_changes::major,
            >::set_column(self, key.major);
            ::diesel_builders::SetColumn::<
                connetto_durable_unread_changes::instance,
            >::set_column(self, key.instance);
            ::diesel_builders::SetColumn::<
                ::connetto_schema_sync::connetto_durable_instances::major,
            >::set_column(self, key.major);
            ::diesel_builders::SetColumn::<
                ::connetto_schema_sync::connetto_durable_instances::instance,
            >::set_column(self, key.instance);
            self
        }
    }
    ///Checks and sets the primary key of a `connetto_durable_unread_changes` row from one key on its builder.
    pub trait TrySetConnettoDurableUnreadChangeKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: ConnettoDurableUnreadChangeKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: ConnettoDurableUnreadChangeKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetConnettoDurableUnreadChangeKey for T
    where
        T: ::diesel::associations::HasTable<
                Table = connetto_durable_unread_changes::table,
            > + ::diesel_builders::TrySetColumn<connetto_durable_unread_changes::major>
            + ::diesel_builders::TrySetColumn<connetto_durable_unread_changes::instance>
            + ::diesel_builders::TrySetColumn<
                ::connetto_schema_sync::connetto_durable_instances::major,
            >
            + ::diesel_builders::TrySetColumn<
                ::connetto_schema_sync::connetto_durable_instances::instance,
            >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_durable_unread_changes::major,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_durable_unread_changes::instance,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                ::connetto_schema_sync::connetto_durable_instances::major,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                ::connetto_schema_sync::connetto_durable_instances::instance,
            >>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: ConnettoDurableUnreadChangeKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                connetto_durable_unread_changes::major,
            >::try_set_column(self, key.major)?;
            ::diesel_builders::TrySetColumn::<
                connetto_durable_unread_changes::instance,
            >::try_set_column(self, key.instance)?;
            ::diesel_builders::TrySetColumn::<
                ::connetto_schema_sync::connetto_durable_instances::major,
            >::try_set_column(self, key.major)?;
            ::diesel_builders::TrySetColumn::<
                ::connetto_schema_sync::connetto_durable_instances::instance,
            >::try_set_column(self, key.instance)?;
            Ok(self)
        }
    }
    impl From<ConnettoDurableUnreadChangeKey>
    for ::connetto_schema_sync::ConnettoDurableInstanceKey {
        #[inline]
        fn from(key: ConnettoDurableUnreadChangeKey) -> Self {
            Self {
                major: key.major,
                instance: key.instance,
            }
        }
    }
    impl ::diesel::expression_methods::EqAll<ConnettoDurableUnreadChangeKey>
    for (
        connetto_durable_unread_changes::major,
        connetto_durable_unread_changes::instance,
    ) {
        type Output = <(
            connetto_durable_unread_changes::major,
            connetto_durable_unread_changes::instance,
        ) as ::diesel::expression_methods::EqAll<(i64, i64)>>::Output;
        #[inline]
        fn eq_all(self, key: ConnettoDurableUnreadChangeKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(self, (key.major, key.instance))
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        connetto_durable_unread_changes,
        ::connetto_schema_sync::connetto_durable_instances
    );
}
#[cfg(feature = "models")]
pub use connetto_durable_unread_changes_model::*;
#[cfg(feature = "models")]
pub mod connetto_epoch_model {
    #[derive(Clone, Default, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///The PostgreSQL cluster a connetto server last confirmed after the restore actions it requires.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(singleton))]
    #[diesel(table_name = connetto_epoch)]
    pub struct ConnettoEpoch {
        ///Constant `true` holding the table to one row.
        #[table_model(default = true)]
        singleton: bool,
        ///Decimal `system_identifier` of the confirmed cluster.
        system_identifier: String,
    }
    impl ::diesel_builders::ValidateColumn<connetto_epoch::singleton>
    for <connetto_epoch::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(singleton: &bool) -> Result<(), Self::Error> {
            use diesel::Column;
            if !*singleton {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_epoch::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::connetto_epoch::singleton::NAME],
                        "singleton",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_epoch::system_identifier>
    for <connetto_epoch::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(system_identifier: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if !({
                static PATTERN: ::std::sync::LazyLock<::regex::Regex> = ::std::sync::LazyLock::new(||
                {
                    ::regex::Regex::new("(?:\\A[0-9]{1,20}\\z)")
                        .expect("synql compiled the pattern when generating this crate")
                });
                PATTERN.is_match(system_identifier.as_str())
            }) {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_epoch::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::connetto_epoch::system_identifier::NAME],
                        "system_identifier ~ '^[0-9]{1,20}$'::TEXT",
                    ),
                );
            }
            Ok(())
        }
    }
}
#[cfg(feature = "models")]
pub use connetto_epoch_model::*;
#[cfg(feature = "models")]
pub mod connetto_file_attachments_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///A file attached to an ownable resource, readable by whoever reads the resource.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(resource_namespace_id, resource_id, file_id))]
    #[table_model(
        foreign_key(
            (
                organization_namespace_id,
                organization_id,
                resource_namespace_id,
                resource_id,
                resource_kind
            ),
            (
                ::connetto_schema::resources::organization_namespace_id,
                ::connetto_schema::resources::organization_id,
                ::connetto_schema::resources::namespace_id,
                ::connetto_schema::resources::id,
                ::connetto_schema::resources::kind
            )
        )
    )]
    #[diesel(table_name = connetto_file_attachments)]
    pub struct ConnettoFileAttachment {
        ///Namespace of the organization owning the resource.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Organization owning the resource, within its namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///Namespace of the resource the file is attached to.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        resource_namespace_id: ::rosetta_uuid::Uuid,
        ///Resource the file is attached to, within its namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        resource_id: ::rosetta_uuid::Uuid,
        ///Constant `ownable`, holding attachments to ownable resources.
        #[table_model(generated)]
        #[diesel(
            sql_type = ::connetto_schema::authz_resource_kind::sql_types::ResourceKind
        )]
        resource_kind: ::connetto_schema::authz_resource_kind::ResourceKind,
        ///32-byte content identity of the attached file.
        file_id: Vec<u8>,
        ///User who attached the file, `NULL` when a share link or an installation attached it.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        attached_by_user_id: Option<::rosetta_uuid::Uuid>,
        ///Key of the share link or installation that attached the file.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        attached_by_key: Option<::rosetta_uuid::Uuid>,
    }
    impl ::diesel_builders::ValidateColumn<connetto_file_attachments::file_id>
    for <connetto_file_attachments::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(file_id: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if file_id.len() != 32usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_file_attachments::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::connetto_file_attachments::file_id::NAME],
                        "octet_length(file_id) = 32",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ConnettoFileAttachment {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> ConnettoFileAttachmentKey {
            ConnettoFileAttachmentKey {
                resource_namespace_id: self.resource_namespace_id,
                resource_id: self.resource_id,
                file_id: self.file_id.clone(),
            }
        }
    }
    ///The primary key of a row of `connetto_file_attachments`.
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct ConnettoFileAttachmentKey {
        ///The `resource_namespace_id` column of the key.
        pub resource_namespace_id: ::rosetta_uuid::Uuid,
        ///The `resource_id` column of the key.
        pub resource_id: ::rosetta_uuid::Uuid,
        ///The `file_id` column of the key.
        pub file_id: Vec<u8>,
    }
    ///Sets the primary key of a `connetto_file_attachments` row from one key on its builder.
    pub trait SetConnettoFileAttachmentKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: ConnettoFileAttachmentKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: ConnettoFileAttachmentKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetConnettoFileAttachmentKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_file_attachments::table>
            + ::diesel_builders::SetColumn<
                connetto_file_attachments::resource_namespace_id,
            > + ::diesel_builders::SetColumn<connetto_file_attachments::resource_id>
            + ::diesel_builders::SetColumn<connetto_file_attachments::file_id>,
    {
        #[inline]
        fn key_ref(&mut self, key: ConnettoFileAttachmentKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                connetto_file_attachments::resource_namespace_id,
            >::set_column(self, key.resource_namespace_id);
            ::diesel_builders::SetColumn::<
                connetto_file_attachments::resource_id,
            >::set_column(self, key.resource_id);
            ::diesel_builders::SetColumn::<
                connetto_file_attachments::file_id,
            >::set_column(self, key.file_id);
            self
        }
    }
    ///Checks and sets the primary key of a `connetto_file_attachments` row from one key on its builder.
    pub trait TrySetConnettoFileAttachmentKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: ConnettoFileAttachmentKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: ConnettoFileAttachmentKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetConnettoFileAttachmentKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_file_attachments::table>
            + ::diesel_builders::TrySetColumn<
                connetto_file_attachments::resource_namespace_id,
            > + ::diesel_builders::TrySetColumn<connetto_file_attachments::resource_id>
            + ::diesel_builders::TrySetColumn<connetto_file_attachments::file_id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_file_attachments::resource_namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_file_attachments::resource_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_file_attachments::file_id,
            >>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: ConnettoFileAttachmentKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                connetto_file_attachments::resource_namespace_id,
            >::try_set_column(self, key.resource_namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                connetto_file_attachments::resource_id,
            >::try_set_column(self, key.resource_id)?;
            ::diesel_builders::TrySetColumn::<
                connetto_file_attachments::file_id,
            >::try_set_column(self, key.file_id)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<ConnettoFileAttachmentKey>
    for (
        connetto_file_attachments::resource_namespace_id,
        connetto_file_attachments::resource_id,
        connetto_file_attachments::file_id,
    ) {
        type Output = <(
            connetto_file_attachments::resource_namespace_id,
            connetto_file_attachments::resource_id,
            connetto_file_attachments::file_id,
        ) as ::diesel::expression_methods::EqAll<
            (::rosetta_uuid::Uuid, ::rosetta_uuid::Uuid, Vec<u8>),
        >>::Output;
        #[inline]
        fn eq_all(self, key: ConnettoFileAttachmentKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(
                self,
                (key.resource_namespace_id, key.resource_id, key.file_id),
            )
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        connetto_file_attachments, ::connetto_schema::resources
    );
}
#[cfg(feature = "models")]
pub use connetto_file_attachments_model::*;
#[cfg(feature = "models")]
pub mod connetto_file_chunks_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Every chunk the store holds or is about to hold or reclaim, keyed by its content hash.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(table_name = connetto_file_chunks)]
    pub struct ConnettoFileChunk {
        ///32-byte content hash of the chunk.
        id: Vec<u8>,
        ///Lifecycle of the chunk in the store.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema_sync::public_connetto_chunk_state::sql_types::ConnettoChunkState
        )]
        state: ::connetto_schema_sync::public_connetto_chunk_state::ConnettoChunkState,
    }
    impl ::diesel_builders::ValidateColumn<connetto_file_chunks::id>
    for <connetto_file_chunks::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(id: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if id.len() != 32usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_file_chunks::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::connetto_file_chunks::id::NAME],
                        "octet_length(id) = 32",
                    ),
                );
            }
            Ok(())
        }
    }
}
#[cfg(feature = "models")]
pub use connetto_file_chunks_model::*;
#[cfg(feature = "models")]
pub mod connetto_file_manifest_chunks_model {
    #[derive(Clone, Default, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel::Associations,
        ::diesel_builders::prelude::TableModel
    )]
    ///The ordered chunks of one upload.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(
        belongs_to(connetto_schema_sync::ConnettoFileManifest, foreign_key = manifest_id)
    )]
    #[diesel(primary_key(manifest_id, position))]
    #[table_model(
        foreign_key((manifest_id), (::connetto_schema_sync::connetto_file_manifests::id))
    )]
    #[diesel(table_name = connetto_file_manifest_chunks)]
    pub struct ConnettoFileManifestChunk {
        ///Upload the chunk belongs to.
        #[infallible]
        manifest_id: i64,
        ///Zero-based position of the chunk in the file.
        position: i64,
        ///32-byte content hash of the chunk.
        chunk_hash: Vec<u8>,
        ///Size of the chunk in bytes.
        chunk_len: i64,
        ///Whether this upload's copy of the chunk reached the store.
        #[table_model(database_default)]
        #[infallible]
        stored: bool,
    }
    impl ::diesel_builders::ValidateColumn<connetto_file_manifest_chunks::position>
    for <connetto_file_manifest_chunks::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(position: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if position < &0i64 {
                return Err(
                    ::validation_errors::ValidationError::greater_than_value(
                        <crate::connetto_file_manifest_chunks::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_file_manifest_chunks::position::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_file_manifest_chunks::chunk_hash>
    for <connetto_file_manifest_chunks::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(chunk_hash: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if chunk_hash.len() != 32usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_file_manifest_chunks::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::connetto_file_manifest_chunks::chunk_hash::NAME],
                        "octet_length(chunk_hash) = 32",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_file_manifest_chunks::chunk_len>
    for <connetto_file_manifest_chunks::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(chunk_len: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if chunk_len <= &0i64 {
                return Err(
                    ::validation_errors::ValidationError::strictly_greater_than_value(
                        <crate::connetto_file_manifest_chunks::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_file_manifest_chunks::chunk_len::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ConnettoFileManifestChunk {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> ConnettoFileManifestChunkKey {
            ConnettoFileManifestChunkKey {
                manifest_id: self.manifest_id,
                position: self.position,
            }
        }
    }
    ///The primary key of a row of `connetto_file_manifest_chunks`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct ConnettoFileManifestChunkKey {
        ///The `manifest_id` column of the key.
        pub manifest_id: i64,
        ///The `position` column of the key.
        pub position: i64,
    }
    ///Sets the primary key of a `connetto_file_manifest_chunks` row from one key on its builder.
    pub trait SetConnettoFileManifestChunkKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: ConnettoFileManifestChunkKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: ConnettoFileManifestChunkKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetConnettoFileManifestChunkKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_file_manifest_chunks::table>
            + ::diesel_builders::SetColumn<connetto_file_manifest_chunks::manifest_id>
            + ::diesel_builders::SetColumn<connetto_file_manifest_chunks::position>,
    {
        #[inline]
        fn key_ref(&mut self, key: ConnettoFileManifestChunkKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                connetto_file_manifest_chunks::manifest_id,
            >::set_column(self, key.manifest_id);
            ::diesel_builders::SetColumn::<
                connetto_file_manifest_chunks::position,
            >::set_column(self, key.position);
            self
        }
    }
    ///Checks and sets the primary key of a `connetto_file_manifest_chunks` row from one key on its builder.
    pub trait TrySetConnettoFileManifestChunkKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: ConnettoFileManifestChunkKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: ConnettoFileManifestChunkKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetConnettoFileManifestChunkKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_file_manifest_chunks::table>
            + ::diesel_builders::TrySetColumn<connetto_file_manifest_chunks::manifest_id>
            + ::diesel_builders::TrySetColumn<connetto_file_manifest_chunks::position>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_file_manifest_chunks::manifest_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_file_manifest_chunks::position,
            >>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: ConnettoFileManifestChunkKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                connetto_file_manifest_chunks::manifest_id,
            >::try_set_column(self, key.manifest_id)?;
            ::diesel_builders::TrySetColumn::<
                connetto_file_manifest_chunks::position,
            >::try_set_column(self, key.position)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<ConnettoFileManifestChunkKey>
    for (
        connetto_file_manifest_chunks::manifest_id,
        connetto_file_manifest_chunks::position,
    ) {
        type Output = <(
            connetto_file_manifest_chunks::manifest_id,
            connetto_file_manifest_chunks::position,
        ) as ::diesel::expression_methods::EqAll<(i64, i64)>>::Output;
        #[inline]
        fn eq_all(self, key: ConnettoFileManifestChunkKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(
                self,
                (key.manifest_id, key.position),
            )
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        connetto_file_manifest_chunks, ::connetto_schema_sync::connetto_file_manifests
    );
}
#[cfg(feature = "models")]
pub use connetto_file_manifest_chunks_model::*;
#[cfg(feature = "models")]
pub mod connetto_file_manifests_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///One upload of a file by one uploader, a user, a share link or an installation.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[table_model(surrogate_key)]
    #[diesel(table_name = connetto_file_manifests)]
    pub struct ConnettoFileManifest {
        ///Database-generated manifest number.
        id: i64,
        ///32-byte content identity of the file.
        file_id: Vec<u8>,
        ///Declared size of the file in bytes.
        #[infallible]
        total_len: i64,
        ///Bytes the server accepted for this upload so far.
        #[table_model(database_default)]
        accepted_len: i64,
        ///Whether the upload completed and its file is servable.
        #[table_model(database_default)]
        #[infallible]
        committed: bool,
        ///Whether the store lost chunks this upload names, until a new upload restores them.
        #[table_model(database_default)]
        #[infallible]
        lost: bool,
        ///Declaration time, stamped by the database.
        #[table_model(database_default)]
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        created_at: ::rosetta_utc::TimestampUTC,
        ///User who uploaded the file, exclusive with the share link and the installation.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        uploader_user_id: Option<::rosetta_uuid::Uuid>,
        ///Namespace of the share link the file was uploaded under.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        uploader_share_link_namespace_id: Option<::rosetta_uuid::Uuid>,
        ///Share link the file was uploaded under, within its namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        uploader_share_link_id: Option<::rosetta_uuid::Uuid>,
        ///Namespace of the installation that uploaded the file.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        uploader_installation_namespace_id: Option<::rosetta_uuid::Uuid>,
        ///Installation that uploaded the file, within its namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        uploader_installation_id: Option<::rosetta_uuid::Uuid>,
        ///Key of the share link or installation that uploaded the file, matching the key of its attachments.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        uploader_key: Option<::rosetta_uuid::Uuid>,
        ///Another account whose device carried the upload for the uploader, `NULL` for the uploader's own upload.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        carried_by_user_id: Option<::rosetta_uuid::Uuid>,
    }
    impl ::diesel_builders::ValidateColumn<connetto_file_manifests::file_id>
    for <connetto_file_manifests::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(file_id: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if file_id.len() != 32usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_file_manifests::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::connetto_file_manifests::file_id::NAME],
                        "octet_length(file_id) = 32",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_file_manifests::accepted_len>
    for <connetto_file_manifests::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(accepted_len: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if accepted_len < &0i64 {
                return Err(
                    ::validation_errors::ValidationError::greater_than_value(
                        <crate::connetto_file_manifests::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_file_manifests::accepted_len::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateRecord<connetto_file_manifests::table>
    for <connetto_file_manifests::table as ::diesel_builders::TableExt>::NewValues {
        #[inline]
        fn validate_record(&self) -> Result<(), ::validation_errors::ValidationError> {
            use diesel::Column;
            if let (
                Some(uploader_share_link_namespace_id),
                Some(uploader_share_link_id),
            ) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_manifests::uploader_share_link_namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_manifests::uploader_share_link_id,
                >>::may_get_column_ref(self),
            )
                && (*uploader_share_link_namespace_id).is_none()
                    != (*uploader_share_link_id).is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_file_manifests::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_file_manifests::uploader_share_link_namespace_id::NAME,
                            crate::connetto_file_manifests::uploader_share_link_id::NAME,
                        ],
                        "(uploader_share_link_namespace_id IS NULL) = (uploader_share_link_id IS NULL)",
                    ),
                );
            }
            if let (
                Some(uploader_installation_namespace_id),
                Some(uploader_installation_id),
            ) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_manifests::uploader_installation_namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_manifests::uploader_installation_id,
                >>::may_get_column_ref(self),
            )
                && (*uploader_installation_namespace_id).is_none()
                    != (*uploader_installation_id).is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_file_manifests::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_file_manifests::uploader_installation_namespace_id::NAME,
                            crate::connetto_file_manifests::uploader_installation_id::NAME,
                        ],
                        "(uploader_installation_namespace_id IS NULL) = (uploader_installation_id IS NULL)",
                    ),
                );
            }
            if let (
                Some(uploader_user_id),
                Some(uploader_share_link_id),
                Some(uploader_installation_id),
            ) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_manifests::uploader_user_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_manifests::uploader_share_link_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_manifests::uploader_installation_id,
                >>::may_get_column_ref(self),
            )
                && !(((((*uploader_user_id).is_some()
                    && (*uploader_share_link_id).is_none())
                    && (*uploader_installation_id).is_none())
                    || (((*uploader_user_id).is_none()
                        && (*uploader_share_link_id).is_some())
                        && (*uploader_installation_id).is_none()))
                    || (((*uploader_user_id).is_none()
                        && (*uploader_share_link_id).is_none())
                        && (*uploader_installation_id).is_some()))
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_file_manifests::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_file_manifests::uploader_user_id::NAME,
                            crate::connetto_file_manifests::uploader_share_link_id::NAME,
                            crate::connetto_file_manifests::uploader_installation_id::NAME,
                        ],
                        "((uploader_user_id IS NOT NULL) AND (uploader_share_link_id IS NULL) AND (uploader_installation_id IS NULL)) OR ((uploader_user_id IS NULL) AND (uploader_share_link_id IS NOT NULL) AND (uploader_installation_id IS NULL)) OR ((uploader_user_id IS NULL) AND (uploader_share_link_id IS NULL) AND (uploader_installation_id IS NOT NULL))",
                    ),
                );
            }
            if let (Some(total_len), Some(accepted_len)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_manifests::total_len,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_manifests::accepted_len,
                >>::may_get_column_ref(self),
            ) && accepted_len > total_len
            {
                return Err(
                    ::validation_errors::ValidationError::smaller_than(
                        <crate::connetto_file_manifests::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_file_manifests::accepted_len::NAME,
                        crate::connetto_file_manifests::total_len::NAME,
                    ),
                );
            }
            Ok(())
        }
    }
}
#[cfg(feature = "models")]
pub use connetto_file_manifests_model::*;
#[cfg(feature = "models")]
pub mod connetto_file_principal_keys_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///An opaque key standing for one share link or one installation in the attachments it makes, readable by its principal and the file service.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[diesel(table_name = connetto_file_principal_keys)]
    pub struct ConnettoFilePrincipalKey {
        ///Database-generated key.
        #[table_model(default = ::rosetta_uuid::Uuid::new_v4())]
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        ///Namespace of the share link the key stands for.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        share_link_namespace_id: Option<::rosetta_uuid::Uuid>,
        ///Share link the key stands for, within its namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        share_link_id: Option<::rosetta_uuid::Uuid>,
        ///Namespace of the installation the key stands for.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_namespace_id: Option<::rosetta_uuid::Uuid>,
        ///Installation the key stands for, within its namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_id: Option<::rosetta_uuid::Uuid>,
    }
    ::diesel_builders::prelude::unique_index!(
        connetto_file_principal_keys::share_link_namespace_id,
        connetto_file_principal_keys::share_link_id,
        connetto_file_principal_keys::installation_namespace_id,
        connetto_file_principal_keys::installation_id
    );
    impl ::diesel_builders::ValidateRecord<connetto_file_principal_keys::table>
    for <connetto_file_principal_keys::table as ::diesel_builders::TableExt>::NewValues {
        #[inline]
        fn validate_record(&self) -> Result<(), ::validation_errors::ValidationError> {
            use diesel::Column;
            if let (Some(share_link_namespace_id), Some(share_link_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_principal_keys::share_link_namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_principal_keys::share_link_id,
                >>::may_get_column_ref(self),
            ) && (*share_link_namespace_id).is_none() != (*share_link_id).is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_file_principal_keys::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_file_principal_keys::share_link_namespace_id::NAME,
                            crate::connetto_file_principal_keys::share_link_id::NAME,
                        ],
                        "(share_link_namespace_id IS NULL) = (share_link_id IS NULL)",
                    ),
                );
            }
            if let (Some(installation_namespace_id), Some(installation_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_principal_keys::installation_namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_principal_keys::installation_id,
                >>::may_get_column_ref(self),
            ) && (*installation_namespace_id).is_none() != (*installation_id).is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_file_principal_keys::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_file_principal_keys::installation_namespace_id::NAME,
                            crate::connetto_file_principal_keys::installation_id::NAME,
                        ],
                        "(installation_namespace_id IS NULL) = (installation_id IS NULL)",
                    ),
                );
            }
            if let (Some(share_link_id), Some(installation_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_principal_keys::share_link_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_principal_keys::installation_id,
                >>::may_get_column_ref(self),
            ) && (*share_link_id).is_none() == (*installation_id).is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_file_principal_keys::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_file_principal_keys::share_link_id::NAME,
                            crate::connetto_file_principal_keys::installation_id::NAME,
                        ],
                        "(share_link_id IS NULL) <> (installation_id IS NULL)",
                    ),
                );
            }
            Ok(())
        }
    }
}
#[cfg(feature = "models")]
pub use connetto_file_principal_keys_model::*;
#[cfg(feature = "models")]
pub mod connetto_file_traffic_days_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Bytes the deployment served and accepted on each UTC day.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(table_name = connetto_file_traffic_days)]
    pub struct ConnettoFileTrafficDay {
        ///UTC day the totals cover.
        #[infallible]
        #[diesel(sql_type = ::rosetta_time::diesel_impls::Date)]
        id: ::rosetta_time::Date,
        ///Bytes served that day.
        #[table_model(database_default)]
        served_len: i64,
        ///Bytes accepted that day.
        #[table_model(database_default)]
        accepted_len: i64,
    }
    impl ::diesel_builders::ValidateColumn<connetto_file_traffic_days::served_len>
    for <connetto_file_traffic_days::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(served_len: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if served_len < &0i64 {
                return Err(
                    ::validation_errors::ValidationError::greater_than_value(
                        <crate::connetto_file_traffic_days::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_file_traffic_days::served_len::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_file_traffic_days::accepted_len>
    for <connetto_file_traffic_days::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(accepted_len: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if accepted_len < &0i64 {
                return Err(
                    ::validation_errors::ValidationError::greater_than_value(
                        <crate::connetto_file_traffic_days::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_file_traffic_days::accepted_len::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
}
#[cfg(feature = "models")]
pub use connetto_file_traffic_days_model::*;
#[cfg(feature = "models")]
pub mod connetto_oplog_commits_model {
    #[derive(Copy, Clone, Default, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Last commit each major's server recorded, one row per major.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(major))]
    #[diesel(table_name = connetto_oplog_commits)]
    pub struct ConnettoOplogCommit {
        ///Schema major whose commit is recorded.
        major: i64,
        ///Commit position of the last recorded transaction.
        #[infallible]
        commit_lsn: i64,
        ///Transaction identifier of the last recorded transaction.
        #[infallible]
        xid: i64,
        ///End position of the last recorded transaction.
        #[infallible]
        end_lsn: i64,
        ///Transaction identifier below which the transaction index is truncated.
        #[infallible]
        xid_horizon: Option<i64>,
        ///Whether the waking-query engine has stored its first receipt for the major.
        #[table_model(database_default)]
        #[infallible]
        first_receipt: bool,
    }
    impl ::diesel_builders::ValidateColumn<connetto_oplog_commits::major>
    for <connetto_oplog_commits::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(major: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if major <= &0i64 {
                return Err(
                    ::validation_errors::ValidationError::strictly_greater_than_value(
                        <crate::connetto_oplog_commits::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_oplog_commits::major::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
}
#[cfg(feature = "models")]
pub use connetto_oplog_commits_model::*;
#[cfg(feature = "models")]
pub mod connetto_oplog_entries_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Reconnect log of each schema major, partitioned by major.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(major, commit_lsn, xid, ordinal))]
    #[diesel(table_name = connetto_oplog_entries)]
    pub struct ConnettoOplogEntry {
        ///Schema major whose server appended the entry.
        major: i64,
        ///Commit position of the entry's transaction.
        #[infallible]
        commit_lsn: i64,
        ///Transaction identifier of the entry.
        #[infallible]
        xid: i64,
        ///Position of the entry within its transaction.
        #[infallible]
        ordinal: i64,
        ///Table the entry changed.
        table_name: String,
        ///Change kind of the entry.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema_sync::public_connetto_change_op::sql_types::ConnettoChangeOp
        )]
        op: ::connetto_schema_sync::public_connetto_change_op::ConnettoChangeOp,
        ///Encoded primary key of the changed row.
        #[infallible]
        pk: Vec<u8>,
        ///Whether the entry deletes its row.
        #[infallible]
        is_tombstone: bool,
        ///Encoded change event.
        #[infallible]
        event: Vec<u8>,
        ///Encoded row payload.
        #[infallible]
        payload: Vec<u8>,
        ///Append time, defaulting to the current transaction time.
        #[table_model(database_default)]
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        appended_at: ::rosetta_utc::TimestampUTC,
    }
    impl ::diesel_builders::ValidateColumn<connetto_oplog_entries::major>
    for <connetto_oplog_entries::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(major: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if major <= &0i64 {
                return Err(
                    ::validation_errors::ValidationError::strictly_greater_than_value(
                        <crate::connetto_oplog_entries::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_oplog_entries::major::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_oplog_entries::table_name>
    for <connetto_oplog_entries::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(table_name: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if table_name.is_empty() {
                return Err(
                    ::validation_errors::ValidationError::empty(
                        <crate::connetto_oplog_entries::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_oplog_entries::table_name::NAME,
                    ),
                );
            }
            if table_name.chars().count() > 127usize {
                return Err(
                    ::validation_errors::ValidationError::exceeds_max_length(
                        <crate::connetto_oplog_entries::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_oplog_entries::table_name::NAME,
                        127usize,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ConnettoOplogEntry {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> ConnettoOplogEntryKey {
            ConnettoOplogEntryKey {
                major: self.major,
                commit_lsn: self.commit_lsn,
                xid: self.xid,
                ordinal: self.ordinal,
            }
        }
    }
    ///The primary key of a row of `connetto_oplog_entries`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct ConnettoOplogEntryKey {
        ///The `major` column of the key.
        pub major: i64,
        ///The `commit_lsn` column of the key.
        pub commit_lsn: i64,
        ///The `xid` column of the key.
        pub xid: i64,
        ///The `ordinal` column of the key.
        pub ordinal: i64,
    }
    ///Sets the primary key of a `connetto_oplog_entries` row from one key on its builder.
    pub trait SetConnettoOplogEntryKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: ConnettoOplogEntryKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: ConnettoOplogEntryKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetConnettoOplogEntryKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_oplog_entries::table>
            + ::diesel_builders::SetColumn<connetto_oplog_entries::major>
            + ::diesel_builders::SetColumn<connetto_oplog_entries::commit_lsn>
            + ::diesel_builders::SetColumn<connetto_oplog_entries::xid>
            + ::diesel_builders::SetColumn<connetto_oplog_entries::ordinal>,
    {
        #[inline]
        fn key_ref(&mut self, key: ConnettoOplogEntryKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                connetto_oplog_entries::major,
            >::set_column(self, key.major);
            ::diesel_builders::SetColumn::<
                connetto_oplog_entries::commit_lsn,
            >::set_column(self, key.commit_lsn);
            ::diesel_builders::SetColumn::<
                connetto_oplog_entries::xid,
            >::set_column(self, key.xid);
            ::diesel_builders::SetColumn::<
                connetto_oplog_entries::ordinal,
            >::set_column(self, key.ordinal);
            self
        }
    }
    ///Checks and sets the primary key of a `connetto_oplog_entries` row from one key on its builder.
    pub trait TrySetConnettoOplogEntryKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: ConnettoOplogEntryKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: ConnettoOplogEntryKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetConnettoOplogEntryKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_oplog_entries::table>
            + ::diesel_builders::TrySetColumn<connetto_oplog_entries::major>
            + ::diesel_builders::TrySetColumn<connetto_oplog_entries::commit_lsn>
            + ::diesel_builders::TrySetColumn<connetto_oplog_entries::xid>
            + ::diesel_builders::TrySetColumn<connetto_oplog_entries::ordinal>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_oplog_entries::major,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_oplog_entries::commit_lsn,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<connetto_oplog_entries::xid>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_oplog_entries::ordinal,
            >>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: ConnettoOplogEntryKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                connetto_oplog_entries::major,
            >::try_set_column(self, key.major)?;
            ::diesel_builders::TrySetColumn::<
                connetto_oplog_entries::commit_lsn,
            >::try_set_column(self, key.commit_lsn)?;
            ::diesel_builders::TrySetColumn::<
                connetto_oplog_entries::xid,
            >::try_set_column(self, key.xid)?;
            ::diesel_builders::TrySetColumn::<
                connetto_oplog_entries::ordinal,
            >::try_set_column(self, key.ordinal)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<ConnettoOplogEntryKey>
    for (
        connetto_oplog_entries::major,
        connetto_oplog_entries::commit_lsn,
        connetto_oplog_entries::xid,
        connetto_oplog_entries::ordinal,
    ) {
        type Output = <(
            connetto_oplog_entries::major,
            connetto_oplog_entries::commit_lsn,
            connetto_oplog_entries::xid,
            connetto_oplog_entries::ordinal,
        ) as ::diesel::expression_methods::EqAll<(i64, i64, i64, i64)>>::Output;
        #[inline]
        fn eq_all(self, key: ConnettoOplogEntryKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(
                self,
                (key.major, key.commit_lsn, key.xid, key.ordinal),
            )
        }
    }
}
#[cfg(feature = "models")]
pub use connetto_oplog_entries_model::*;
#[cfg(feature = "models")]
pub mod connetto_oplog_refusals_model {
    #[derive(Clone, Default, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Tables each major's server refused to follow.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(major, table_name))]
    #[diesel(table_name = connetto_oplog_refusals)]
    pub struct ConnettoOplogRefusal {
        ///Schema major whose server refused the table.
        major: i64,
        ///Refused table.
        table_name: String,
    }
    impl ::diesel_builders::ValidateColumn<connetto_oplog_refusals::major>
    for <connetto_oplog_refusals::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(major: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if major <= &0i64 {
                return Err(
                    ::validation_errors::ValidationError::strictly_greater_than_value(
                        <crate::connetto_oplog_refusals::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_oplog_refusals::major::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_oplog_refusals::table_name>
    for <connetto_oplog_refusals::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(table_name: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if table_name.is_empty() {
                return Err(
                    ::validation_errors::ValidationError::empty(
                        <crate::connetto_oplog_refusals::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_oplog_refusals::table_name::NAME,
                    ),
                );
            }
            if table_name.chars().count() > 127usize {
                return Err(
                    ::validation_errors::ValidationError::exceeds_max_length(
                        <crate::connetto_oplog_refusals::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_oplog_refusals::table_name::NAME,
                        127usize,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ConnettoOplogRefusal {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> ConnettoOplogRefusalKey {
            ConnettoOplogRefusalKey {
                major: self.major,
                table_name: self.table_name.clone(),
            }
        }
    }
    ///The primary key of a row of `connetto_oplog_refusals`.
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct ConnettoOplogRefusalKey {
        ///The `major` column of the key.
        pub major: i64,
        ///The `table_name` column of the key.
        pub table_name: String,
    }
    ///Sets the primary key of a `connetto_oplog_refusals` row from one key on its builder.
    pub trait SetConnettoOplogRefusalKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: ConnettoOplogRefusalKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: ConnettoOplogRefusalKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetConnettoOplogRefusalKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_oplog_refusals::table>
            + ::diesel_builders::SetColumn<connetto_oplog_refusals::major>
            + ::diesel_builders::SetColumn<connetto_oplog_refusals::table_name>,
    {
        #[inline]
        fn key_ref(&mut self, key: ConnettoOplogRefusalKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                connetto_oplog_refusals::major,
            >::set_column(self, key.major);
            ::diesel_builders::SetColumn::<
                connetto_oplog_refusals::table_name,
            >::set_column(self, key.table_name);
            self
        }
    }
    ///Checks and sets the primary key of a `connetto_oplog_refusals` row from one key on its builder.
    pub trait TrySetConnettoOplogRefusalKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: ConnettoOplogRefusalKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: ConnettoOplogRefusalKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetConnettoOplogRefusalKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_oplog_refusals::table>
            + ::diesel_builders::TrySetColumn<connetto_oplog_refusals::major>
            + ::diesel_builders::TrySetColumn<connetto_oplog_refusals::table_name>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_oplog_refusals::major,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_oplog_refusals::table_name,
            >>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: ConnettoOplogRefusalKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                connetto_oplog_refusals::major,
            >::try_set_column(self, key.major)?;
            ::diesel_builders::TrySetColumn::<
                connetto_oplog_refusals::table_name,
            >::try_set_column(self, key.table_name)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<ConnettoOplogRefusalKey>
    for (connetto_oplog_refusals::major, connetto_oplog_refusals::table_name) {
        type Output = <(
            connetto_oplog_refusals::major,
            connetto_oplog_refusals::table_name,
        ) as ::diesel::expression_methods::EqAll<(i64, String)>>::Output;
        #[inline]
        fn eq_all(self, key: ConnettoOplogRefusalKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(
                self,
                (key.major, key.table_name),
            )
        }
    }
}
#[cfg(feature = "models")]
pub use connetto_oplog_refusals_model::*;
#[cfg(feature = "models")]
pub mod connetto_oplog_rules_model {
    #[derive(Clone, Default, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Rule fingerprints each major's server followed, by table.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(major, table_name))]
    #[diesel(table_name = connetto_oplog_rules)]
    pub struct ConnettoOplogRule {
        ///Schema major whose server followed the rules.
        major: i64,
        ///Table the rules govern.
        table_name: String,
        ///Fingerprint of the followed rules.
        fingerprint: String,
    }
    impl ::diesel_builders::ValidateColumn<connetto_oplog_rules::major>
    for <connetto_oplog_rules::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(major: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if major <= &0i64 {
                return Err(
                    ::validation_errors::ValidationError::strictly_greater_than_value(
                        <crate::connetto_oplog_rules::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_oplog_rules::major::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_oplog_rules::table_name>
    for <connetto_oplog_rules::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(table_name: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if table_name.is_empty() {
                return Err(
                    ::validation_errors::ValidationError::empty(
                        <crate::connetto_oplog_rules::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_oplog_rules::table_name::NAME,
                    ),
                );
            }
            if table_name.chars().count() > 127usize {
                return Err(
                    ::validation_errors::ValidationError::exceeds_max_length(
                        <crate::connetto_oplog_rules::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_oplog_rules::table_name::NAME,
                        127usize,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_oplog_rules::fingerprint>
    for <connetto_oplog_rules::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(fingerprint: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if fingerprint.is_empty() {
                return Err(
                    ::validation_errors::ValidationError::empty(
                        <crate::connetto_oplog_rules::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_oplog_rules::fingerprint::NAME,
                    ),
                );
            }
            if fingerprint.chars().count() > 256usize {
                return Err(
                    ::validation_errors::ValidationError::exceeds_max_length(
                        <crate::connetto_oplog_rules::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_oplog_rules::fingerprint::NAME,
                        256usize,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ConnettoOplogRule {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> ConnettoOplogRuleKey {
            ConnettoOplogRuleKey {
                major: self.major,
                table_name: self.table_name.clone(),
            }
        }
    }
    ///The primary key of a row of `connetto_oplog_rules`.
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct ConnettoOplogRuleKey {
        ///The `major` column of the key.
        pub major: i64,
        ///The `table_name` column of the key.
        pub table_name: String,
    }
    ///Sets the primary key of a `connetto_oplog_rules` row from one key on its builder.
    pub trait SetConnettoOplogRuleKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: ConnettoOplogRuleKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: ConnettoOplogRuleKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetConnettoOplogRuleKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_oplog_rules::table>
            + ::diesel_builders::SetColumn<connetto_oplog_rules::major>
            + ::diesel_builders::SetColumn<connetto_oplog_rules::table_name>,
    {
        #[inline]
        fn key_ref(&mut self, key: ConnettoOplogRuleKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                connetto_oplog_rules::major,
            >::set_column(self, key.major);
            ::diesel_builders::SetColumn::<
                connetto_oplog_rules::table_name,
            >::set_column(self, key.table_name);
            self
        }
    }
    ///Checks and sets the primary key of a `connetto_oplog_rules` row from one key on its builder.
    pub trait TrySetConnettoOplogRuleKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: ConnettoOplogRuleKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: ConnettoOplogRuleKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetConnettoOplogRuleKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_oplog_rules::table>
            + ::diesel_builders::TrySetColumn<connetto_oplog_rules::major>
            + ::diesel_builders::TrySetColumn<connetto_oplog_rules::table_name>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<connetto_oplog_rules::major>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_oplog_rules::table_name,
            >>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: ConnettoOplogRuleKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                connetto_oplog_rules::major,
            >::try_set_column(self, key.major)?;
            ::diesel_builders::TrySetColumn::<
                connetto_oplog_rules::table_name,
            >::try_set_column(self, key.table_name)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<ConnettoOplogRuleKey>
    for (connetto_oplog_rules::major, connetto_oplog_rules::table_name) {
        type Output = <(
            connetto_oplog_rules::major,
            connetto_oplog_rules::table_name,
        ) as ::diesel::expression_methods::EqAll<(i64, String)>>::Output;
        #[inline]
        fn eq_all(self, key: ConnettoOplogRuleKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(
                self,
                (key.major, key.table_name),
            )
        }
    }
}
#[cfg(feature = "models")]
pub use connetto_oplog_rules_model::*;
#[cfg(feature = "models")]
pub mod connetto_oplog_xids_model {
    #[derive(Copy, Clone, Default, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Commit positions of recorded transactions, by major.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(major, xid))]
    #[diesel(table_name = connetto_oplog_xids)]
    pub struct ConnettoOplogXid {
        ///Schema major whose transaction is indexed.
        major: i64,
        ///Transaction identifier.
        #[infallible]
        xid: i64,
        ///Commit position of the transaction.
        #[infallible]
        commit_lsn: i64,
    }
    impl ::diesel_builders::ValidateColumn<connetto_oplog_xids::major>
    for <connetto_oplog_xids::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(major: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if major <= &0i64 {
                return Err(
                    ::validation_errors::ValidationError::strictly_greater_than_value(
                        <crate::connetto_oplog_xids::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_oplog_xids::major::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ConnettoOplogXid {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> ConnettoOplogXidKey {
            ConnettoOplogXidKey {
                major: self.major,
                xid: self.xid,
            }
        }
    }
    ///The primary key of a row of `connetto_oplog_xids`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct ConnettoOplogXidKey {
        ///The `major` column of the key.
        pub major: i64,
        ///The `xid` column of the key.
        pub xid: i64,
    }
    ///Sets the primary key of a `connetto_oplog_xids` row from one key on its builder.
    pub trait SetConnettoOplogXidKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: ConnettoOplogXidKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: ConnettoOplogXidKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetConnettoOplogXidKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_oplog_xids::table>
            + ::diesel_builders::SetColumn<connetto_oplog_xids::major>
            + ::diesel_builders::SetColumn<connetto_oplog_xids::xid>,
    {
        #[inline]
        fn key_ref(&mut self, key: ConnettoOplogXidKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                connetto_oplog_xids::major,
            >::set_column(self, key.major);
            ::diesel_builders::SetColumn::<
                connetto_oplog_xids::xid,
            >::set_column(self, key.xid);
            self
        }
    }
    ///Checks and sets the primary key of a `connetto_oplog_xids` row from one key on its builder.
    pub trait TrySetConnettoOplogXidKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: ConnettoOplogXidKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: ConnettoOplogXidKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetConnettoOplogXidKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_oplog_xids::table>
            + ::diesel_builders::TrySetColumn<connetto_oplog_xids::major>
            + ::diesel_builders::TrySetColumn<connetto_oplog_xids::xid>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<connetto_oplog_xids::major>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<connetto_oplog_xids::xid>>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: ConnettoOplogXidKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                connetto_oplog_xids::major,
            >::try_set_column(self, key.major)?;
            ::diesel_builders::TrySetColumn::<
                connetto_oplog_xids::xid,
            >::try_set_column(self, key.xid)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<ConnettoOplogXidKey>
    for (connetto_oplog_xids::major, connetto_oplog_xids::xid) {
        type Output = <(
            connetto_oplog_xids::major,
            connetto_oplog_xids::xid,
        ) as ::diesel::expression_methods::EqAll<(i64, i64)>>::Output;
        #[inline]
        fn eq_all(self, key: ConnettoOplogXidKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(self, (key.major, key.xid))
        }
    }
}
#[cfg(feature = "models")]
pub use connetto_oplog_xids_model::*;
#[cfg(feature = "models")]
pub mod connetto_policy_changes_model {
    #[derive(Copy, Clone, Default, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///The marker a migration flips after changing policies, which every major's publication carries to its server.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(singleton))]
    #[diesel(table_name = connetto_policy_changes)]
    pub struct ConnettoPolicyChange {
        ///Constant `true` holding the table to one row.
        #[table_model(default = true)]
        singleton: bool,
        ///Flipped by every policy change, so each one publishes an update.
        #[table_model(database_default)]
        #[infallible]
        changed: bool,
    }
    impl ::diesel_builders::ValidateColumn<connetto_policy_changes::singleton>
    for <connetto_policy_changes::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(singleton: &bool) -> Result<(), Self::Error> {
            use diesel::Column;
            if !*singleton {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_policy_changes::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::connetto_policy_changes::singleton::NAME],
                        "singleton",
                    ),
                );
            }
            Ok(())
        }
    }
}
#[cfg(feature = "models")]
pub use connetto_policy_changes_model::*;
#[cfg(feature = "models")]
pub mod connetto_session_writers_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel::Associations,
        ::diesel_builders::prelude::TableModel
    )]
    ///Login sessions that bound a writer, kept independently of the session's lifetime.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(belongs_to(connetto_schema_sync::ConnettoWriter, foreign_key = writer_id))]
    #[diesel(primary_key(session_id, writer_id))]
    #[table_model(
        foreign_key((writer_id), (::connetto_schema_sync::connetto_writers::id))
    )]
    #[diesel(table_name = connetto_session_writers)]
    pub struct ConnettoSessionWriter {
        ///Login session that bound the writer.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        session_id: ::rosetta_uuid::Uuid,
        ///Writer the session bound.
        #[infallible]
        writer_id: i64,
        ///Writer frontier plus one at the session's first bind.
        first_seq: i64,
        ///Time of the session's first bind, defaulting to the current transaction time.
        #[table_model(database_default)]
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        bound_at: ::rosetta_utc::TimestampUTC,
    }
    impl ::diesel_builders::ValidateColumn<connetto_session_writers::first_seq>
    for <connetto_session_writers::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(first_seq: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if first_seq <= &0i64 {
                return Err(
                    ::validation_errors::ValidationError::strictly_greater_than_value(
                        <crate::connetto_session_writers::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_session_writers::first_seq::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ConnettoSessionWriter {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> ConnettoSessionWriterKey {
            ConnettoSessionWriterKey {
                session_id: self.session_id,
                writer_id: self.writer_id,
            }
        }
    }
    ///The primary key of a row of `connetto_session_writers`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct ConnettoSessionWriterKey {
        ///The `session_id` column of the key.
        pub session_id: ::rosetta_uuid::Uuid,
        ///The `writer_id` column of the key.
        pub writer_id: i64,
    }
    ///Sets the primary key of a `connetto_session_writers` row from one key on its builder.
    pub trait SetConnettoSessionWriterKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: ConnettoSessionWriterKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: ConnettoSessionWriterKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetConnettoSessionWriterKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_session_writers::table>
            + ::diesel_builders::SetColumn<connetto_session_writers::session_id>
            + ::diesel_builders::SetColumn<connetto_session_writers::writer_id>,
    {
        #[inline]
        fn key_ref(&mut self, key: ConnettoSessionWriterKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                connetto_session_writers::session_id,
            >::set_column(self, key.session_id);
            ::diesel_builders::SetColumn::<
                connetto_session_writers::writer_id,
            >::set_column(self, key.writer_id);
            self
        }
    }
    ///Checks and sets the primary key of a `connetto_session_writers` row from one key on its builder.
    pub trait TrySetConnettoSessionWriterKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: ConnettoSessionWriterKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: ConnettoSessionWriterKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetConnettoSessionWriterKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_session_writers::table>
            + ::diesel_builders::TrySetColumn<connetto_session_writers::session_id>
            + ::diesel_builders::TrySetColumn<connetto_session_writers::writer_id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_session_writers::session_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_session_writers::writer_id,
            >>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: ConnettoSessionWriterKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                connetto_session_writers::session_id,
            >::try_set_column(self, key.session_id)?;
            ::diesel_builders::TrySetColumn::<
                connetto_session_writers::writer_id,
            >::try_set_column(self, key.writer_id)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<ConnettoSessionWriterKey>
    for (connetto_session_writers::session_id, connetto_session_writers::writer_id) {
        type Output = <(
            connetto_session_writers::session_id,
            connetto_session_writers::writer_id,
        ) as ::diesel::expression_methods::EqAll<(::rosetta_uuid::Uuid, i64)>>::Output;
        #[inline]
        fn eq_all(self, key: ConnettoSessionWriterKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(
                self,
                (key.session_id, key.writer_id),
            )
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        connetto_session_writers, ::connetto_schema_sync::connetto_writers
    );
}
#[cfg(feature = "models")]
pub use connetto_session_writers_model::*;
#[cfg(feature = "models")]
pub mod connetto_settlements_model {
    #[derive(Clone, Debug, Hash, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel::Associations,
        ::diesel_builders::prelude::TableModel
    )]
    ///Settled writes, each answering a redelivery of the same writer and sequence with its stored outcome.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[diesel(belongs_to(connetto_schema_sync::ConnettoWriter, foreign_key = writer_id))]
    #[diesel(primary_key(writer_id, seq))]
    #[table_model(
        foreign_key((writer_id), (::connetto_schema_sync::connetto_writers::id))
    )]
    #[diesel(table_name = connetto_settlements)]
    pub struct ConnettoSettlement {
        ///Writer whose write settled.
        #[infallible]
        writer_id: i64,
        ///Positive sequence of the write within its writer.
        seq: i64,
        ///32-byte chain hash of the settled entry.
        entry_hash: Vec<u8>,
        ///32-byte chain hash the entry was hashed under.
        previous_hash: Vec<u8>,
        ///Answer the server gave the write.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema_sync::public_connetto_settle_outcome::sql_types::ConnettoSettleOutcome
        )]
        outcome: ::connetto_schema_sync::public_connetto_settle_outcome::ConnettoSettleOutcome,
        ///JSON object detailing a rejection or a conflict, `NULL` for an applied write.
        #[diesel(sql_type = ::diesel::sql_types::Jsonb)]
        detail: Option<::serde_json::Value>,
        ///Delivery path that settled the write.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema_sync::public_connetto_settle_path::sql_types::ConnettoSettlePath
        )]
        path: ::connetto_schema_sync::public_connetto_settle_path::ConnettoSettlePath,
        ///Settlement time, defaulting to the current transaction time.
        #[table_model(database_default)]
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        settled_at: ::rosetta_utc::TimestampUTC,
    }
    impl ::diesel_builders::ValidateColumn<connetto_settlements::seq>
    for <connetto_settlements::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(seq: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if seq <= &0i64 {
                return Err(
                    ::validation_errors::ValidationError::strictly_greater_than_value(
                        <crate::connetto_settlements::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_settlements::seq::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_settlements::entry_hash>
    for <connetto_settlements::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(entry_hash: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if entry_hash.len() != 32usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_settlements::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::connetto_settlements::entry_hash::NAME],
                        "octet_length(entry_hash) = 32",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_settlements::previous_hash>
    for <connetto_settlements::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(previous_hash: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if previous_hash.len() != 32usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_settlements::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::connetto_settlements::previous_hash::NAME],
                        "octet_length(previous_hash) = 32",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_settlements::detail>
    for <connetto_settlements::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(detail: &::serde_json::Value) -> Result<(), Self::Error> {
            use diesel::Column;
            if (match detail {
                ::serde_json::Value::Null => "null",
                ::serde_json::Value::Bool(_) => "boolean",
                ::serde_json::Value::Number(_) => "number",
                ::serde_json::Value::String(_) => "string",
                ::serde_json::Value::Array(_) => "array",
                ::serde_json::Value::Object(_) => "object",
            }) != "object"
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_settlements::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::connetto_settlements::detail::NAME],
                        "jsonb_typeof(detail) = 'object'::TEXT",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateRecord<connetto_settlements::table>
    for <connetto_settlements::table as ::diesel_builders::TableExt>::NewValues {
        #[inline]
        fn validate_record(&self) -> Result<(), ::validation_errors::ValidationError> {
            use diesel::Column;
            if let (Some(outcome), Some(detail)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_settlements::outcome,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_settlements::detail,
                >>::may_get_column_ref(self),
            )
                && (*outcome
                    == ::connetto_schema_sync::public_connetto_settle_outcome::ConnettoSettleOutcome::Applied)
                    != detail.as_ref().is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_settlements::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_settlements::outcome::NAME,
                            crate::connetto_settlements::detail::NAME,
                        ],
                        "(outcome = 'applied'::connetto_settle_outcome) = (detail IS NULL)",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ConnettoSettlement {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> ConnettoSettlementKey {
            ConnettoSettlementKey {
                writer_id: self.writer_id,
                seq: self.seq,
            }
        }
    }
    ///The primary key of a row of `connetto_settlements`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct ConnettoSettlementKey {
        ///The `writer_id` column of the key.
        pub writer_id: i64,
        ///The `seq` column of the key.
        pub seq: i64,
    }
    ///Sets the primary key of a `connetto_settlements` row from one key on its builder.
    pub trait SetConnettoSettlementKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: ConnettoSettlementKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: ConnettoSettlementKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetConnettoSettlementKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_settlements::table>
            + ::diesel_builders::SetColumn<connetto_settlements::writer_id>
            + ::diesel_builders::SetColumn<connetto_settlements::seq>,
    {
        #[inline]
        fn key_ref(&mut self, key: ConnettoSettlementKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                connetto_settlements::writer_id,
            >::set_column(self, key.writer_id);
            ::diesel_builders::SetColumn::<
                connetto_settlements::seq,
            >::set_column(self, key.seq);
            self
        }
    }
    ///Checks and sets the primary key of a `connetto_settlements` row from one key on its builder.
    pub trait TrySetConnettoSettlementKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: ConnettoSettlementKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: ConnettoSettlementKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetConnettoSettlementKey for T
    where
        T: ::diesel::associations::HasTable<Table = connetto_settlements::table>
            + ::diesel_builders::TrySetColumn<connetto_settlements::writer_id>
            + ::diesel_builders::TrySetColumn<connetto_settlements::seq>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                connetto_settlements::writer_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<connetto_settlements::seq>>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: ConnettoSettlementKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                connetto_settlements::writer_id,
            >::try_set_column(self, key.writer_id)?;
            ::diesel_builders::TrySetColumn::<
                connetto_settlements::seq,
            >::try_set_column(self, key.seq)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<ConnettoSettlementKey>
    for (connetto_settlements::writer_id, connetto_settlements::seq) {
        type Output = <(
            connetto_settlements::writer_id,
            connetto_settlements::seq,
        ) as ::diesel::expression_methods::EqAll<(i64, i64)>>::Output;
        #[inline]
        fn eq_all(self, key: ConnettoSettlementKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(self, (key.writer_id, key.seq))
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        connetto_settlements, ::connetto_schema_sync::connetto_writers
    );
}
#[cfg(feature = "models")]
pub use connetto_settlements_model::*;
#[cfg(feature = "models")]
pub mod connetto_sync_event_downloads_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Archive details of data download events.
    #[table_model(ancestors(connetto_schema_sync::connetto_sync_events))]
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(
        default(
            connetto_schema_sync::connetto_sync_events::operation,
            ::connetto_schema_sync::public_connetto_sync_operation::ConnettoSyncOperation::DataDownloaded
        )
    )]
    #[diesel(table_name = connetto_sync_event_downloads)]
    pub struct ConnettoSyncEventDownload {
        ///Synchronization event these details describe.
        #[infallible]
        id: i64,
        ///Data download operation of the event.
        #[table_model(generated)]
        #[diesel(
            sql_type = ::connetto_schema_sync::public_connetto_sync_operation::sql_types::ConnettoSyncOperation
        )]
        operation: ::connetto_schema_sync::public_connetto_sync_operation::ConnettoSyncOperation,
        ///Query list hash of 32 bytes.
        query_list_hash: Vec<u8>,
        ///Size in bytes of the archive a download produced.
        archive_size: i64,
    }
    impl ::diesel_builders::ValidateColumn<
        connetto_sync_event_downloads::query_list_hash,
    >
    for <connetto_sync_event_downloads::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(query_list_hash: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if query_list_hash.len() != 32usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_sync_event_downloads::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::connetto_sync_event_downloads::query_list_hash::NAME],
                        "octet_length(query_list_hash) = 32",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_sync_event_downloads::archive_size>
    for <connetto_sync_event_downloads::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(archive_size: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if archive_size < &0i64 {
                return Err(
                    ::validation_errors::ValidationError::greater_than_value(
                        <crate::connetto_sync_event_downloads::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_sync_event_downloads::archive_size::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::GetColumn<connetto_schema_sync::connetto_sync_events::id>
    for ConnettoSyncEventDownload {
        fn get_column_ref(
            &self,
        ) -> &<connetto_sync_event_downloads::id as ::diesel_builders::ColumnTyped>::ColumnType {
            &self.id
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        connetto_sync_event_downloads, ::connetto_schema_sync::connetto_sync_events
    );
}
#[cfg(feature = "models")]
pub use connetto_sync_event_downloads_model::*;
#[cfg(feature = "models")]
pub mod connetto_sync_event_writes_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Write delivery details of synchronization events.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[table_model(
        foreign_key(
            (id, operation),
            (
                ::connetto_schema_sync::connetto_sync_events::id,
                ::connetto_schema_sync::connetto_sync_events::operation
            )
        )
    )]
    #[diesel(table_name = connetto_sync_event_writes)]
    pub struct ConnettoSyncEventWrite {
        ///Synchronization event these details describe.
        #[infallible]
        id: i64,
        ///Write delivery operation of the event.
        #[diesel(
            sql_type = ::connetto_schema_sync::public_connetto_sync_operation::sql_types::ConnettoSyncOperation
        )]
        operation: ::connetto_schema_sync::public_connetto_sync_operation::ConnettoSyncOperation,
        ///Writer of the write the event concerns.
        #[infallible]
        writer_id: i64,
        ///Positive sequence of the write the event concerns.
        seq: i64,
        ///Delivery path of the stored settlement.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema_sync::public_connetto_settle_path::sql_types::ConnettoSettlePath
        )]
        path: ::connetto_schema_sync::public_connetto_settle_path::ConnettoSettlePath,
        ///Delivery path of the arriving copy.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema_sync::public_connetto_settle_path::sql_types::ConnettoSettlePath
        )]
        other_path: ::connetto_schema_sync::public_connetto_settle_path::ConnettoSettlePath,
    }
    impl ::diesel_builders::ValidateColumn<connetto_sync_event_writes::operation>
    for <connetto_sync_event_writes::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(
            operation: &::connetto_schema_sync::public_connetto_sync_operation::ConnettoSyncOperation,
        ) -> Result<(), Self::Error> {
            use diesel::Column;
            if !(((*operation
                == ::connetto_schema_sync::public_connetto_sync_operation::ConnettoSyncOperation::WriteForked)
                || (*operation
                    == ::connetto_schema_sync::public_connetto_sync_operation::ConnettoSyncOperation::WriteRedelivered))
                || (*operation
                    == ::connetto_schema_sync::public_connetto_sync_operation::ConnettoSyncOperation::WriteCouriered))
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_sync_event_writes::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::connetto_sync_event_writes::operation::NAME],
                        "operation = ANY(ARRAY['write_forked'::connetto_sync_operation, 'write_redelivered'::connetto_sync_operation, 'write_couriered'::connetto_sync_operation])",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_sync_event_writes::seq>
    for <connetto_sync_event_writes::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(seq: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if seq <= &0i64 {
                return Err(
                    ::validation_errors::ValidationError::strictly_greater_than_value(
                        <crate::connetto_sync_event_writes::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_sync_event_writes::seq::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateRecord<connetto_sync_event_writes::table>
    for <connetto_sync_event_writes::table as ::diesel_builders::TableExt>::NewValues {
        #[inline]
        fn validate_record(&self) -> Result<(), ::validation_errors::ValidationError> {
            use diesel::Column;
            if let (Some(operation), Some(path), Some(other_path)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_event_writes::operation,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_event_writes::path,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_event_writes::other_path,
                >>::may_get_column_ref(self),
            )
                && !((*operation
                    != ::connetto_schema_sync::public_connetto_sync_operation::ConnettoSyncOperation::WriteCouriered)
                    || ((*path
                        == ::connetto_schema_sync::public_connetto_settle_path::ConnettoSettlePath::Courier)
                        && (*other_path
                            == ::connetto_schema_sync::public_connetto_settle_path::ConnettoSettlePath::Courier)))
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_sync_event_writes::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_sync_event_writes::operation::NAME,
                            crate::connetto_sync_event_writes::path::NAME,
                            crate::connetto_sync_event_writes::other_path::NAME,
                        ],
                        "(operation <> 'write_couriered'::connetto_sync_operation) OR ((path = 'courier'::connetto_settle_path) AND (other_path = 'courier'::connetto_settle_path))",
                    ),
                );
            }
            Ok(())
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        connetto_sync_event_writes, ::connetto_schema_sync::connetto_sync_events
    );
}
#[cfg(feature = "models")]
pub use connetto_sync_event_writes_model::*;
#[cfg(feature = "models")]
pub mod connetto_sync_events_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Synchronization events retained after their accounts and writers are gone.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[table_model(surrogate_key)]
    #[diesel(table_name = connetto_sync_events)]
    pub struct ConnettoSyncEvent {
        ///Database generated sync event identifier.
        id: i64,
        ///Event time, defaulting to the current transaction time.
        #[table_model(database_default)]
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        at: ::rosetta_utc::TimestampUTC,
        ///Synchronization operation the event records.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema_sync::public_connetto_sync_operation::sql_types::ConnettoSyncOperation
        )]
        operation: ::connetto_schema_sync::public_connetto_sync_operation::ConnettoSyncOperation,
        ///Login session that caused the event, if any.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        session_id: Option<::rosetta_uuid::Uuid>,
        ///Account the event concerns.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        user_id: Option<::rosetta_uuid::Uuid>,
        ///Operator who acted on a data request made without a session.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        operator_id: Option<::rosetta_uuid::Uuid>,
        ///Account that couriered a write or carried content.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        courier_user_id: Option<::rosetta_uuid::Uuid>,
        ///Content identifier of 32 bytes.
        file_id: Option<Vec<u8>>,
    }
    ::diesel_builders::prelude::unique_index!(
        connetto_sync_events::id, connetto_sync_events::operation
    );
    impl ::diesel_builders::ValidateColumn<connetto_sync_events::file_id>
    for <connetto_sync_events::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(file_id: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if file_id.len() != 32usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_sync_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::connetto_sync_events::file_id::NAME],
                        "octet_length(file_id) = 32",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateRecord<connetto_sync_events::table>
    for <connetto_sync_events::table as ::diesel_builders::TableExt>::NewValues {
        #[inline]
        fn validate_record(&self) -> Result<(), ::validation_errors::ValidationError> {
            use diesel::Column;
            if let (Some(operation), Some(session_id), Some(courier_user_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::operation,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::session_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::courier_user_id,
                >>::may_get_column_ref(self),
            )
                && !((*operation
                    != ::connetto_schema_sync::public_connetto_sync_operation::ConnettoSyncOperation::WriteCouriered)
                    || ((*session_id).is_some() && (*courier_user_id).is_some()))
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_sync_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_sync_events::operation::NAME,
                            crate::connetto_sync_events::session_id::NAME,
                            crate::connetto_sync_events::courier_user_id::NAME,
                        ],
                        "(operation <> 'write_couriered'::connetto_sync_operation) OR ((session_id IS NOT NULL) AND (courier_user_id IS NOT NULL))",
                    ),
                );
            }
            if let (Some(operation), Some(courier_user_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::operation,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::courier_user_id,
                >>::may_get_column_ref(self),
            )
                && !((*courier_user_id).is_none()
                    || ((*operation
                        == ::connetto_schema_sync::public_connetto_sync_operation::ConnettoSyncOperation::WriteCouriered)
                        || (*operation
                            == ::connetto_schema_sync::public_connetto_sync_operation::ConnettoSyncOperation::ContentCarried)))
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_sync_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_sync_events::courier_user_id::NAME,
                            crate::connetto_sync_events::operation::NAME,
                        ],
                        "(courier_user_id IS NULL) OR (operation = ANY(ARRAY['write_couriered'::connetto_sync_operation, 'content_carried'::connetto_sync_operation]))",
                    ),
                );
            }
            if let (Some(operation), Some(operator_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::operation,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::operator_id,
                >>::may_get_column_ref(self),
            )
                && !((*operator_id).is_none()
                    || ((*operation
                        == ::connetto_schema_sync::public_connetto_sync_operation::ConnettoSyncOperation::DataDownloaded)
                        || (*operation
                            == ::connetto_schema_sync::public_connetto_sync_operation::ConnettoSyncOperation::DataErased)))
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_sync_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_sync_events::operator_id::NAME,
                            crate::connetto_sync_events::operation::NAME,
                        ],
                        "(operator_id IS NULL) OR (operation = ANY(ARRAY['data_downloaded'::connetto_sync_operation, 'data_erased'::connetto_sync_operation]))",
                    ),
                );
            }
            if let (
                Some(operation),
                Some(session_id),
                Some(user_id),
                Some(operator_id),
            ) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::operation,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::session_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::user_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::operator_id,
                >>::may_get_column_ref(self),
            )
                && !(((*operation
                    != ::connetto_schema_sync::public_connetto_sync_operation::ConnettoSyncOperation::DataDownloaded)
                    && (*operation
                        != ::connetto_schema_sync::public_connetto_sync_operation::ConnettoSyncOperation::DataErased))
                    || ((*user_id).is_some()
                        && ((*session_id).is_none() != (*operator_id).is_none())))
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_sync_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_sync_events::operation::NAME,
                            crate::connetto_sync_events::user_id::NAME,
                            crate::connetto_sync_events::session_id::NAME,
                            crate::connetto_sync_events::operator_id::NAME,
                        ],
                        "(operation <> ALL(ARRAY['data_downloaded'::connetto_sync_operation, 'data_erased'::connetto_sync_operation])) OR ((user_id IS NOT NULL) AND ((session_id IS NULL) <> (operator_id IS NULL)))",
                    ),
                );
            }
            if let (Some(operation), Some(file_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::operation,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::file_id,
                >>::may_get_column_ref(self),
            )
                && (*operation
                    == ::connetto_schema_sync::public_connetto_sync_operation::ConnettoSyncOperation::ContentCarried)
                    != file_id.as_ref().is_some()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_sync_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_sync_events::operation::NAME,
                            crate::connetto_sync_events::file_id::NAME,
                        ],
                        "(operation = 'content_carried'::connetto_sync_operation) = (file_id IS NOT NULL)",
                    ),
                );
            }
            if let (Some(operation), Some(session_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::operation,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::session_id,
                >>::may_get_column_ref(self),
            )
                && !((*operation
                    != ::connetto_schema_sync::public_connetto_sync_operation::ConnettoSyncOperation::ContentCarried)
                    || (*session_id).is_some())
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_sync_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_sync_events::operation::NAME,
                            crate::connetto_sync_events::session_id::NAME,
                        ],
                        "(operation <> 'content_carried'::connetto_sync_operation) OR (session_id IS NOT NULL)",
                    ),
                );
            }
            Ok(())
        }
    }
}
#[cfg(feature = "models")]
pub use connetto_sync_events_model::*;
#[cfg(feature = "models")]
pub mod connetto_writers_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Server-issued writers, each a device key or a number issued under a secret, with the frontier of its settled writes.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[table_model(surrogate_key)]
    #[diesel(table_name = connetto_writers)]
    pub struct ConnettoWriter {
        ///Database-generated writer number.
        id: i64,
        ///Account the writer belongs to, kept after the account is erased, or `NULL` for an anonymous caller.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        user_id: Option<::rosetta_uuid::Uuid>,
        ///Login session holding a number writer issued to a caller with no identity.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        session_id: Option<::rosetta_uuid::Uuid>,
        ///32-byte identifier of the device key of a device writer.
        device_key: Option<Vec<u8>>,
        ///Highest settled sequence, `0` before the first settlement.
        #[table_model(database_default)]
        frontier: i64,
        ///32-byte chain hash of the frontier entry, `NULL` before the first settlement.
        head: Option<Vec<u8>>,
        ///Time the writer retired, stamped by the database, or `NULL` while it writes.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        retired_at: Option<::rosetta_utc::TimestampUTC>,
        ///32-byte hash of the secret a number writer is issued under.
        secret_hash: Option<Vec<u8>>,
    }
    ::diesel_builders::prelude::unique_index!(connetto_writers::device_key);
    impl ::diesel_builders::ValidateColumn<connetto_writers::device_key>
    for <connetto_writers::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(device_key: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if device_key.len() != 32usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_writers::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::connetto_writers::device_key::NAME],
                        "octet_length(device_key) = 32",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_writers::frontier>
    for <connetto_writers::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(frontier: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if frontier < &0i64 {
                return Err(
                    ::validation_errors::ValidationError::greater_than_value(
                        <crate::connetto_writers::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_writers::frontier::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_writers::head>
    for <connetto_writers::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(head: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if head.len() != 32usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_writers::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::connetto_writers::head::NAME],
                        "octet_length(head) = 32",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_writers::secret_hash>
    for <connetto_writers::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(secret_hash: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if secret_hash.len() != 32usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_writers::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::connetto_writers::secret_hash::NAME],
                        "octet_length(secret_hash) = 32",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateRecord<connetto_writers::table>
    for <connetto_writers::table as ::diesel_builders::TableExt>::NewValues {
        #[inline]
        fn validate_record(&self) -> Result<(), ::validation_errors::ValidationError> {
            use diesel::Column;
            if let (Some(frontier), Some(head)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_writers::frontier,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_writers::head,
                >>::may_get_column_ref(self),
            ) && (*frontier == 0i64) != head.as_ref().is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_writers::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_writers::frontier::NAME,
                            crate::connetto_writers::head::NAME,
                        ],
                        "(frontier = 0) = (head IS NULL)",
                    ),
                );
            }
            if let (Some(device_key), Some(secret_hash)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_writers::device_key,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_writers::secret_hash,
                >>::may_get_column_ref(self),
            ) && !(device_key.as_ref().is_none() || secret_hash.as_ref().is_none())
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_writers::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_writers::device_key::NAME,
                            crate::connetto_writers::secret_hash::NAME,
                        ],
                        "(device_key IS NULL) OR (secret_hash IS NULL)",
                    ),
                );
            }
            if let (Some(user_id), Some(session_id), Some(device_key)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_writers::user_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_writers::session_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_writers::device_key,
                >>::may_get_column_ref(self),
            )
                && !((*session_id).is_none()
                    || (device_key.as_ref().is_none() && (*user_id).is_none()))
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_writers::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_writers::session_id::NAME,
                            crate::connetto_writers::device_key::NAME,
                            crate::connetto_writers::user_id::NAME,
                        ],
                        "(session_id IS NULL) OR ((device_key IS NULL) AND (user_id IS NULL))",
                    ),
                );
            }
            Ok(())
        }
    }
}
#[cfg(feature = "models")]
pub use connetto_writers_model::*;
