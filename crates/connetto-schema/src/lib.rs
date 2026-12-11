#![allow(
    ambiguous_glob_reexports,
    reason = "TableModel trait names can collide across tables"
)]
extern crate self as connetto_schema;
/// The description of the workspace, which `synql` parses as a
/// `BaseWorkspace` to generate another schema on top of it.
pub const DESCRIPTION: &str = include_str!("../synql.toml");
pub const CORE_SQL: &str = include_str!("../core.sql");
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
        #[diesel(postgres_type(name = "connetto_change_op"))]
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
        #[diesel(postgres_type(name = "connetto_chunk_state"))]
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
pub mod public_connetto_settle_outcome {
    pub mod sql_types {
        #[derive(
            Debug,
            Clone,
            Copy,
            ::diesel::query_builder::QueryId,
            ::diesel::sql_types::SqlType
        )]
        #[diesel(postgres_type(name = "connetto_settle_outcome"))]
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
        #[diesel(postgres_type(name = "connetto_settle_path"))]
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
        #[diesel(postgres_type(name = "connetto_sync_operation"))]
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
pub mod authz_account_operation {
    pub mod sql_types {
        #[derive(
            Debug,
            Clone,
            Copy,
            ::diesel::query_builder::QueryId,
            ::diesel::sql_types::SqlType
        )]
        #[diesel(postgres_type(name = "account_operation", schema = "authz"))]
        #[cfg_attr(feature = "sqlite", diesel(sqlite_type(name = "Text")))]
        pub struct AccountOperation;
    }
    #[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(::diesel::AsExpression, ::diesel::FromSqlRow)]
    #[diesel(sql_type = self::sql_types::AccountOperation)]
    pub enum AccountOperation {
        #[serde(rename = "logged_in")]
        LoggedIn,
        #[serde(rename = "logged_out")]
        LoggedOut,
        #[serde(rename = "session_revoked")]
        SessionRevoked,
        #[serde(rename = "token_replayed")]
        TokenReplayed,
        #[serde(rename = "ended_by_owner")]
        EndedByOwner,
        #[serde(rename = "ended_all")]
        EndedAll,
        #[serde(rename = "ended_others")]
        EndedOthers,
        #[serde(rename = "ended_by_ban")]
        EndedByBan,
        #[serde(rename = "capability_minted")]
        CapabilityMinted,
        #[serde(rename = "permission_change")]
        PermissionChange,
        #[serde(rename = "banned")]
        Banned,
        #[serde(rename = "ban_lifted")]
        BanLifted,
        #[serde(rename = "bot_registered")]
        BotRegistered,
        #[serde(rename = "bot_list_registered")]
        BotListRegistered,
        #[serde(rename = "bot_key_rotated")]
        BotKeyRotated,
        #[serde(rename = "bot_removed")]
        BotRemoved,
        #[serde(rename = "bot_login_refused")]
        BotLoginRefused,
    }
    impl ::diesel::serialize::ToSql<self::sql_types::AccountOperation, ::diesel::pg::Pg>
    for AccountOperation {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::pg::Pg>,
        ) -> ::diesel::serialize::Result {
            let label: &[u8] = match *self {
                Self::LoggedIn => b"logged_in",
                Self::LoggedOut => b"logged_out",
                Self::SessionRevoked => b"session_revoked",
                Self::TokenReplayed => b"token_replayed",
                Self::EndedByOwner => b"ended_by_owner",
                Self::EndedAll => b"ended_all",
                Self::EndedOthers => b"ended_others",
                Self::EndedByBan => b"ended_by_ban",
                Self::CapabilityMinted => b"capability_minted",
                Self::PermissionChange => b"permission_change",
                Self::Banned => b"banned",
                Self::BanLifted => b"ban_lifted",
                Self::BotRegistered => b"bot_registered",
                Self::BotListRegistered => b"bot_list_registered",
                Self::BotKeyRotated => b"bot_key_rotated",
                Self::BotRemoved => b"bot_removed",
                Self::BotLoginRefused => b"bot_login_refused",
            };
            ::std::io::Write::write_all(out, label)?;
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    impl ::diesel::deserialize::FromSql<
        self::sql_types::AccountOperation,
        ::diesel::pg::Pg,
    > for AccountOperation {
        fn from_sql(
            value: ::diesel::pg::PgValue<'_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.as_bytes() {
                b"logged_in" => Ok(Self::LoggedIn),
                b"logged_out" => Ok(Self::LoggedOut),
                b"session_revoked" => Ok(Self::SessionRevoked),
                b"token_replayed" => Ok(Self::TokenReplayed),
                b"ended_by_owner" => Ok(Self::EndedByOwner),
                b"ended_all" => Ok(Self::EndedAll),
                b"ended_others" => Ok(Self::EndedOthers),
                b"ended_by_ban" => Ok(Self::EndedByBan),
                b"capability_minted" => Ok(Self::CapabilityMinted),
                b"permission_change" => Ok(Self::PermissionChange),
                b"banned" => Ok(Self::Banned),
                b"ban_lifted" => Ok(Self::BanLifted),
                b"bot_registered" => Ok(Self::BotRegistered),
                b"bot_list_registered" => Ok(Self::BotListRegistered),
                b"bot_key_rotated" => Ok(Self::BotKeyRotated),
                b"bot_removed" => Ok(Self::BotRemoved),
                b"bot_login_refused" => Ok(Self::BotLoginRefused),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {}",
                            "authz.account_operation", String::from_utf8_lossy(unknown)
                        )
                            .into(),
                    )
                }
            }
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::serialize::ToSql<
        self::sql_types::AccountOperation,
        ::diesel::sqlite::Sqlite,
    > for AccountOperation {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::sqlite::Sqlite>,
        ) -> ::diesel::serialize::Result {
            out.set_value(
                match *self {
                    Self::LoggedIn => "logged_in",
                    Self::LoggedOut => "logged_out",
                    Self::SessionRevoked => "session_revoked",
                    Self::TokenReplayed => "token_replayed",
                    Self::EndedByOwner => "ended_by_owner",
                    Self::EndedAll => "ended_all",
                    Self::EndedOthers => "ended_others",
                    Self::EndedByBan => "ended_by_ban",
                    Self::CapabilityMinted => "capability_minted",
                    Self::PermissionChange => "permission_change",
                    Self::Banned => "banned",
                    Self::BanLifted => "ban_lifted",
                    Self::BotRegistered => "bot_registered",
                    Self::BotListRegistered => "bot_list_registered",
                    Self::BotKeyRotated => "bot_key_rotated",
                    Self::BotRemoved => "bot_removed",
                    Self::BotLoginRefused => "bot_login_refused",
                },
            );
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::deserialize::FromSql<
        self::sql_types::AccountOperation,
        ::diesel::sqlite::Sqlite,
    > for AccountOperation {
        fn from_sql(
            mut value: ::diesel::sqlite::SqliteValue<'_, '_, '_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.read_text() {
                "logged_in" => Ok(Self::LoggedIn),
                "logged_out" => Ok(Self::LoggedOut),
                "session_revoked" => Ok(Self::SessionRevoked),
                "token_replayed" => Ok(Self::TokenReplayed),
                "ended_by_owner" => Ok(Self::EndedByOwner),
                "ended_all" => Ok(Self::EndedAll),
                "ended_others" => Ok(Self::EndedOthers),
                "ended_by_ban" => Ok(Self::EndedByBan),
                "capability_minted" => Ok(Self::CapabilityMinted),
                "permission_change" => Ok(Self::PermissionChange),
                "banned" => Ok(Self::Banned),
                "ban_lifted" => Ok(Self::BanLifted),
                "bot_registered" => Ok(Self::BotRegistered),
                "bot_list_registered" => Ok(Self::BotListRegistered),
                "bot_key_rotated" => Ok(Self::BotKeyRotated),
                "bot_removed" => Ok(Self::BotRemoved),
                "bot_login_refused" => Ok(Self::BotLoginRefused),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {unknown}",
                            "authz.account_operation"
                        )
                            .into(),
                    )
                }
            }
        }
    }
}
#[cfg(feature = "models")]
pub mod authz_audit_operation {
    pub mod sql_types {
        #[derive(
            Debug,
            Clone,
            Copy,
            ::diesel::query_builder::QueryId,
            ::diesel::sql_types::SqlType
        )]
        #[diesel(postgres_type(name = "audit_operation", schema = "authz"))]
        #[cfg_attr(feature = "sqlite", diesel(sqlite_type(name = "Text")))]
        pub struct AuditOperation;
    }
    #[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(::diesel::AsExpression, ::diesel::FromSqlRow)]
    #[diesel(sql_type = self::sql_types::AuditOperation)]
    pub enum AuditOperation {
        #[serde(rename = "INSERT")]
        Insert,
        #[serde(rename = "UPDATE")]
        Update,
        #[serde(rename = "DELETE")]
        Delete,
    }
    impl ::diesel::serialize::ToSql<self::sql_types::AuditOperation, ::diesel::pg::Pg>
    for AuditOperation {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::pg::Pg>,
        ) -> ::diesel::serialize::Result {
            let label: &[u8] = match *self {
                Self::Insert => b"INSERT",
                Self::Update => b"UPDATE",
                Self::Delete => b"DELETE",
            };
            ::std::io::Write::write_all(out, label)?;
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    impl ::diesel::deserialize::FromSql<
        self::sql_types::AuditOperation,
        ::diesel::pg::Pg,
    > for AuditOperation {
        fn from_sql(
            value: ::diesel::pg::PgValue<'_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.as_bytes() {
                b"INSERT" => Ok(Self::Insert),
                b"UPDATE" => Ok(Self::Update),
                b"DELETE" => Ok(Self::Delete),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {}",
                            "authz.audit_operation", String::from_utf8_lossy(unknown)
                        )
                            .into(),
                    )
                }
            }
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::serialize::ToSql<
        self::sql_types::AuditOperation,
        ::diesel::sqlite::Sqlite,
    > for AuditOperation {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::sqlite::Sqlite>,
        ) -> ::diesel::serialize::Result {
            out.set_value(
                match *self {
                    Self::Insert => "INSERT",
                    Self::Update => "UPDATE",
                    Self::Delete => "DELETE",
                },
            );
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::deserialize::FromSql<
        self::sql_types::AuditOperation,
        ::diesel::sqlite::Sqlite,
    > for AuditOperation {
        fn from_sql(
            mut value: ::diesel::sqlite::SqliteValue<'_, '_, '_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.read_text() {
                "INSERT" => Ok(Self::Insert),
                "UPDATE" => Ok(Self::Update),
                "DELETE" => Ok(Self::Delete),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {unknown}",
                            "authz.audit_operation"
                        )
                            .into(),
                    )
                }
            }
        }
    }
}
#[cfg(feature = "models")]
pub mod authz_device_attestation {
    pub mod sql_types {
        #[derive(
            Debug,
            Clone,
            Copy,
            ::diesel::query_builder::QueryId,
            ::diesel::sql_types::SqlType
        )]
        #[diesel(postgres_type(name = "device_attestation", schema = "authz"))]
        #[cfg_attr(feature = "sqlite", diesel(sqlite_type(name = "Text")))]
        pub struct DeviceAttestation;
    }
    #[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(::diesel::AsExpression, ::diesel::FromSqlRow)]
    #[diesel(sql_type = self::sql_types::DeviceAttestation)]
    pub enum DeviceAttestation {
        #[serde(rename = "chip-proven")]
        ChipProven,
        #[serde(rename = "app-attested")]
        AppAttested,
        #[serde(rename = "unproven")]
        Unproven,
    }
    impl ::diesel::serialize::ToSql<self::sql_types::DeviceAttestation, ::diesel::pg::Pg>
    for DeviceAttestation {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::pg::Pg>,
        ) -> ::diesel::serialize::Result {
            let label: &[u8] = match *self {
                Self::ChipProven => b"chip-proven",
                Self::AppAttested => b"app-attested",
                Self::Unproven => b"unproven",
            };
            ::std::io::Write::write_all(out, label)?;
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    impl ::diesel::deserialize::FromSql<
        self::sql_types::DeviceAttestation,
        ::diesel::pg::Pg,
    > for DeviceAttestation {
        fn from_sql(
            value: ::diesel::pg::PgValue<'_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.as_bytes() {
                b"chip-proven" => Ok(Self::ChipProven),
                b"app-attested" => Ok(Self::AppAttested),
                b"unproven" => Ok(Self::Unproven),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {}",
                            "authz.device_attestation", String::from_utf8_lossy(unknown)
                        )
                            .into(),
                    )
                }
            }
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::serialize::ToSql<
        self::sql_types::DeviceAttestation,
        ::diesel::sqlite::Sqlite,
    > for DeviceAttestation {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::sqlite::Sqlite>,
        ) -> ::diesel::serialize::Result {
            out.set_value(
                match *self {
                    Self::ChipProven => "chip-proven",
                    Self::AppAttested => "app-attested",
                    Self::Unproven => "unproven",
                },
            );
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::deserialize::FromSql<
        self::sql_types::DeviceAttestation,
        ::diesel::sqlite::Sqlite,
    > for DeviceAttestation {
        fn from_sql(
            mut value: ::diesel::sqlite::SqliteValue<'_, '_, '_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.read_text() {
                "chip-proven" => Ok(Self::ChipProven),
                "app-attested" => Ok(Self::AppAttested),
                "unproven" => Ok(Self::Unproven),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {unknown}",
                            "authz.device_attestation"
                        )
                            .into(),
                    )
                }
            }
        }
    }
}
#[cfg(feature = "models")]
pub mod authz_grantee_kind {
    pub mod sql_types {
        #[derive(
            Debug,
            Clone,
            Copy,
            ::diesel::query_builder::QueryId,
            ::diesel::sql_types::SqlType
        )]
        #[diesel(postgres_type(name = "grantee_kind", schema = "authz"))]
        #[cfg_attr(feature = "sqlite", diesel(sqlite_type(name = "Text")))]
        pub struct GranteeKind;
    }
    #[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(::diesel::AsExpression, ::diesel::FromSqlRow)]
    #[diesel(sql_type = self::sql_types::GranteeKind)]
    pub enum GranteeKind {
        #[serde(rename = "user")]
        User,
        #[serde(rename = "installation")]
        Installation,
        #[serde(rename = "team")]
        Team,
        #[serde(rename = "organization")]
        Organization,
        #[serde(rename = "everyone")]
        Everyone,
        #[serde(rename = "signed_in")]
        SignedIn,
        #[serde(rename = "link")]
        Link,
    }
    impl ::diesel::serialize::ToSql<self::sql_types::GranteeKind, ::diesel::pg::Pg>
    for GranteeKind {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::pg::Pg>,
        ) -> ::diesel::serialize::Result {
            let label: &[u8] = match *self {
                Self::User => b"user",
                Self::Installation => b"installation",
                Self::Team => b"team",
                Self::Organization => b"organization",
                Self::Everyone => b"everyone",
                Self::SignedIn => b"signed_in",
                Self::Link => b"link",
            };
            ::std::io::Write::write_all(out, label)?;
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    impl ::diesel::deserialize::FromSql<self::sql_types::GranteeKind, ::diesel::pg::Pg>
    for GranteeKind {
        fn from_sql(
            value: ::diesel::pg::PgValue<'_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.as_bytes() {
                b"user" => Ok(Self::User),
                b"installation" => Ok(Self::Installation),
                b"team" => Ok(Self::Team),
                b"organization" => Ok(Self::Organization),
                b"everyone" => Ok(Self::Everyone),
                b"signed_in" => Ok(Self::SignedIn),
                b"link" => Ok(Self::Link),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {}",
                            "authz.grantee_kind", String::from_utf8_lossy(unknown)
                        )
                            .into(),
                    )
                }
            }
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::serialize::ToSql<
        self::sql_types::GranteeKind,
        ::diesel::sqlite::Sqlite,
    > for GranteeKind {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::sqlite::Sqlite>,
        ) -> ::diesel::serialize::Result {
            out.set_value(
                match *self {
                    Self::User => "user",
                    Self::Installation => "installation",
                    Self::Team => "team",
                    Self::Organization => "organization",
                    Self::Everyone => "everyone",
                    Self::SignedIn => "signed_in",
                    Self::Link => "link",
                },
            );
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::deserialize::FromSql<
        self::sql_types::GranteeKind,
        ::diesel::sqlite::Sqlite,
    > for GranteeKind {
        fn from_sql(
            mut value: ::diesel::sqlite::SqliteValue<'_, '_, '_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.read_text() {
                "user" => Ok(Self::User),
                "installation" => Ok(Self::Installation),
                "team" => Ok(Self::Team),
                "organization" => Ok(Self::Organization),
                "everyone" => Ok(Self::Everyone),
                "signed_in" => Ok(Self::SignedIn),
                "link" => Ok(Self::Link),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {unknown}",
                            "authz.grantee_kind"
                        )
                            .into(),
                    )
                }
            }
        }
    }
}
#[cfg(feature = "models")]
pub mod authz_list_verb {
    pub mod sql_types {
        #[derive(
            Debug,
            Clone,
            Copy,
            ::diesel::query_builder::QueryId,
            ::diesel::sql_types::SqlType
        )]
        #[diesel(postgres_type(name = "list_verb", schema = "authz"))]
        #[cfg_attr(feature = "sqlite", diesel(sqlite_type(name = "Text")))]
        pub struct ListVerb;
    }
    #[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(::diesel::AsExpression, ::diesel::FromSqlRow)]
    #[diesel(sql_type = self::sql_types::ListVerb)]
    pub enum ListVerb {
        #[serde(rename = "read")]
        Read,
        #[serde(rename = "insert")]
        Insert,
        #[serde(rename = "update")]
        Update,
        #[serde(rename = "delete")]
        Delete,
    }
    impl ::diesel::serialize::ToSql<self::sql_types::ListVerb, ::diesel::pg::Pg>
    for ListVerb {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::pg::Pg>,
        ) -> ::diesel::serialize::Result {
            let label: &[u8] = match *self {
                Self::Read => b"read",
                Self::Insert => b"insert",
                Self::Update => b"update",
                Self::Delete => b"delete",
            };
            ::std::io::Write::write_all(out, label)?;
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    impl ::diesel::deserialize::FromSql<self::sql_types::ListVerb, ::diesel::pg::Pg>
    for ListVerb {
        fn from_sql(
            value: ::diesel::pg::PgValue<'_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.as_bytes() {
                b"read" => Ok(Self::Read),
                b"insert" => Ok(Self::Insert),
                b"update" => Ok(Self::Update),
                b"delete" => Ok(Self::Delete),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {}",
                            "authz.list_verb", String::from_utf8_lossy(unknown)
                        )
                            .into(),
                    )
                }
            }
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::serialize::ToSql<self::sql_types::ListVerb, ::diesel::sqlite::Sqlite>
    for ListVerb {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::sqlite::Sqlite>,
        ) -> ::diesel::serialize::Result {
            out.set_value(
                match *self {
                    Self::Read => "read",
                    Self::Insert => "insert",
                    Self::Update => "update",
                    Self::Delete => "delete",
                },
            );
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::deserialize::FromSql<
        self::sql_types::ListVerb,
        ::diesel::sqlite::Sqlite,
    > for ListVerb {
        fn from_sql(
            mut value: ::diesel::sqlite::SqliteValue<'_, '_, '_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.read_text() {
                "read" => Ok(Self::Read),
                "insert" => Ok(Self::Insert),
                "update" => Ok(Self::Update),
                "delete" => Ok(Self::Delete),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {unknown}",
                            "authz.list_verb"
                        )
                            .into(),
                    )
                }
            }
        }
    }
}
#[cfg(feature = "models")]
pub mod authz_membership_state {
    pub mod sql_types {
        #[derive(
            Debug,
            Clone,
            Copy,
            ::diesel::query_builder::QueryId,
            ::diesel::sql_types::SqlType
        )]
        #[diesel(postgres_type(name = "membership_state", schema = "authz"))]
        #[cfg_attr(feature = "sqlite", diesel(sqlite_type(name = "Text")))]
        pub struct MembershipState;
    }
    #[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(::diesel::AsExpression, ::diesel::FromSqlRow)]
    #[diesel(sql_type = self::sql_types::MembershipState)]
    pub enum MembershipState {
        #[serde(rename = "active")]
        Active,
        #[serde(rename = "deactivated")]
        Deactivated,
    }
    impl ::diesel::serialize::ToSql<self::sql_types::MembershipState, ::diesel::pg::Pg>
    for MembershipState {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::pg::Pg>,
        ) -> ::diesel::serialize::Result {
            let label: &[u8] = match *self {
                Self::Active => b"active",
                Self::Deactivated => b"deactivated",
            };
            ::std::io::Write::write_all(out, label)?;
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    impl ::diesel::deserialize::FromSql<
        self::sql_types::MembershipState,
        ::diesel::pg::Pg,
    > for MembershipState {
        fn from_sql(
            value: ::diesel::pg::PgValue<'_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.as_bytes() {
                b"active" => Ok(Self::Active),
                b"deactivated" => Ok(Self::Deactivated),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {}",
                            "authz.membership_state", String::from_utf8_lossy(unknown)
                        )
                            .into(),
                    )
                }
            }
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::serialize::ToSql<
        self::sql_types::MembershipState,
        ::diesel::sqlite::Sqlite,
    > for MembershipState {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::sqlite::Sqlite>,
        ) -> ::diesel::serialize::Result {
            out.set_value(
                match *self {
                    Self::Active => "active",
                    Self::Deactivated => "deactivated",
                },
            );
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::deserialize::FromSql<
        self::sql_types::MembershipState,
        ::diesel::sqlite::Sqlite,
    > for MembershipState {
        fn from_sql(
            mut value: ::diesel::sqlite::SqliteValue<'_, '_, '_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.read_text() {
                "active" => Ok(Self::Active),
                "deactivated" => Ok(Self::Deactivated),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {unknown}",
                            "authz.membership_state"
                        )
                            .into(),
                    )
                }
            }
        }
    }
}
#[cfg(feature = "models")]
pub mod authz_resource_kind {
    pub mod sql_types {
        #[derive(
            Debug,
            Clone,
            Copy,
            ::diesel::query_builder::QueryId,
            ::diesel::sql_types::SqlType
        )]
        #[diesel(postgres_type(name = "resource_kind", schema = "authz"))]
        #[cfg_attr(feature = "sqlite", diesel(sqlite_type(name = "Text")))]
        pub struct ResourceKind;
    }
    #[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(::diesel::AsExpression, ::diesel::FromSqlRow)]
    #[diesel(sql_type = self::sql_types::ResourceKind)]
    pub enum ResourceKind {
        #[serde(rename = "organization")]
        Organization,
        #[serde(rename = "folder")]
        Folder,
        #[serde(rename = "project")]
        Project,
        #[serde(rename = "ownable")]
        Ownable,
    }
    impl ::diesel::serialize::ToSql<self::sql_types::ResourceKind, ::diesel::pg::Pg>
    for ResourceKind {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::pg::Pg>,
        ) -> ::diesel::serialize::Result {
            let label: &[u8] = match *self {
                Self::Organization => b"organization",
                Self::Folder => b"folder",
                Self::Project => b"project",
                Self::Ownable => b"ownable",
            };
            ::std::io::Write::write_all(out, label)?;
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    impl ::diesel::deserialize::FromSql<self::sql_types::ResourceKind, ::diesel::pg::Pg>
    for ResourceKind {
        fn from_sql(
            value: ::diesel::pg::PgValue<'_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.as_bytes() {
                b"organization" => Ok(Self::Organization),
                b"folder" => Ok(Self::Folder),
                b"project" => Ok(Self::Project),
                b"ownable" => Ok(Self::Ownable),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {}",
                            "authz.resource_kind", String::from_utf8_lossy(unknown)
                        )
                            .into(),
                    )
                }
            }
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::serialize::ToSql<
        self::sql_types::ResourceKind,
        ::diesel::sqlite::Sqlite,
    > for ResourceKind {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::sqlite::Sqlite>,
        ) -> ::diesel::serialize::Result {
            out.set_value(
                match *self {
                    Self::Organization => "organization",
                    Self::Folder => "folder",
                    Self::Project => "project",
                    Self::Ownable => "ownable",
                },
            );
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::deserialize::FromSql<
        self::sql_types::ResourceKind,
        ::diesel::sqlite::Sqlite,
    > for ResourceKind {
        fn from_sql(
            mut value: ::diesel::sqlite::SqliteValue<'_, '_, '_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.read_text() {
                "organization" => Ok(Self::Organization),
                "folder" => Ok(Self::Folder),
                "project" => Ok(Self::Project),
                "ownable" => Ok(Self::Ownable),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {unknown}",
                            "authz.resource_kind"
                        )
                            .into(),
                    )
                }
            }
        }
    }
}
#[cfg(feature = "models")]
pub mod authz_role {
    pub mod sql_types {
        #[derive(
            Debug,
            Clone,
            Copy,
            ::diesel::query_builder::QueryId,
            ::diesel::sql_types::SqlType
        )]
        #[diesel(postgres_type(name = "role", schema = "authz"))]
        #[cfg_attr(feature = "sqlite", diesel(sqlite_type(name = "Text")))]
        pub struct Role;
    }
    #[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(::diesel::AsExpression, ::diesel::FromSqlRow)]
    #[diesel(sql_type = self::sql_types::Role)]
    pub enum Role {
        #[serde(rename = "reader")]
        Reader,
        #[serde(rename = "writer")]
        Writer,
        #[serde(rename = "admin")]
        Admin,
    }
    impl ::diesel::serialize::ToSql<self::sql_types::Role, ::diesel::pg::Pg> for Role {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::pg::Pg>,
        ) -> ::diesel::serialize::Result {
            let label: &[u8] = match *self {
                Self::Reader => b"reader",
                Self::Writer => b"writer",
                Self::Admin => b"admin",
            };
            ::std::io::Write::write_all(out, label)?;
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    impl ::diesel::deserialize::FromSql<self::sql_types::Role, ::diesel::pg::Pg>
    for Role {
        fn from_sql(
            value: ::diesel::pg::PgValue<'_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.as_bytes() {
                b"reader" => Ok(Self::Reader),
                b"writer" => Ok(Self::Writer),
                b"admin" => Ok(Self::Admin),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {}", "authz.role",
                            String::from_utf8_lossy(unknown)
                        )
                            .into(),
                    )
                }
            }
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::serialize::ToSql<self::sql_types::Role, ::diesel::sqlite::Sqlite>
    for Role {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::sqlite::Sqlite>,
        ) -> ::diesel::serialize::Result {
            out.set_value(
                match *self {
                    Self::Reader => "reader",
                    Self::Writer => "writer",
                    Self::Admin => "admin",
                },
            );
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::deserialize::FromSql<self::sql_types::Role, ::diesel::sqlite::Sqlite>
    for Role {
        fn from_sql(
            mut value: ::diesel::sqlite::SqliteValue<'_, '_, '_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.read_text() {
                "reader" => Ok(Self::Reader),
                "writer" => Ok(Self::Writer),
                "admin" => Ok(Self::Admin),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {unknown}",
                            "authz.role"
                        )
                            .into(),
                    )
                }
            }
        }
    }
}
#[cfg(feature = "models")]
pub mod authz_team_role {
    pub mod sql_types {
        #[derive(
            Debug,
            Clone,
            Copy,
            ::diesel::query_builder::QueryId,
            ::diesel::sql_types::SqlType
        )]
        #[diesel(postgres_type(name = "team_role", schema = "authz"))]
        #[cfg_attr(feature = "sqlite", diesel(sqlite_type(name = "Text")))]
        pub struct TeamRole;
    }
    #[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(::diesel::AsExpression, ::diesel::FromSqlRow)]
    #[diesel(sql_type = self::sql_types::TeamRole)]
    pub enum TeamRole {
        #[serde(rename = "member")]
        Member,
        #[serde(rename = "admin")]
        Admin,
    }
    impl ::diesel::serialize::ToSql<self::sql_types::TeamRole, ::diesel::pg::Pg>
    for TeamRole {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::pg::Pg>,
        ) -> ::diesel::serialize::Result {
            let label: &[u8] = match *self {
                Self::Member => b"member",
                Self::Admin => b"admin",
            };
            ::std::io::Write::write_all(out, label)?;
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    impl ::diesel::deserialize::FromSql<self::sql_types::TeamRole, ::diesel::pg::Pg>
    for TeamRole {
        fn from_sql(
            value: ::diesel::pg::PgValue<'_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.as_bytes() {
                b"member" => Ok(Self::Member),
                b"admin" => Ok(Self::Admin),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {}",
                            "authz.team_role", String::from_utf8_lossy(unknown)
                        )
                            .into(),
                    )
                }
            }
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::serialize::ToSql<self::sql_types::TeamRole, ::diesel::sqlite::Sqlite>
    for TeamRole {
        fn to_sql<'b>(
            &'b self,
            out: &mut ::diesel::serialize::Output<'b, '_, ::diesel::sqlite::Sqlite>,
        ) -> ::diesel::serialize::Result {
            out.set_value(
                match *self {
                    Self::Member => "member",
                    Self::Admin => "admin",
                },
            );
            Ok(::diesel::serialize::IsNull::No)
        }
    }
    #[cfg(feature = "sqlite")]
    impl ::diesel::deserialize::FromSql<
        self::sql_types::TeamRole,
        ::diesel::sqlite::Sqlite,
    > for TeamRole {
        fn from_sql(
            mut value: ::diesel::sqlite::SqliteValue<'_, '_, '_>,
        ) -> ::diesel::deserialize::Result<Self> {
            match value.read_text() {
                "member" => Ok(Self::Member),
                "admin" => Ok(Self::Admin),
                unknown => {
                    Err(
                        format!(
                            "Unrecognized label of the `{}` enum type: {unknown}",
                            "authz.team_role"
                        )
                            .into(),
                    )
                }
            }
        }
    }
}
#[cfg(feature = "models")]
pub mod account_events_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Account lifecycle and permission events recorded for auditing.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[table_model(surrogate_key)]
    #[diesel(table_name = account_events)]
    pub struct AccountEvent {
        ///Database-generated account event identifier.
        id: i64,
        ///Event time, defaulting to the current transaction time.
        #[table_model(database_default)]
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        at: ::rosetta_utc::TimestampUTC,
        ///Account operation classified by the `authz.account_operation` enumeration.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema::authz_account_operation::sql_types::AccountOperation
        )]
        operation: ::connetto_schema::authz_account_operation::AccountOperation,
        ///Login session associated with the event, if present.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        session_id: Option<::rosetta_uuid::Uuid>,
        ///User associated with the event, mutually exclusive with an app or installation.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        user_id: Option<::rosetta_uuid::Uuid>,
        ///Namespace of the app associated with the event.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        app_namespace_id: Option<::rosetta_uuid::Uuid>,
        ///Identifier of the app within its recorded namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        app_id: Option<::rosetta_uuid::Uuid>,
        ///Namespace of the installation associated with the event.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_namespace_id: Option<::rosetta_uuid::Uuid>,
        ///Identifier of the installation within its recorded namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_id: Option<::rosetta_uuid::Uuid>,
        ///Operator identifier supplied for the audited action, if present.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        operator_id: Option<::rosetta_uuid::Uuid>,
        ///Name of the affected table, required when a row identifier is recorded.
        table_name: Option<String>,
        ///Namespace of the affected row, when the row has a namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        row_namespace_id: Option<::rosetta_uuid::Uuid>,
        ///Identifier of the affected row in the named table.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        row_id: Option<::rosetta_uuid::Uuid>,
        ///Namespace of the subject associated with the event.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        subject_namespace_id: Option<::rosetta_uuid::Uuid>,
        ///Identifier of the subject within its recorded namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        subject_id: Option<::rosetta_uuid::Uuid>,
        ///Login provider name attached to the event, if present.
        provider: Option<String>,
        ///HTTPS login issuer address attached to the event, if present.
        issuer: Option<String>,
    }
    impl ::diesel_builders::ValidateColumn<account_events::table_name>
    for <account_events::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(table_name: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if table_name.is_empty() {
                return Err(
                    ::validation_errors::ValidationError::empty(
                        <crate::account_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::account_events::table_name::NAME,
                    ),
                );
            }
            if table_name.chars().count() > 63usize {
                return Err(
                    ::validation_errors::ValidationError::exceeds_max_length(
                        <crate::account_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::account_events::table_name::NAME,
                        63usize,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<account_events::provider>
    for <account_events::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(provider: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if !({
                static PATTERN: ::std::sync::LazyLock<::regex::Regex> = ::std::sync::LazyLock::new(||
                {
                    ::regex::Regex::new("(?:\\A[a-z][0-9_a-z]{0,62}\\z)")
                        .expect("synql compiled the pattern when generating this crate")
                });
                PATTERN.is_match(provider.as_str())
            }) {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::account_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::account_events::provider::NAME],
                        "provider ~ '^[a-z][a-z0-9_]{0,62}$'",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<account_events::issuer>
    for <account_events::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(issuer: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if !({
                let text = issuer.as_str();
                'like: {
                    let mut rest = text.chars();
                    if !(rest.next() == Some('h') && rest.next() == Some('t')
                        && rest.next() == Some('t') && rest.next() == Some('p')
                        && rest.next() == Some('s') && rest.next() == Some(':')
                        && rest.next() == Some('/') && rest.next() == Some('/'))
                    {
                        break 'like false;
                    }
                    true
                }
            }) {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::account_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::account_events::issuer::NAME],
                        "issuer LIKE 'https://%'",
                    ),
                );
            }
            if issuer.chars().count() > 2048usize {
                return Err(
                    ::validation_errors::ValidationError::exceeds_max_length(
                        <crate::account_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::account_events::issuer::NAME,
                        2048usize,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateRecord<account_events::table>
    for <account_events::table as ::diesel_builders::TableExt>::NewValues {
        #[inline]
        fn validate_record(&self) -> Result<(), ::validation_errors::ValidationError> {
            use diesel::Column;
            if let (Some(app_namespace_id), Some(app_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    account_events::app_namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    account_events::app_id,
                >>::may_get_column_ref(self),
            ) && (*app_namespace_id).is_none() != (*app_id).is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::account_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::account_events::app_namespace_id::NAME,
                            crate::account_events::app_id::NAME,
                        ],
                        "(app_namespace_id IS NULL) = (app_id IS NULL)",
                    ),
                );
            }
            if let (Some(installation_namespace_id), Some(installation_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    account_events::installation_namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    account_events::installation_id,
                >>::may_get_column_ref(self),
            ) && (*installation_namespace_id).is_none() != (*installation_id).is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::account_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::account_events::installation_namespace_id::NAME,
                            crate::account_events::installation_id::NAME,
                        ],
                        "(installation_namespace_id IS NULL) = (installation_id IS NULL)",
                    ),
                );
            }
            if let (Some(user_id), Some(app_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    account_events::user_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    account_events::app_id,
                >>::may_get_column_ref(self),
            ) && !((*user_id).is_none() || (*app_id).is_none())
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::account_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::account_events::user_id::NAME,
                            crate::account_events::app_id::NAME,
                        ],
                        "user_id IS NULL OR app_id IS NULL",
                    ),
                );
            }
            if let (Some(user_id), Some(installation_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    account_events::user_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    account_events::installation_id,
                >>::may_get_column_ref(self),
            ) && !((*user_id).is_none() || (*installation_id).is_none())
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::account_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::account_events::user_id::NAME,
                            crate::account_events::installation_id::NAME,
                        ],
                        "user_id IS NULL OR installation_id IS NULL",
                    ),
                );
            }
            if let (Some(app_id), Some(installation_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    account_events::app_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    account_events::installation_id,
                >>::may_get_column_ref(self),
            ) && !((*app_id).is_none() || (*installation_id).is_none())
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::account_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::account_events::app_id::NAME,
                            crate::account_events::installation_id::NAME,
                        ],
                        "app_id IS NULL OR installation_id IS NULL",
                    ),
                );
            }
            if let (Some(row_namespace_id), Some(row_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    account_events::row_namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    account_events::row_id,
                >>::may_get_column_ref(self),
            ) && !((*row_namespace_id).is_none() || (*row_id).is_some())
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::account_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::account_events::row_namespace_id::NAME,
                            crate::account_events::row_id::NAME,
                        ],
                        "row_namespace_id IS NULL OR row_id IS NOT NULL",
                    ),
                );
            }
            if let (Some(subject_namespace_id), Some(subject_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    account_events::subject_namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    account_events::subject_id,
                >>::may_get_column_ref(self),
            ) && (*subject_namespace_id).is_none() != (*subject_id).is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::account_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::account_events::subject_namespace_id::NAME,
                            crate::account_events::subject_id::NAME,
                        ],
                        "(subject_namespace_id IS NULL) = (subject_id IS NULL)",
                    ),
                );
            }
            if let (Some(row_id), Some(table_name)) = (
                <Self as diesel_builders::MayGetColumn<
                    account_events::row_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    account_events::table_name,
                >>::may_get_column_ref(self),
            ) && !((*row_id).is_none() || table_name.as_deref().is_some())
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::account_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::account_events::row_id::NAME,
                            crate::account_events::table_name::NAME,
                        ],
                        "row_id IS NULL OR table_name IS NOT NULL",
                    ),
                );
            }
            Ok(())
        }
    }
}
#[cfg(feature = "models")]
pub use account_events_model::*;
#[cfg(feature = "models")]
pub mod agent_consents_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel::Associations,
        ::diesel_builders::prelude::TableModel
    )]
    ///User consent for installations to act as delegated agents.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(belongs_to(connetto_schema::User, foreign_key = user_id))]
    #[diesel(primary_key(user_id, installation_namespace_id, installation_id))]
    #[table_model(foreign_key((user_id), (::connetto_schema::users::id)))]
    #[table_model(
        foreign_key(
            (
                organization_namespace_id,
                organization_id,
                installation_namespace_id,
                installation_id
            ),
            (
                ::connetto_schema::app_installations::organization_namespace_id,
                ::connetto_schema::app_installations::organization_id,
                ::connetto_schema::app_installations::namespace_id,
                ::connetto_schema::app_installations::id
            )
        )
    )]
    #[diesel(table_name = agent_consents)]
    pub struct AgentConsent {
        ///Identity of the user granting consent.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        user_id: ::rosetta_uuid::Uuid,
        ///Namespace of the installation receiving consent.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the installation receiving consent.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_id: ::rosetta_uuid::Uuid,
        ///Namespace of the organization hosting the consented installation.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the organization hosting the consented installation.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///Consent expiration time, absent for indefinite consent.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        expires_at: Option<::rosetta_utc::TimestampUTC>,
        ///Optional percentage of the user's agent allowance allocated to this installation.
        allowance_percent: Option<i32>,
    }
    impl ::diesel_builders::ValidateColumn<agent_consents::allowance_percent>
    for <agent_consents::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(allowance_percent: &i32) -> Result<(), Self::Error> {
            use diesel::Column;
            if allowance_percent < &0i32 {
                return Err(
                    ::validation_errors::ValidationError::greater_than_value(
                        <crate::agent_consents::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::agent_consents::allowance_percent::NAME,
                        0f64,
                    ),
                );
            }
            if allowance_percent > &100i32 {
                return Err(
                    ::validation_errors::ValidationError::smaller_than_value(
                        <crate::agent_consents::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::agent_consents::allowance_percent::NAME,
                        100f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl AgentConsent {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> AgentConsentKey {
            AgentConsentKey {
                user_id: self.user_id,
                installation_namespace_id: self.installation_namespace_id,
                installation_id: self.installation_id,
            }
        }
    }
    ///The primary key of a row of `agent_consents`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct AgentConsentKey {
        ///The `user_id` column of the key.
        pub user_id: ::rosetta_uuid::Uuid,
        ///The `installation_namespace_id` column of the key.
        pub installation_namespace_id: ::rosetta_uuid::Uuid,
        ///The `installation_id` column of the key.
        pub installation_id: ::rosetta_uuid::Uuid,
    }
    ///Sets the primary key of a `agent_consents` row from one key on its builder.
    pub trait SetAgentConsentKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: AgentConsentKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: AgentConsentKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetAgentConsentKey for T
    where
        T: ::diesel::associations::HasTable<Table = agent_consents::table>
            + ::diesel_builders::SetColumn<agent_consents::user_id>
            + ::diesel_builders::SetColumn<agent_consents::installation_namespace_id>
            + ::diesel_builders::SetColumn<agent_consents::installation_id>,
    {
        #[inline]
        fn key_ref(&mut self, key: AgentConsentKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                agent_consents::user_id,
            >::set_column(self, key.user_id);
            ::diesel_builders::SetColumn::<
                agent_consents::installation_namespace_id,
            >::set_column(self, key.installation_namespace_id);
            ::diesel_builders::SetColumn::<
                agent_consents::installation_id,
            >::set_column(self, key.installation_id);
            self
        }
    }
    ///Checks and sets the primary key of a `agent_consents` row from one key on its builder.
    pub trait TrySetAgentConsentKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: AgentConsentKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: AgentConsentKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetAgentConsentKey for T
    where
        T: ::diesel::associations::HasTable<Table = agent_consents::table>
            + ::diesel_builders::TrySetColumn<agent_consents::user_id>
            + ::diesel_builders::TrySetColumn<agent_consents::installation_namespace_id>
            + ::diesel_builders::TrySetColumn<agent_consents::installation_id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<agent_consents::user_id>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                agent_consents::installation_namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                agent_consents::installation_id,
            >>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: AgentConsentKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                agent_consents::user_id,
            >::try_set_column(self, key.user_id)?;
            ::diesel_builders::TrySetColumn::<
                agent_consents::installation_namespace_id,
            >::try_set_column(self, key.installation_namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                agent_consents::installation_id,
            >::try_set_column(self, key.installation_id)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<AgentConsentKey>
    for (
        agent_consents::user_id,
        agent_consents::installation_namespace_id,
        agent_consents::installation_id,
    ) {
        type Output = <(
            agent_consents::user_id,
            agent_consents::installation_namespace_id,
            agent_consents::installation_id,
        ) as ::diesel::expression_methods::EqAll<
            (::rosetta_uuid::Uuid, ::rosetta_uuid::Uuid, ::rosetta_uuid::Uuid),
        >>::Output;
        #[inline]
        fn eq_all(self, key: AgentConsentKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(
                self,
                (key.user_id, key.installation_namespace_id, key.installation_id),
            )
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        agent_consents, ::connetto_schema::app_installations
    );
    ::diesel::allow_tables_to_appear_in_same_query!(
        agent_consents, ::connetto_schema::users
    );
}
#[cfg(feature = "models")]
pub use agent_consents_model::*;
#[cfg(feature = "models")]
pub mod app_blocks_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Platform access blocks for registered application identities.
    #[diesel(primary_key(app_namespace_id, app_id))]
    #[diesel(table_name = app_blocks)]
    pub struct AppBlock {
        ///Namespace of the blocked application.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        app_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the blocked application.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        app_id: ::rosetta_uuid::Uuid,
        ///Application block expiration time, absent for an indefinite block.
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        expires_at: Option<::rosetta_utc::TimestampUTC>,
    }
    impl AppBlock {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> AppBlockKey {
            AppBlockKey {
                app_namespace_id: self.app_namespace_id,
                app_id: self.app_id,
            }
        }
    }
    ///The primary key of a row of `app_blocks`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct AppBlockKey {
        ///The `app_namespace_id` column of the key.
        pub app_namespace_id: ::rosetta_uuid::Uuid,
        ///The `app_id` column of the key.
        pub app_id: ::rosetta_uuid::Uuid,
    }
    ///Sets the primary key of a `app_blocks` row from one key on its builder.
    pub trait SetAppBlockKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: AppBlockKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: AppBlockKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetAppBlockKey for T
    where
        T: ::diesel::associations::HasTable<Table = app_blocks::table>
            + ::diesel_builders::SetColumn<app_blocks::app_namespace_id>
            + ::diesel_builders::SetColumn<app_blocks::app_id>,
    {
        #[inline]
        fn key_ref(&mut self, key: AppBlockKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                app_blocks::app_namespace_id,
            >::set_column(self, key.app_namespace_id);
            ::diesel_builders::SetColumn::<
                app_blocks::app_id,
            >::set_column(self, key.app_id);
            self
        }
    }
    impl ::diesel::expression_methods::EqAll<AppBlockKey>
    for (app_blocks::app_namespace_id, app_blocks::app_id) {
        type Output = <(
            app_blocks::app_namespace_id,
            app_blocks::app_id,
        ) as ::diesel::expression_methods::EqAll<
            (::rosetta_uuid::Uuid, ::rosetta_uuid::Uuid),
        >>::Output;
        #[inline]
        fn eq_all(self, key: AppBlockKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(
                self,
                (key.app_namespace_id, key.app_id),
            )
        }
    }
}
#[cfg(feature = "models")]
pub use app_blocks_model::*;
#[cfg(feature = "models")]
pub mod app_installations_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel::Associations,
        ::diesel_builders::prelude::TableModel
    )]
    ///`owned_namespace_id` is the namespace the installation creates in when it acts alone.
    #[table_model(ancestors(connetto_schema::grantees))]
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(belongs_to(connetto_schema::Namespace, foreign_key = owned_namespace_id))]
    #[diesel(primary_key(namespace_id, id))]
    #[table_model(
        foreign_key(
            (app_namespace_id, app_id, accepted_version),
            (
                ::connetto_schema::app_list_versions::app_namespace_id,
                ::connetto_schema::app_list_versions::app_id,
                ::connetto_schema::app_list_versions::version
            )
        )
    )]
    #[table_model(
        foreign_key(
            (organization_namespace_id, organization_id),
            (
                ::connetto_schema::organizations::namespace_id,
                ::connetto_schema::organizations::id
            )
        )
    )]
    #[table_model(
        foreign_key((owned_namespace_id), (::connetto_schema::namespaces::id))
    )]
    #[table_model(
        default(
            connetto_schema::grantees::kind,
            ::connetto_schema::authz_grantee_kind::GranteeKind::Installation
        )
    )]
    #[diesel(table_name = app_installations)]
    pub struct AppInstallation {
        ///Namespace containing the installation grantee.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        namespace_id: ::rosetta_uuid::Uuid,
        ///Installation identifier within its namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        ///Generated `installation` discriminator for the grantee reference.
        #[table_model(generated)]
        #[diesel(
            sql_type = ::connetto_schema::authz_grantee_kind::sql_types::GranteeKind
        )]
        kind: ::connetto_schema::authz_grantee_kind::GranteeKind,
        ///Namespace of the installed application.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        app_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the installed application.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        app_id: ::rosetta_uuid::Uuid,
        ///Namespace of the organization hosting the installation.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the organization hosting the installation.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///Exclusive namespace in which the installation creates objects when acting alone.
        #[table_model(database_default)]
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        owned_namespace_id: ::rosetta_uuid::Uuid,
        ///Published application access-list version accepted by the installation.
        #[infallible]
        accepted_version: i64,
    }
    ::diesel_builders::prelude::unique_index!(app_installations::owned_namespace_id);
    ::diesel_builders::prelude::unique_index!(
        app_installations::organization_namespace_id, app_installations::organization_id,
        app_installations::namespace_id, app_installations::id
    );
    impl ::diesel_builders::GetColumn<connetto_schema::grantees::namespace_id>
    for AppInstallation {
        fn get_column_ref(
            &self,
        ) -> &<app_installations::namespace_id as ::diesel_builders::ColumnTyped>::ColumnType {
            &self.namespace_id
        }
    }
    impl ::diesel_builders::GetColumn<connetto_schema::grantees::id>
    for AppInstallation {
        fn get_column_ref(
            &self,
        ) -> &<app_installations::id as ::diesel_builders::ColumnTyped>::ColumnType {
            &self.id
        }
    }
    impl AppInstallation {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> AppInstallationKey {
            AppInstallationKey {
                namespace_id: self.namespace_id,
                id: self.id,
            }
        }
        ///Returns the key of the `app_list_versions` row that foreign key `app_installations (app_namespace_id, app_id, accepted_version) REFERENCES app_list_versions (app_namespace_id, app_id, version)` references.
        #[inline]
        #[must_use]
        pub fn app_list_version_key(&self) -> ::connetto_schema::AppListVersionKey {
            ::connetto_schema::AppListVersionKey {
                app_namespace_id: self.app_namespace_id,
                app_id: self.app_id,
                version: self.accepted_version,
            }
        }
        ///Returns the key of the `organizations` row that foreign key `app_installations (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id)` references.
        #[inline]
        #[must_use]
        pub fn organization_key(&self) -> ::connetto_schema::OrganizationKey {
            ::connetto_schema::OrganizationKey {
                namespace_id: self.organization_namespace_id,
                id: self.organization_id,
            }
        }
    }
    ///The primary key of a row of `app_installations`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct AppInstallationKey {
        ///The `namespace_id` column of the key.
        pub namespace_id: ::rosetta_uuid::Uuid,
        ///The `id` column of the key.
        pub id: ::rosetta_uuid::Uuid,
    }
    ///Sets the primary key of a `app_installations` row from one key on its builder.
    pub trait SetAppInstallationKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: AppInstallationKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: AppInstallationKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetAppInstallationKey for T
    where
        T: ::diesel::associations::HasTable<Table = app_installations::table>
            + ::diesel_builders::SetColumn<app_installations::namespace_id>
            + ::diesel_builders::SetColumn<app_installations::id>
            + ::diesel_builders::SetColumn<::connetto_schema::grantees::namespace_id>
            + ::diesel_builders::SetColumn<::connetto_schema::grantees::id>,
    {
        #[inline]
        fn key_ref(&mut self, key: AppInstallationKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                app_installations::namespace_id,
            >::set_column(self, key.namespace_id);
            ::diesel_builders::SetColumn::<
                app_installations::id,
            >::set_column(self, key.id);
            ::diesel_builders::SetColumn::<
                ::connetto_schema::grantees::namespace_id,
            >::set_column(self, key.namespace_id);
            ::diesel_builders::SetColumn::<
                ::connetto_schema::grantees::id,
            >::set_column(self, key.id);
            self
        }
    }
    ///Checks and sets the primary key of a `app_installations` row from one key on its builder.
    pub trait TrySetAppInstallationKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: AppInstallationKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: AppInstallationKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetAppInstallationKey for T
    where
        T: ::diesel::associations::HasTable<Table = app_installations::table>
            + ::diesel_builders::TrySetColumn<app_installations::namespace_id>
            + ::diesel_builders::TrySetColumn<app_installations::id>
            + ::diesel_builders::TrySetColumn<::connetto_schema::grantees::namespace_id>
            + ::diesel_builders::TrySetColumn<::connetto_schema::grantees::id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                app_installations::namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<app_installations::id>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                ::connetto_schema::grantees::namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                ::connetto_schema::grantees::id,
            >>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: AppInstallationKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                app_installations::namespace_id,
            >::try_set_column(self, key.namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                app_installations::id,
            >::try_set_column(self, key.id)?;
            ::diesel_builders::TrySetColumn::<
                ::connetto_schema::grantees::namespace_id,
            >::try_set_column(self, key.namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                ::connetto_schema::grantees::id,
            >::try_set_column(self, key.id)?;
            Ok(self)
        }
    }
    impl From<AppInstallationKey> for ::connetto_schema::GranteeKey {
        #[inline]
        fn from(key: AppInstallationKey) -> Self {
            Self {
                namespace_id: key.namespace_id,
                id: key.id,
            }
        }
    }
    impl ::diesel::expression_methods::EqAll<AppInstallationKey>
    for (app_installations::namespace_id, app_installations::id) {
        type Output = <(
            app_installations::namespace_id,
            app_installations::id,
        ) as ::diesel::expression_methods::EqAll<
            (::rosetta_uuid::Uuid, ::rosetta_uuid::Uuid),
        >>::Output;
        #[inline]
        fn eq_all(self, key: AppInstallationKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(self, (key.namespace_id, key.id))
        }
    }
    ///Sets the `app_namespace_id, app_id, accepted_version` columns of a `app_installations` row from one key on its builder.
    pub trait SetAppInstallationAppListVersionKey: Sized {
        ///Sets `app_namespace_id`, `app_id`, `accepted_version` from `key`.
        fn app_list_version_key_ref(
            &mut self,
            key: ::connetto_schema::AppListVersionKey,
        ) -> &mut Self;
        ///Sets `app_namespace_id`, `app_id`, `accepted_version` from `key`.
        #[inline]
        #[must_use]
        fn app_list_version_key(
            mut self,
            key: ::connetto_schema::AppListVersionKey,
        ) -> Self {
            self.app_list_version_key_ref(key);
            self
        }
    }
    impl<T> SetAppInstallationAppListVersionKey for T
    where
        T: ::diesel_builders::SetColumn<app_installations::app_namespace_id>
            + ::diesel_builders::SetColumn<app_installations::app_id>
            + ::diesel_builders::SetColumn<app_installations::accepted_version>,
    {
        #[inline]
        fn app_list_version_key_ref(
            &mut self,
            key: ::connetto_schema::AppListVersionKey,
        ) -> &mut Self {
            ::diesel_builders::SetColumn::<
                app_installations::app_namespace_id,
            >::set_column(self, key.app_namespace_id);
            ::diesel_builders::SetColumn::<
                app_installations::app_id,
            >::set_column(self, key.app_id);
            ::diesel_builders::SetColumn::<
                app_installations::accepted_version,
            >::set_column(self, key.version);
            self
        }
    }
    ///Checks and sets the `app_namespace_id, app_id, accepted_version` columns of a `app_installations` row from one key on its builder.
    pub trait TrySetAppInstallationAppListVersionKey: Sized {
        ///Checks and sets `app_namespace_id`, `app_id`, `accepted_version` from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_app_list_version_key_ref(
            &mut self,
            key: ::connetto_schema::AppListVersionKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets `app_namespace_id`, `app_id`, `accepted_version` from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_app_list_version_key(
            mut self,
            key: ::connetto_schema::AppListVersionKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_app_list_version_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetAppInstallationAppListVersionKey for T
    where
        T: ::diesel_builders::TrySetColumn<app_installations::app_namespace_id>
            + ::diesel_builders::TrySetColumn<app_installations::app_id>
            + ::diesel_builders::TrySetColumn<app_installations::accepted_version>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                app_installations::app_namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<app_installations::app_id>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                app_installations::accepted_version,
            >>::Error,
        >,
    {
        #[inline]
        fn try_app_list_version_key_ref(
            &mut self,
            key: ::connetto_schema::AppListVersionKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                app_installations::app_namespace_id,
            >::try_set_column(self, key.app_namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                app_installations::app_id,
            >::try_set_column(self, key.app_id)?;
            ::diesel_builders::TrySetColumn::<
                app_installations::accepted_version,
            >::try_set_column(self, key.version)?;
            Ok(self)
        }
    }
    ///Sets the `organization_namespace_id, organization_id` columns of a `app_installations` row from one key on its builder.
    pub trait SetAppInstallationOrganizationKey: Sized {
        ///Sets `organization_namespace_id`, `organization_id` from `key`.
        fn organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> &mut Self;
        ///Sets `organization_namespace_id`, `organization_id` from `key`.
        #[inline]
        #[must_use]
        fn organization_key(mut self, key: ::connetto_schema::OrganizationKey) -> Self {
            self.organization_key_ref(key);
            self
        }
    }
    impl<T> SetAppInstallationOrganizationKey for T
    where
        T: ::diesel_builders::SetColumn<app_installations::organization_namespace_id>
            + ::diesel_builders::SetColumn<app_installations::organization_id>,
    {
        #[inline]
        fn organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> &mut Self {
            ::diesel_builders::SetColumn::<
                app_installations::organization_namespace_id,
            >::set_column(self, key.namespace_id);
            ::diesel_builders::SetColumn::<
                app_installations::organization_id,
            >::set_column(self, key.id);
            self
        }
    }
    ///Checks and sets the `organization_namespace_id, organization_id` columns of a `app_installations` row from one key on its builder.
    pub trait TrySetAppInstallationOrganizationKey: Sized {
        ///Checks and sets `organization_namespace_id`, `organization_id` from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets `organization_namespace_id`, `organization_id` from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_organization_key(
            mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_organization_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetAppInstallationOrganizationKey for T
    where
        T: ::diesel_builders::TrySetColumn<app_installations::organization_namespace_id>
            + ::diesel_builders::TrySetColumn<app_installations::organization_id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                app_installations::organization_namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                app_installations::organization_id,
            >>::Error,
        >,
    {
        #[inline]
        fn try_organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                app_installations::organization_namespace_id,
            >::try_set_column(self, key.namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                app_installations::organization_id,
            >::try_set_column(self, key.id)?;
            Ok(self)
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        app_installations, ::connetto_schema::app_list_versions
    );
    ::diesel::allow_tables_to_appear_in_same_query!(
        app_installations, ::connetto_schema::grantees
    );
    ::diesel::allow_tables_to_appear_in_same_query!(
        app_installations, ::connetto_schema::namespaces
    );
    ::diesel::allow_tables_to_appear_in_same_query!(
        app_installations, ::connetto_schema::organizations
    );
}
#[cfg(feature = "models")]
pub use app_installations_model::*;
#[cfg(feature = "models")]
pub mod app_list_entries_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Requested table operations within a published application access list.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(app_namespace_id, app_id, version, table_name, verb))]
    #[table_model(
        foreign_key(
            (
                organization_namespace_id,
                organization_id,
                app_namespace_id,
                app_id,
                version
            ),
            (
                ::connetto_schema::app_list_versions::organization_namespace_id,
                ::connetto_schema::app_list_versions::organization_id,
                ::connetto_schema::app_list_versions::app_namespace_id,
                ::connetto_schema::app_list_versions::app_id,
                ::connetto_schema::app_list_versions::version
            )
        )
    )]
    #[diesel(table_name = app_list_entries)]
    pub struct AppListEntry {
        ///Namespace of the application requesting table access.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        app_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the application requesting table access.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        app_id: ::rosetta_uuid::Uuid,
        ///Namespace of the organization owning the requesting application.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the organization owning the requesting application.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///Published access-list version containing this entry.
        #[infallible]
        version: i64,
        ///Lowercase table identifier covered by the entry, limited to 63 characters.
        table_name: String,
        ///Requested operation, one of `read`, `insert`, `update` or `delete`.
        #[infallible]
        #[diesel(sql_type = ::connetto_schema::authz_list_verb::sql_types::ListVerb)]
        verb: ::connetto_schema::authz_list_verb::ListVerb,
        ///Whether table access requires optional acceptance by the installation.
        #[infallible]
        optional: bool,
    }
    impl ::diesel_builders::ValidateColumn<app_list_entries::table_name>
    for <app_list_entries::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(table_name: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if !({
                static PATTERN: ::std::sync::LazyLock<::regex::Regex> = ::std::sync::LazyLock::new(||
                {
                    ::regex::Regex::new("(?:\\A[_a-z][0-9_a-z]*\\z)")
                        .expect("synql compiled the pattern when generating this crate")
                });
                PATTERN.is_match(table_name.as_str())
            }) {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::app_list_entries::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::app_list_entries::table_name::NAME],
                        "table_name ~ '^[a-z_][a-z0-9_]*$'",
                    ),
                );
            }
            if table_name.chars().count() > 63usize {
                return Err(
                    ::validation_errors::ValidationError::exceeds_max_length(
                        <crate::app_list_entries::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::app_list_entries::table_name::NAME,
                        63usize,
                    ),
                );
            }
            Ok(())
        }
    }
    impl AppListEntry {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> AppListEntryKey {
            AppListEntryKey {
                app_namespace_id: self.app_namespace_id,
                app_id: self.app_id,
                version: self.version,
                table_name: self.table_name.clone(),
                verb: self.verb,
            }
        }
    }
    ///The primary key of a row of `app_list_entries`.
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct AppListEntryKey {
        ///The `app_namespace_id` column of the key.
        pub app_namespace_id: ::rosetta_uuid::Uuid,
        ///The `app_id` column of the key.
        pub app_id: ::rosetta_uuid::Uuid,
        ///The `version` column of the key.
        pub version: i64,
        ///The `table_name` column of the key.
        pub table_name: String,
        ///The `verb` column of the key.
        pub verb: ::connetto_schema::authz_list_verb::ListVerb,
    }
    ///Sets the primary key of a `app_list_entries` row from one key on its builder.
    pub trait SetAppListEntryKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: AppListEntryKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: AppListEntryKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetAppListEntryKey for T
    where
        T: ::diesel::associations::HasTable<Table = app_list_entries::table>
            + ::diesel_builders::SetColumn<app_list_entries::app_namespace_id>
            + ::diesel_builders::SetColumn<app_list_entries::app_id>
            + ::diesel_builders::SetColumn<app_list_entries::version>
            + ::diesel_builders::SetColumn<app_list_entries::table_name>
            + ::diesel_builders::SetColumn<app_list_entries::verb>,
    {
        #[inline]
        fn key_ref(&mut self, key: AppListEntryKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                app_list_entries::app_namespace_id,
            >::set_column(self, key.app_namespace_id);
            ::diesel_builders::SetColumn::<
                app_list_entries::app_id,
            >::set_column(self, key.app_id);
            ::diesel_builders::SetColumn::<
                app_list_entries::version,
            >::set_column(self, key.version);
            ::diesel_builders::SetColumn::<
                app_list_entries::table_name,
            >::set_column(self, key.table_name);
            ::diesel_builders::SetColumn::<
                app_list_entries::verb,
            >::set_column(self, key.verb);
            self
        }
    }
    ///Checks and sets the primary key of a `app_list_entries` row from one key on its builder.
    pub trait TrySetAppListEntryKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: AppListEntryKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: AppListEntryKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetAppListEntryKey for T
    where
        T: ::diesel::associations::HasTable<Table = app_list_entries::table>
            + ::diesel_builders::TrySetColumn<app_list_entries::app_namespace_id>
            + ::diesel_builders::TrySetColumn<app_list_entries::app_id>
            + ::diesel_builders::TrySetColumn<app_list_entries::version>
            + ::diesel_builders::TrySetColumn<app_list_entries::table_name>
            + ::diesel_builders::TrySetColumn<app_list_entries::verb>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                app_list_entries::app_namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<app_list_entries::app_id>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<app_list_entries::version>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<app_list_entries::table_name>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<app_list_entries::verb>>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: AppListEntryKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                app_list_entries::app_namespace_id,
            >::try_set_column(self, key.app_namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                app_list_entries::app_id,
            >::try_set_column(self, key.app_id)?;
            ::diesel_builders::TrySetColumn::<
                app_list_entries::version,
            >::try_set_column(self, key.version)?;
            ::diesel_builders::TrySetColumn::<
                app_list_entries::table_name,
            >::try_set_column(self, key.table_name)?;
            ::diesel_builders::TrySetColumn::<
                app_list_entries::verb,
            >::try_set_column(self, key.verb)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<AppListEntryKey>
    for (
        app_list_entries::app_namespace_id,
        app_list_entries::app_id,
        app_list_entries::version,
        app_list_entries::table_name,
        app_list_entries::verb,
    ) {
        type Output = <(
            app_list_entries::app_namespace_id,
            app_list_entries::app_id,
            app_list_entries::version,
            app_list_entries::table_name,
            app_list_entries::verb,
        ) as ::diesel::expression_methods::EqAll<
            (
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
                i64,
                String,
                ::connetto_schema::authz_list_verb::ListVerb,
            ),
        >>::Output;
        #[inline]
        fn eq_all(self, key: AppListEntryKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(
                self,
                (key.app_namespace_id, key.app_id, key.version, key.table_name, key.verb),
            )
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        app_list_entries, ::connetto_schema::app_list_versions
    );
}
#[cfg(feature = "models")]
pub use app_list_entries_model::*;
#[cfg(feature = "models")]
pub mod app_list_versions_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Published versions of an application's table access list.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(app_namespace_id, app_id, version))]
    #[table_model(
        foreign_key(
            (organization_namespace_id, organization_id, app_namespace_id, app_id),
            (
                ::connetto_schema::apps::organization_namespace_id,
                ::connetto_schema::apps::organization_id,
                ::connetto_schema::apps::namespace_id,
                ::connetto_schema::apps::id
            )
        )
    )]
    #[diesel(table_name = app_list_versions)]
    pub struct AppListVersion {
        ///Namespace of the application publishing the list.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        app_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the application publishing the list.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        app_id: ::rosetta_uuid::Uuid,
        ///Namespace of the organization owning the publishing application.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the organization owning the publishing application.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///Positive version number identifying this application's access list.
        version: i64,
    }
    ::diesel_builders::prelude::unique_index!(
        app_list_versions::organization_namespace_id, app_list_versions::organization_id,
        app_list_versions::app_namespace_id, app_list_versions::app_id,
        app_list_versions::version
    );
    impl ::diesel_builders::ValidateColumn<app_list_versions::version>
    for <app_list_versions::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(version: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if version <= &0i64 {
                return Err(
                    ::validation_errors::ValidationError::strictly_greater_than_value(
                        <crate::app_list_versions::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::app_list_versions::version::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
    impl AppListVersion {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> AppListVersionKey {
            AppListVersionKey {
                app_namespace_id: self.app_namespace_id,
                app_id: self.app_id,
                version: self.version,
            }
        }
    }
    ///The primary key of a row of `app_list_versions`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct AppListVersionKey {
        ///The `app_namespace_id` column of the key.
        pub app_namespace_id: ::rosetta_uuid::Uuid,
        ///The `app_id` column of the key.
        pub app_id: ::rosetta_uuid::Uuid,
        ///The `version` column of the key.
        pub version: i64,
    }
    ///Sets the primary key of a `app_list_versions` row from one key on its builder.
    pub trait SetAppListVersionKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: AppListVersionKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: AppListVersionKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetAppListVersionKey for T
    where
        T: ::diesel::associations::HasTable<Table = app_list_versions::table>
            + ::diesel_builders::SetColumn<app_list_versions::app_namespace_id>
            + ::diesel_builders::SetColumn<app_list_versions::app_id>
            + ::diesel_builders::SetColumn<app_list_versions::version>,
    {
        #[inline]
        fn key_ref(&mut self, key: AppListVersionKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                app_list_versions::app_namespace_id,
            >::set_column(self, key.app_namespace_id);
            ::diesel_builders::SetColumn::<
                app_list_versions::app_id,
            >::set_column(self, key.app_id);
            ::diesel_builders::SetColumn::<
                app_list_versions::version,
            >::set_column(self, key.version);
            self
        }
    }
    ///Checks and sets the primary key of a `app_list_versions` row from one key on its builder.
    pub trait TrySetAppListVersionKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: AppListVersionKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: AppListVersionKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetAppListVersionKey for T
    where
        T: ::diesel::associations::HasTable<Table = app_list_versions::table>
            + ::diesel_builders::TrySetColumn<app_list_versions::app_namespace_id>
            + ::diesel_builders::TrySetColumn<app_list_versions::app_id>
            + ::diesel_builders::TrySetColumn<app_list_versions::version>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                app_list_versions::app_namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<app_list_versions::app_id>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<app_list_versions::version>>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: AppListVersionKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                app_list_versions::app_namespace_id,
            >::try_set_column(self, key.app_namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                app_list_versions::app_id,
            >::try_set_column(self, key.app_id)?;
            ::diesel_builders::TrySetColumn::<
                app_list_versions::version,
            >::try_set_column(self, key.version)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<AppListVersionKey>
    for (
        app_list_versions::app_namespace_id,
        app_list_versions::app_id,
        app_list_versions::version,
    ) {
        type Output = <(
            app_list_versions::app_namespace_id,
            app_list_versions::app_id,
            app_list_versions::version,
        ) as ::diesel::expression_methods::EqAll<
            (::rosetta_uuid::Uuid, ::rosetta_uuid::Uuid, i64),
        >>::Output;
        #[inline]
        fn eq_all(self, key: AppListVersionKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(
                self,
                (key.app_namespace_id, key.app_id, key.version),
            )
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        app_list_versions, ::connetto_schema::apps
    );
}
#[cfg(feature = "models")]
pub use app_list_versions_model::*;
#[cfg(feature = "models")]
pub mod app_registration_codes_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Expiring hashed codes for application registration.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(namespace_id, id))]
    #[table_model(
        foreign_key(
            (organization_namespace_id, organization_id, app_namespace_id, app_id),
            (
                ::connetto_schema::apps::organization_namespace_id,
                ::connetto_schema::apps::organization_id,
                ::connetto_schema::apps::namespace_id,
                ::connetto_schema::apps::id
            )
        )
    )]
    #[diesel(table_name = app_registration_codes)]
    pub struct AppRegistrationCode {
        ///Namespace containing the registration code.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        namespace_id: ::rosetta_uuid::Uuid,
        ///Registration code identifier within its namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        ///Namespace of the application being registered.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        app_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the application being registered.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        app_id: ::rosetta_uuid::Uuid,
        ///Namespace of the organization owning the registering application.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the organization owning the registering application.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///32-byte hash of the registration code.
        code_hash: Vec<u8>,
        ///Identity of the user who issued the registration code.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        created_by_id: ::rosetta_uuid::Uuid,
        ///Code expiration time, required to fall within one hour of validation.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        expires_at: ::rosetta_utc::TimestampUTC,
    }
    impl ::diesel_builders::ValidateColumn<app_registration_codes::code_hash>
    for <app_registration_codes::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(code_hash: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if code_hash.len() != 32usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::app_registration_codes::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::app_registration_codes::code_hash::NAME],
                        "octet_length(code_hash) = 32",
                    ),
                );
            }
            Ok(())
        }
    }
    impl AppRegistrationCode {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> AppRegistrationCodeKey {
            AppRegistrationCodeKey {
                namespace_id: self.namespace_id,
                id: self.id,
            }
        }
    }
    ///The primary key of a row of `app_registration_codes`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct AppRegistrationCodeKey {
        ///The `namespace_id` column of the key.
        pub namespace_id: ::rosetta_uuid::Uuid,
        ///The `id` column of the key.
        pub id: ::rosetta_uuid::Uuid,
    }
    ///Sets the primary key of a `app_registration_codes` row from one key on its builder.
    pub trait SetAppRegistrationCodeKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: AppRegistrationCodeKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: AppRegistrationCodeKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetAppRegistrationCodeKey for T
    where
        T: ::diesel::associations::HasTable<Table = app_registration_codes::table>
            + ::diesel_builders::SetColumn<app_registration_codes::namespace_id>
            + ::diesel_builders::SetColumn<app_registration_codes::id>,
    {
        #[inline]
        fn key_ref(&mut self, key: AppRegistrationCodeKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                app_registration_codes::namespace_id,
            >::set_column(self, key.namespace_id);
            ::diesel_builders::SetColumn::<
                app_registration_codes::id,
            >::set_column(self, key.id);
            self
        }
    }
    ///Checks and sets the primary key of a `app_registration_codes` row from one key on its builder.
    pub trait TrySetAppRegistrationCodeKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: AppRegistrationCodeKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: AppRegistrationCodeKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetAppRegistrationCodeKey for T
    where
        T: ::diesel::associations::HasTable<Table = app_registration_codes::table>
            + ::diesel_builders::TrySetColumn<app_registration_codes::namespace_id>
            + ::diesel_builders::TrySetColumn<app_registration_codes::id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                app_registration_codes::namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<app_registration_codes::id>>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: AppRegistrationCodeKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                app_registration_codes::namespace_id,
            >::try_set_column(self, key.namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                app_registration_codes::id,
            >::try_set_column(self, key.id)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<AppRegistrationCodeKey>
    for (app_registration_codes::namespace_id, app_registration_codes::id) {
        type Output = <(
            app_registration_codes::namespace_id,
            app_registration_codes::id,
        ) as ::diesel::expression_methods::EqAll<
            (::rosetta_uuid::Uuid, ::rosetta_uuid::Uuid),
        >>::Output;
        #[inline]
        fn eq_all(self, key: AppRegistrationCodeKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(self, (key.namespace_id, key.id))
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        app_registration_codes, ::connetto_schema::apps
    );
}
#[cfg(feature = "models")]
pub use app_registration_codes_model::*;
#[cfg(feature = "models")]
pub mod app_wake_endpoints_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Application wake endpoints associated with their owning organizations.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(app_namespace_id, app_id))]
    #[table_model(
        foreign_key(
            (organization_namespace_id, organization_id, app_namespace_id, app_id),
            (
                ::connetto_schema::apps::organization_namespace_id,
                ::connetto_schema::apps::organization_id,
                ::connetto_schema::apps::namespace_id,
                ::connetto_schema::apps::id
            )
        )
    )]
    #[diesel(table_name = app_wake_endpoints)]
    pub struct AppWakeEndpoint {
        ///Namespace of the application to wake.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        app_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the application to wake.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        app_id: ::rosetta_uuid::Uuid,
        ///Namespace of the organization owning the endpoint's application.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the organization owning the endpoint's application.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///HTTPS wake endpoint address, limited to 2048 characters.
        wake_url: String,
    }
    impl ::diesel_builders::ValidateColumn<app_wake_endpoints::wake_url>
    for <app_wake_endpoints::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(wake_url: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if !({
                static PATTERN: ::std::sync::LazyLock<::regex::Regex> = ::std::sync::LazyLock::new(||
                {
                    ::regex::Regex::new(
                            "(?:\\A(?:https://)[\0-\u{8}\u{e}-\u{1f}!\"\\$-\\.0->@-\u{84}\u{86}-\u{9f}¡-ᙿᚁ-\u{1fff}\u{200b}-‧\u{202a}-\u{202e}‰-⁞\u{2060}-⿿、-\u{10ffff}]+)",
                        )
                        .expect("synql compiled the pattern when generating this crate")
                });
                PATTERN.is_match(wake_url.as_str())
            }) {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::app_wake_endpoints::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::app_wake_endpoints::wake_url::NAME],
                        "wake_url ~ '^https://[^[:space:]/?#]+'",
                    ),
                );
            }
            if wake_url.chars().count() > 2048usize {
                return Err(
                    ::validation_errors::ValidationError::exceeds_max_length(
                        <crate::app_wake_endpoints::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::app_wake_endpoints::wake_url::NAME,
                        2048usize,
                    ),
                );
            }
            Ok(())
        }
    }
    impl AppWakeEndpoint {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> AppWakeEndpointKey {
            AppWakeEndpointKey {
                app_namespace_id: self.app_namespace_id,
                app_id: self.app_id,
            }
        }
    }
    ///The primary key of a row of `app_wake_endpoints`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct AppWakeEndpointKey {
        ///The `app_namespace_id` column of the key.
        pub app_namespace_id: ::rosetta_uuid::Uuid,
        ///The `app_id` column of the key.
        pub app_id: ::rosetta_uuid::Uuid,
    }
    ///Sets the primary key of a `app_wake_endpoints` row from one key on its builder.
    pub trait SetAppWakeEndpointKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: AppWakeEndpointKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: AppWakeEndpointKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetAppWakeEndpointKey for T
    where
        T: ::diesel::associations::HasTable<Table = app_wake_endpoints::table>
            + ::diesel_builders::SetColumn<app_wake_endpoints::app_namespace_id>
            + ::diesel_builders::SetColumn<app_wake_endpoints::app_id>,
    {
        #[inline]
        fn key_ref(&mut self, key: AppWakeEndpointKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                app_wake_endpoints::app_namespace_id,
            >::set_column(self, key.app_namespace_id);
            ::diesel_builders::SetColumn::<
                app_wake_endpoints::app_id,
            >::set_column(self, key.app_id);
            self
        }
    }
    ///Checks and sets the primary key of a `app_wake_endpoints` row from one key on its builder.
    pub trait TrySetAppWakeEndpointKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: AppWakeEndpointKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: AppWakeEndpointKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetAppWakeEndpointKey for T
    where
        T: ::diesel::associations::HasTable<Table = app_wake_endpoints::table>
            + ::diesel_builders::TrySetColumn<app_wake_endpoints::app_namespace_id>
            + ::diesel_builders::TrySetColumn<app_wake_endpoints::app_id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                app_wake_endpoints::app_namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<app_wake_endpoints::app_id>>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: AppWakeEndpointKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                app_wake_endpoints::app_namespace_id,
            >::try_set_column(self, key.app_namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                app_wake_endpoints::app_id,
            >::try_set_column(self, key.app_id)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<AppWakeEndpointKey>
    for (app_wake_endpoints::app_namespace_id, app_wake_endpoints::app_id) {
        type Output = <(
            app_wake_endpoints::app_namespace_id,
            app_wake_endpoints::app_id,
        ) as ::diesel::expression_methods::EqAll<
            (::rosetta_uuid::Uuid, ::rosetta_uuid::Uuid),
        >>::Output;
        #[inline]
        fn eq_all(self, key: AppWakeEndpointKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(
                self,
                (key.app_namespace_id, key.app_id),
            )
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        app_wake_endpoints, ::connetto_schema::apps
    );
}
#[cfg(feature = "models")]
pub use app_wake_endpoints_model::*;
#[cfg(feature = "models")]
pub mod apps_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Registered applications owned by organizations.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(namespace_id, id))]
    #[table_model(
        foreign_key(
            (organization_namespace_id, organization_id),
            (
                ::connetto_schema::organizations::namespace_id,
                ::connetto_schema::organizations::id
            )
        )
    )]
    #[diesel(table_name = apps)]
    pub struct App {
        ///Namespace containing the application.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        namespace_id: ::rosetta_uuid::Uuid,
        ///Application identifier within its namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        ///Namespace of the organization owning the application.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the organization owning the application.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///Nonempty application name, limited to 200 characters.
        name: String,
        ///Optional 32-byte application public key.
        public_key: Option<Vec<u8>>,
        ///Whether the application is visible to signed-in and anonymous callers.
        #[table_model(database_default)]
        #[infallible]
        listed: bool,
    }
    ::diesel_builders::prelude::unique_index!(
        apps::organization_namespace_id, apps::organization_id, apps::namespace_id,
        apps::id
    );
    impl ::diesel_builders::ValidateColumn<apps::name>
    for <apps::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(name: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if name.is_empty() {
                return Err(
                    ::validation_errors::ValidationError::empty(
                        <crate::apps::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::apps::name::NAME,
                    ),
                );
            }
            if name.chars().count() > 200usize {
                return Err(
                    ::validation_errors::ValidationError::exceeds_max_length(
                        <crate::apps::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::apps::name::NAME,
                        200usize,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<apps::public_key>
    for <apps::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(public_key: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if public_key.len() != 32usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::apps::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::apps::public_key::NAME],
                        "octet_length(public_key) = 32",
                    ),
                );
            }
            Ok(())
        }
    }
    impl App {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> AppKey {
            AppKey {
                namespace_id: self.namespace_id,
                id: self.id,
            }
        }
        ///Returns the key of the `organizations` row that foreign key `apps (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id)` references.
        #[inline]
        #[must_use]
        pub fn organization_key(&self) -> ::connetto_schema::OrganizationKey {
            ::connetto_schema::OrganizationKey {
                namespace_id: self.organization_namespace_id,
                id: self.organization_id,
            }
        }
    }
    ///The primary key of a row of `apps`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct AppKey {
        ///The `namespace_id` column of the key.
        pub namespace_id: ::rosetta_uuid::Uuid,
        ///The `id` column of the key.
        pub id: ::rosetta_uuid::Uuid,
    }
    ///Sets the primary key of a `apps` row from one key on its builder.
    pub trait SetAppKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: AppKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: AppKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetAppKey for T
    where
        T: ::diesel::associations::HasTable<Table = apps::table>
            + ::diesel_builders::SetColumn<apps::namespace_id>
            + ::diesel_builders::SetColumn<apps::id>,
    {
        #[inline]
        fn key_ref(&mut self, key: AppKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                apps::namespace_id,
            >::set_column(self, key.namespace_id);
            ::diesel_builders::SetColumn::<apps::id>::set_column(self, key.id);
            self
        }
    }
    ///Checks and sets the primary key of a `apps` row from one key on its builder.
    pub trait TrySetAppKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: AppKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: AppKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetAppKey for T
    where
        T: ::diesel::associations::HasTable<Table = apps::table>
            + ::diesel_builders::TrySetColumn<apps::namespace_id>
            + ::diesel_builders::TrySetColumn<apps::id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<apps::namespace_id>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<apps::id>>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: AppKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                apps::namespace_id,
            >::try_set_column(self, key.namespace_id)?;
            ::diesel_builders::TrySetColumn::<apps::id>::try_set_column(self, key.id)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<AppKey> for (apps::namespace_id, apps::id) {
        type Output = <(
            apps::namespace_id,
            apps::id,
        ) as ::diesel::expression_methods::EqAll<
            (::rosetta_uuid::Uuid, ::rosetta_uuid::Uuid),
        >>::Output;
        #[inline]
        fn eq_all(self, key: AppKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(self, (key.namespace_id, key.id))
        }
    }
    ///Sets the `organization_namespace_id, organization_id` columns of a `apps` row from one key on its builder.
    pub trait SetAppOrganizationKey: Sized {
        ///Sets `organization_namespace_id`, `organization_id` from `key`.
        fn organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> &mut Self;
        ///Sets `organization_namespace_id`, `organization_id` from `key`.
        #[inline]
        #[must_use]
        fn organization_key(mut self, key: ::connetto_schema::OrganizationKey) -> Self {
            self.organization_key_ref(key);
            self
        }
    }
    impl<T> SetAppOrganizationKey for T
    where
        T: ::diesel_builders::SetColumn<apps::organization_namespace_id>
            + ::diesel_builders::SetColumn<apps::organization_id>,
    {
        #[inline]
        fn organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> &mut Self {
            ::diesel_builders::SetColumn::<
                apps::organization_namespace_id,
            >::set_column(self, key.namespace_id);
            ::diesel_builders::SetColumn::<
                apps::organization_id,
            >::set_column(self, key.id);
            self
        }
    }
    ///Checks and sets the `organization_namespace_id, organization_id` columns of a `apps` row from one key on its builder.
    pub trait TrySetAppOrganizationKey: Sized {
        ///Checks and sets `organization_namespace_id`, `organization_id` from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets `organization_namespace_id`, `organization_id` from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_organization_key(
            mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_organization_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetAppOrganizationKey for T
    where
        T: ::diesel_builders::TrySetColumn<apps::organization_namespace_id>
            + ::diesel_builders::TrySetColumn<apps::organization_id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                apps::organization_namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<apps::organization_id>>::Error,
        >,
    {
        #[inline]
        fn try_organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                apps::organization_namespace_id,
            >::try_set_column(self, key.namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                apps::organization_id,
            >::try_set_column(self, key.id)?;
            Ok(self)
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        apps, ::connetto_schema::organizations
    );
}
#[cfg(feature = "models")]
pub use apps_model::*;
#[cfg(feature = "models")]
pub mod audit_events_model {
    #[derive(Clone, Debug, Hash, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///No foreign keys, so the record outlives the rows, principals and organizations it names.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[table_model(surrogate_key)]
    #[diesel(table_name = audit_events)]
    pub struct AuditEvent {
        ///Database-generated identifier for the organization audit event.
        id: i64,
        ///Time at which the audited change occurred.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        at: ::rosetta_utc::TimestampUTC,
        ///Namespace of the organization associated with the change.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the organization associated with the change.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///User identity associated with the change, when present.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        actor_id: Option<::rosetta_uuid::Uuid>,
        ///Namespace of the acting installation, when present.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_namespace_id: Option<::rosetta_uuid::Uuid>,
        ///Identifier of the acting installation, when present.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_id: Option<::rosetta_uuid::Uuid>,
        ///Name of the changed table, limited to 63 characters.
        table_name: String,
        ///Recorded operation, one of `INSERT`, `UPDATE` or `DELETE`.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema::authz_audit_operation::sql_types::AuditOperation
        )]
        operation: ::connetto_schema::authz_audit_operation::AuditOperation,
        ///Row contents before the change, absent for an `INSERT`.
        #[infallible]
        #[diesel(sql_type = ::diesel::sql_types::Jsonb)]
        old_row: Option<::serde_json::Value>,
        ///Row contents after the change, absent for a `DELETE`.
        #[infallible]
        #[diesel(sql_type = ::diesel::sql_types::Jsonb)]
        new_row: Option<::serde_json::Value>,
    }
    impl ::diesel_builders::ValidateColumn<audit_events::table_name>
    for <audit_events::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(table_name: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if table_name.is_empty() {
                return Err(
                    ::validation_errors::ValidationError::empty(
                        <crate::audit_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::audit_events::table_name::NAME,
                    ),
                );
            }
            if table_name.chars().count() > 63usize {
                return Err(
                    ::validation_errors::ValidationError::exceeds_max_length(
                        <crate::audit_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::audit_events::table_name::NAME,
                        63usize,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateRecord<audit_events::table>
    for <audit_events::table as ::diesel_builders::TableExt>::NewValues {
        #[inline]
        fn validate_record(&self) -> Result<(), ::validation_errors::ValidationError> {
            use diesel::Column;
            if let (Some(installation_namespace_id), Some(installation_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    audit_events::installation_namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    audit_events::installation_id,
                >>::may_get_column_ref(self),
            ) && (*installation_namespace_id).is_none() != (*installation_id).is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::audit_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::audit_events::installation_namespace_id::NAME,
                            crate::audit_events::installation_id::NAME,
                        ],
                        "(installation_namespace_id IS NULL) = (installation_id IS NULL)",
                    ),
                );
            }
            if let (Some(operation), Some(old_row), Some(new_row)) = (
                <Self as diesel_builders::MayGetColumn<
                    audit_events::operation,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    audit_events::old_row,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    audit_events::new_row,
                >>::may_get_column_ref(self),
            ) {
                if (*operation
                    == ::connetto_schema::authz_audit_operation::AuditOperation::Insert)
                    != old_row.as_ref().is_none()
                {
                    return Err(
                        ::validation_errors::ValidationError::check_violated(
                            <crate::audit_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                            &[
                                crate::audit_events::operation::NAME,
                                crate::audit_events::old_row::NAME,
                            ],
                            "(operation = 'INSERT'::authz.audit_operation) = (old_row IS NULL)",
                        ),
                    );
                }
                if (*operation
                    == ::connetto_schema::authz_audit_operation::AuditOperation::Delete)
                    != new_row.as_ref().is_none()
                {
                    return Err(
                        ::validation_errors::ValidationError::check_violated(
                            <crate::audit_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                            &[
                                crate::audit_events::operation::NAME,
                                crate::audit_events::new_row::NAME,
                            ],
                            "(operation = 'DELETE'::authz.audit_operation) = (new_row IS NULL)",
                        ),
                    );
                }
            }
            Ok(())
        }
    }
}
#[cfg(feature = "models")]
pub use audit_events_model::*;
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
            sql_type = ::connetto_schema::public_connetto_settle_outcome::sql_types::ConnettoSettleOutcome
        )]
        outcome: ::connetto_schema::public_connetto_settle_outcome::ConnettoSettleOutcome,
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
                        "jsonb_typeof(detail) = 'object'",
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
                    == ::connetto_schema::public_connetto_settle_outcome::ConnettoSettleOutcome::Applied)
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
                        "system_identifier ~ '^[0-9]{1,20}$'",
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
    #[table_model(record_error = ::validation_errors::ValidationError)]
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
        ///Namespace of the share link the file was attached under.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        attached_by_share_link_namespace_id: Option<::rosetta_uuid::Uuid>,
        ///Share link the file was attached under, within its namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        attached_by_share_link_id: Option<::rosetta_uuid::Uuid>,
        ///Namespace of the installation that attached the file.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        attached_by_installation_namespace_id: Option<::rosetta_uuid::Uuid>,
        ///Installation that attached the file, within its namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        attached_by_installation_id: Option<::rosetta_uuid::Uuid>,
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
    impl ::diesel_builders::ValidateRecord<connetto_file_attachments::table>
    for <connetto_file_attachments::table as ::diesel_builders::TableExt>::NewValues {
        #[inline]
        fn validate_record(&self) -> Result<(), ::validation_errors::ValidationError> {
            use diesel::Column;
            if let (
                Some(attached_by_share_link_namespace_id),
                Some(attached_by_share_link_id),
            ) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_attachments::attached_by_share_link_namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_attachments::attached_by_share_link_id,
                >>::may_get_column_ref(self),
            )
                && (*attached_by_share_link_namespace_id).is_none()
                    != (*attached_by_share_link_id).is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_file_attachments::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_file_attachments::attached_by_share_link_namespace_id::NAME,
                            crate::connetto_file_attachments::attached_by_share_link_id::NAME,
                        ],
                        "(attached_by_share_link_namespace_id IS NULL) = (attached_by_share_link_id IS NULL)",
                    ),
                );
            }
            if let (
                Some(attached_by_installation_namespace_id),
                Some(attached_by_installation_id),
            ) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_attachments::attached_by_installation_namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_attachments::attached_by_installation_id,
                >>::may_get_column_ref(self),
            )
                && (*attached_by_installation_namespace_id).is_none()
                    != (*attached_by_installation_id).is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_file_attachments::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_file_attachments::attached_by_installation_namespace_id::NAME,
                            crate::connetto_file_attachments::attached_by_installation_id::NAME,
                        ],
                        "(attached_by_installation_namespace_id IS NULL) = (attached_by_installation_id IS NULL)",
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
            sql_type = ::connetto_schema::public_connetto_chunk_state::sql_types::ConnettoChunkState
        )]
        state: ::connetto_schema::public_connetto_chunk_state::ConnettoChunkState,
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
        belongs_to(connetto_schema::ConnettoFileManifest, foreign_key = manifest_id)
    )]
    #[diesel(primary_key(manifest_id, position))]
    #[table_model(
        foreign_key((manifest_id), (::connetto_schema::connetto_file_manifests::id))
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
        connetto_file_manifest_chunks, ::connetto_schema::connetto_file_manifests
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
                        "(uploader_user_id IS NOT NULL AND uploader_share_link_id IS NULL AND uploader_installation_id IS NULL) OR (uploader_user_id IS NULL AND uploader_share_link_id IS NOT NULL AND uploader_installation_id IS NULL) OR (uploader_user_id IS NULL AND uploader_share_link_id IS NULL AND uploader_installation_id IS NOT NULL)",
                    ),
                );
            }
            if let (Some(accepted_len), Some(total_len)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_manifests::accepted_len,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_file_manifests::total_len,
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
            sql_type = ::connetto_schema::public_connetto_change_op::sql_types::ConnettoChangeOp
        )]
        op: ::connetto_schema::public_connetto_change_op::ConnettoChangeOp,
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
    #[diesel(belongs_to(connetto_schema::ConnettoWriter, foreign_key = writer_id))]
    #[diesel(primary_key(session_id, writer_id))]
    #[table_model(foreign_key((writer_id), (::connetto_schema::connetto_writers::id)))]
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
        connetto_session_writers, ::connetto_schema::connetto_writers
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
    #[diesel(belongs_to(connetto_schema::ConnettoWriter, foreign_key = writer_id))]
    #[diesel(primary_key(writer_id, seq))]
    #[table_model(foreign_key((writer_id), (::connetto_schema::connetto_writers::id)))]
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
            sql_type = ::connetto_schema::public_connetto_settle_outcome::sql_types::ConnettoSettleOutcome
        )]
        outcome: ::connetto_schema::public_connetto_settle_outcome::ConnettoSettleOutcome,
        ///JSON object detailing a rejection or a conflict, `NULL` for an applied write.
        #[diesel(sql_type = ::diesel::sql_types::Jsonb)]
        detail: Option<::serde_json::Value>,
        ///Delivery path that settled the write.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema::public_connetto_settle_path::sql_types::ConnettoSettlePath
        )]
        path: ::connetto_schema::public_connetto_settle_path::ConnettoSettlePath,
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
                        "jsonb_typeof(detail) = 'object'",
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
                    == ::connetto_schema::public_connetto_settle_outcome::ConnettoSettleOutcome::Applied)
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
        connetto_settlements, ::connetto_schema::connetto_writers
    );
}
#[cfg(feature = "models")]
pub use connetto_settlements_model::*;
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
    ///Synchronization events recorded for auditing, kept after the accounts and writers they name are gone.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[table_model(surrogate_key)]
    #[diesel(table_name = connetto_sync_events)]
    pub struct ConnettoSyncEvent {
        ///Database-generated sync event identifier.
        id: i64,
        ///Event time, defaulting to the current transaction time.
        #[table_model(database_default)]
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        at: ::rosetta_utc::TimestampUTC,
        ///Synchronization operation the event records.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema::public_connetto_sync_operation::sql_types::ConnettoSyncOperation
        )]
        operation: ::connetto_schema::public_connetto_sync_operation::ConnettoSyncOperation,
        ///Login session that caused the event, if any.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        session_id: Option<::rosetta_uuid::Uuid>,
        ///Account the event concerns, the author of a write or the owner of data or content.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        user_id: Option<::rosetta_uuid::Uuid>,
        ///Operator who acted on a data request made without a session.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        operator_id: Option<::rosetta_uuid::Uuid>,
        ///Writer of the write the event concerns.
        #[infallible]
        writer_id: Option<i64>,
        ///Positive sequence of the write the event concerns.
        seq: Option<i64>,
        ///Delivery path of the stored settlement.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema::public_connetto_settle_path::sql_types::ConnettoSettlePath
        )]
        path: Option<::connetto_schema::public_connetto_settle_path::ConnettoSettlePath>,
        ///Delivery path of the arriving copy.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema::public_connetto_settle_path::sql_types::ConnettoSettlePath
        )]
        other_path: Option<
            ::connetto_schema::public_connetto_settle_path::ConnettoSettlePath,
        >,
        ///Account that couriered a write or carried content.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        courier_user_id: Option<::rosetta_uuid::Uuid>,
        ///32-byte identifier of carried content.
        file_id: Option<Vec<u8>>,
        ///32-byte hash of the query list a download ran.
        query_list_hash: Option<Vec<u8>>,
        ///Size in bytes of the archive a download produced.
        archive_size: Option<i64>,
    }
    impl ::diesel_builders::ValidateColumn<connetto_sync_events::seq>
    for <connetto_sync_events::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(seq: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if seq <= &0i64 {
                return Err(
                    ::validation_errors::ValidationError::strictly_greater_than_value(
                        <crate::connetto_sync_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_sync_events::seq::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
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
    impl ::diesel_builders::ValidateColumn<connetto_sync_events::query_list_hash>
    for <connetto_sync_events::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(query_list_hash: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if query_list_hash.len() != 32usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_sync_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::connetto_sync_events::query_list_hash::NAME],
                        "octet_length(query_list_hash) = 32",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<connetto_sync_events::archive_size>
    for <connetto_sync_events::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(archive_size: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if archive_size < &0i64 {
                return Err(
                    ::validation_errors::ValidationError::greater_than_value(
                        <crate::connetto_sync_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::connetto_sync_events::archive_size::NAME,
                        0f64,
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
            if let (Some(operation), Some(writer_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::operation,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::writer_id,
                >>::may_get_column_ref(self),
            )
                && (((*operation
                    == ::connetto_schema::public_connetto_sync_operation::ConnettoSyncOperation::WriteForked)
                    || (*operation
                        == ::connetto_schema::public_connetto_sync_operation::ConnettoSyncOperation::WriteRedelivered))
                    || (*operation
                        == ::connetto_schema::public_connetto_sync_operation::ConnettoSyncOperation::WriteCouriered))
                    != (*writer_id).is_some()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_sync_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_sync_events::operation::NAME,
                            crate::connetto_sync_events::writer_id::NAME,
                        ],
                        "(operation IN ('write_forked'::connetto_sync_operation, 'write_redelivered'::connetto_sync_operation, 'write_couriered'::connetto_sync_operation)) = (writer_id IS NOT NULL)",
                    ),
                );
            }
            if let (Some(writer_id), Some(seq), Some(path), Some(other_path)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::writer_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::seq,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::path,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::other_path,
                >>::may_get_column_ref(self),
            ) {
                if (*writer_id).is_none() != (*seq).is_none() {
                    return Err(
                        ::validation_errors::ValidationError::check_violated(
                            <crate::connetto_sync_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                            &[
                                crate::connetto_sync_events::writer_id::NAME,
                                crate::connetto_sync_events::seq::NAME,
                            ],
                            "(writer_id IS NULL) = (seq IS NULL)",
                        ),
                    );
                }
                if (*seq).is_none() != (*path).is_none() {
                    return Err(
                        ::validation_errors::ValidationError::check_violated(
                            <crate::connetto_sync_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                            &[
                                crate::connetto_sync_events::seq::NAME,
                                crate::connetto_sync_events::path::NAME,
                            ],
                            "(seq IS NULL) = (path IS NULL)",
                        ),
                    );
                }
                if (*path).is_none() != (*other_path).is_none() {
                    return Err(
                        ::validation_errors::ValidationError::check_violated(
                            <crate::connetto_sync_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                            &[
                                crate::connetto_sync_events::path::NAME,
                                crate::connetto_sync_events::other_path::NAME,
                            ],
                            "(path IS NULL) = (other_path IS NULL)",
                        ),
                    );
                }
            }
            if let (
                Some(operation),
                Some(session_id),
                Some(courier_user_id),
                Some(path),
                Some(other_path),
            ) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::operation,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::session_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::courier_user_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::path,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::other_path,
                >>::may_get_column_ref(self),
            )
                && (match (
                    Some(
                        *operation
                            != ::connetto_schema::public_connetto_sync_operation::ConnettoSyncOperation::WriteCouriered,
                    ),
                    match (
                        match (
                            Some(
                                (*session_id).is_some() && (*courier_user_id).is_some(),
                            ),
                            (*path)
                                .zip(
                                    Some(
                                        ::connetto_schema::public_connetto_settle_path::ConnettoSettlePath::Courier,
                                    ),
                                )
                                .map(|(left, right)| left == right),
                        ) {
                            (Some(false), _) | (_, Some(false)) => Some(false),
                            (Some(_), Some(_)) => Some(!false),
                            _ => None,
                        },
                        (*other_path)
                            .zip(
                                Some(
                                    ::connetto_schema::public_connetto_settle_path::ConnettoSettlePath::Courier,
                                ),
                            )
                            .map(|(left, right)| left == right),
                    ) {
                        (Some(false), _) | (_, Some(false)) => Some(false),
                        (Some(_), Some(_)) => Some(!false),
                        _ => None,
                    },
                ) {
                    (Some(true), _) | (_, Some(true)) => Some(true),
                    (Some(_), Some(_)) => Some(!true),
                    _ => None,
                }) == Some(false)
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_sync_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_sync_events::operation::NAME,
                            crate::connetto_sync_events::session_id::NAME,
                            crate::connetto_sync_events::courier_user_id::NAME,
                            crate::connetto_sync_events::path::NAME,
                            crate::connetto_sync_events::other_path::NAME,
                        ],
                        "operation <> 'write_couriered'::connetto_sync_operation OR (session_id IS NOT NULL AND courier_user_id IS NOT NULL AND path = 'courier'::connetto_settle_path AND other_path = 'courier'::connetto_settle_path)",
                    ),
                );
            }
            if let (Some(courier_user_id), Some(operation)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::courier_user_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::operation,
                >>::may_get_column_ref(self),
            )
                && !((*courier_user_id).is_none()
                    || ((*operation
                        == ::connetto_schema::public_connetto_sync_operation::ConnettoSyncOperation::WriteCouriered)
                        || (*operation
                            == ::connetto_schema::public_connetto_sync_operation::ConnettoSyncOperation::ContentCarried)))
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_sync_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_sync_events::courier_user_id::NAME,
                            crate::connetto_sync_events::operation::NAME,
                        ],
                        "courier_user_id IS NULL OR operation IN ('write_couriered'::connetto_sync_operation, 'content_carried'::connetto_sync_operation)",
                    ),
                );
            }
            if let (Some(operator_id), Some(operation)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::operator_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::operation,
                >>::may_get_column_ref(self),
            )
                && !((*operator_id).is_none()
                    || ((*operation
                        == ::connetto_schema::public_connetto_sync_operation::ConnettoSyncOperation::DataDownloaded)
                        || (*operation
                            == ::connetto_schema::public_connetto_sync_operation::ConnettoSyncOperation::DataErased)))
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_sync_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_sync_events::operator_id::NAME,
                            crate::connetto_sync_events::operation::NAME,
                        ],
                        "operator_id IS NULL OR operation IN ('data_downloaded'::connetto_sync_operation, 'data_erased'::connetto_sync_operation)",
                    ),
                );
            }
            if let (
                Some(operation),
                Some(user_id),
                Some(session_id),
                Some(operator_id),
            ) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::operation,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::user_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::session_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::operator_id,
                >>::may_get_column_ref(self),
            )
                && !(((*operation
                    != ::connetto_schema::public_connetto_sync_operation::ConnettoSyncOperation::DataDownloaded)
                    && (*operation
                        != ::connetto_schema::public_connetto_sync_operation::ConnettoSyncOperation::DataErased))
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
                        "operation NOT IN ('data_downloaded'::connetto_sync_operation, 'data_erased'::connetto_sync_operation) OR (user_id IS NOT NULL AND (session_id IS NULL) <> (operator_id IS NULL))",
                    ),
                );
            }
            if let (Some(operation), Some(query_list_hash)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::operation,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::query_list_hash,
                >>::may_get_column_ref(self),
            )
                && (*operation
                    == ::connetto_schema::public_connetto_sync_operation::ConnettoSyncOperation::DataDownloaded)
                    != query_list_hash.as_ref().is_some()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_sync_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_sync_events::operation::NAME,
                            crate::connetto_sync_events::query_list_hash::NAME,
                        ],
                        "(operation = 'data_downloaded'::connetto_sync_operation) = (query_list_hash IS NOT NULL)",
                    ),
                );
            }
            if let (Some(query_list_hash), Some(archive_size)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::query_list_hash,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_sync_events::archive_size,
                >>::may_get_column_ref(self),
            ) && query_list_hash.as_ref().is_none() != (*archive_size).is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_sync_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_sync_events::query_list_hash::NAME,
                            crate::connetto_sync_events::archive_size::NAME,
                        ],
                        "(query_list_hash IS NULL) = (archive_size IS NULL)",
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
                    == ::connetto_schema::public_connetto_sync_operation::ConnettoSyncOperation::ContentCarried)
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
                    != ::connetto_schema::public_connetto_sync_operation::ConnettoSyncOperation::ContentCarried)
                    || (*session_id).is_some())
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::connetto_sync_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::connetto_sync_events::operation::NAME,
                            crate::connetto_sync_events::session_id::NAME,
                        ],
                        "operation <> 'content_carried'::connetto_sync_operation OR session_id IS NOT NULL",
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
                        "device_key IS NULL OR secret_hash IS NULL",
                    ),
                );
            }
            if let (Some(session_id), Some(device_key), Some(user_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    connetto_writers::session_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_writers::device_key,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    connetto_writers::user_id,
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
                        "session_id IS NULL OR (device_key IS NULL AND user_id IS NULL)",
                    ),
                );
            }
            Ok(())
        }
    }
}
#[cfg(feature = "models")]
pub use connetto_writers_model::*;
#[cfg(feature = "models")]
pub mod device_certificate_numbers_model {
    #[derive(Clone, Default, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Per-issuer counters used to allocate device certificate numbers.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(table_name = device_certificate_numbers)]
    pub struct DeviceCertificateNumber {
        ///32-byte identifier of the issuer whose counter is stored.
        id: Vec<u8>,
        ///Most recently allocated positive certificate number for the issuer.
        last_number: i64,
    }
    impl ::diesel_builders::ValidateColumn<device_certificate_numbers::id>
    for <device_certificate_numbers::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(id: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if id.len() != 32usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::device_certificate_numbers::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::device_certificate_numbers::id::NAME],
                        "octet_length(id) = 32",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<device_certificate_numbers::last_number>
    for <device_certificate_numbers::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(last_number: &i64) -> Result<(), Self::Error> {
            use diesel::Column;
            if last_number <= &0i64 {
                return Err(
                    ::validation_errors::ValidationError::strictly_greater_than_value(
                        <crate::device_certificate_numbers::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::device_certificate_numbers::last_number::NAME,
                        0f64,
                    ),
                );
            }
            Ok(())
        }
    }
}
#[cfg(feature = "models")]
pub use device_certificate_numbers_model::*;
#[cfg(feature = "models")]
pub mod device_certificates_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel::Associations,
        ::diesel_builders::prelude::TableModel
    )]
    ///Issued device certificates linked to their enrolled public keys.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(belongs_to(connetto_schema::DeviceEnrolment, foreign_key = enrolment_id))]
    #[table_model(
        foreign_key((enrolment_id), (::connetto_schema::device_enrolments::id))
    )]
    #[diesel(table_name = device_certificates)]
    pub struct DeviceCertificate {
        ///Certificate serial encoded in 16 bytes.
        id: Vec<u8>,
        ///Device enrolment certified by this certificate.
        #[infallible]
        enrolment_id: Vec<u8>,
        ///32-byte identifier of the certificate issuer.
        issuer: Vec<u8>,
        ///Time the issued certificate expires.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        expires_at: ::rosetta_utc::TimestampUTC,
    }
    impl ::diesel_builders::ValidateColumn<device_certificates::id>
    for <device_certificates::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(id: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if id.len() != 16usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::device_certificates::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::device_certificates::id::NAME],
                        "octet_length(id) = 16",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<device_certificates::issuer>
    for <device_certificates::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(issuer: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if issuer.len() != 32usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::device_certificates::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::device_certificates::issuer::NAME],
                        "octet_length(issuer) = 32",
                    ),
                );
            }
            Ok(())
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        device_certificates, ::connetto_schema::device_enrolments
    );
}
#[cfg(feature = "models")]
pub use device_certificates_model::*;
#[cfg(feature = "models")]
pub mod device_enrolment_scopes_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Explicit table and verb permissions for restricted device enrolments.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(enrolment_id, table_name, verb))]
    #[table_model(
        foreign_key(
            (enrolment_id, enrolment_unrestricted),
            (
                ::connetto_schema::device_enrolments::id,
                ::connetto_schema::device_enrolments::unrestricted
            )
        )
    )]
    #[diesel(table_name = device_enrolment_scopes)]
    pub struct DeviceEnrolmentScope {
        ///Restricted device enrolment receiving this permission.
        #[infallible]
        enrolment_id: Vec<u8>,
        ///Table name covered by the device permission.
        table_name: String,
        ///Operation permitted on the named table.
        #[infallible]
        #[diesel(sql_type = ::connetto_schema::authz_list_verb::sql_types::ListVerb)]
        verb: ::connetto_schema::authz_list_verb::ListVerb,
        ///Constant `false` linking the permission only to a restricted enrolment.
        #[table_model(generated)]
        enrolment_unrestricted: bool,
    }
    impl ::diesel_builders::ValidateColumn<device_enrolment_scopes::table_name>
    for <device_enrolment_scopes::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(table_name: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if !({
                static PATTERN: ::std::sync::LazyLock<::regex::Regex> = ::std::sync::LazyLock::new(||
                {
                    ::regex::Regex::new("(?:\\A[_a-z][0-9_a-z]*\\z)")
                        .expect("synql compiled the pattern when generating this crate")
                });
                PATTERN.is_match(table_name.as_str())
            }) {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::device_enrolment_scopes::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::device_enrolment_scopes::table_name::NAME],
                        "table_name ~ '^[a-z_][a-z0-9_]*$'",
                    ),
                );
            }
            if table_name.chars().count() > 63usize {
                return Err(
                    ::validation_errors::ValidationError::exceeds_max_length(
                        <crate::device_enrolment_scopes::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::device_enrolment_scopes::table_name::NAME,
                        63usize,
                    ),
                );
            }
            Ok(())
        }
    }
    impl DeviceEnrolmentScope {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> DeviceEnrolmentScopeKey {
            DeviceEnrolmentScopeKey {
                enrolment_id: self.enrolment_id.clone(),
                table_name: self.table_name.clone(),
                verb: self.verb,
            }
        }
    }
    ///The primary key of a row of `device_enrolment_scopes`.
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct DeviceEnrolmentScopeKey {
        ///The `enrolment_id` column of the key.
        pub enrolment_id: Vec<u8>,
        ///The `table_name` column of the key.
        pub table_name: String,
        ///The `verb` column of the key.
        pub verb: ::connetto_schema::authz_list_verb::ListVerb,
    }
    ///Sets the primary key of a `device_enrolment_scopes` row from one key on its builder.
    pub trait SetDeviceEnrolmentScopeKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: DeviceEnrolmentScopeKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: DeviceEnrolmentScopeKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetDeviceEnrolmentScopeKey for T
    where
        T: ::diesel::associations::HasTable<Table = device_enrolment_scopes::table>
            + ::diesel_builders::SetColumn<device_enrolment_scopes::enrolment_id>
            + ::diesel_builders::SetColumn<device_enrolment_scopes::table_name>
            + ::diesel_builders::SetColumn<device_enrolment_scopes::verb>,
    {
        #[inline]
        fn key_ref(&mut self, key: DeviceEnrolmentScopeKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                device_enrolment_scopes::enrolment_id,
            >::set_column(self, key.enrolment_id);
            ::diesel_builders::SetColumn::<
                device_enrolment_scopes::table_name,
            >::set_column(self, key.table_name);
            ::diesel_builders::SetColumn::<
                device_enrolment_scopes::verb,
            >::set_column(self, key.verb);
            self
        }
    }
    ///Checks and sets the primary key of a `device_enrolment_scopes` row from one key on its builder.
    pub trait TrySetDeviceEnrolmentScopeKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: DeviceEnrolmentScopeKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: DeviceEnrolmentScopeKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetDeviceEnrolmentScopeKey for T
    where
        T: ::diesel::associations::HasTable<Table = device_enrolment_scopes::table>
            + ::diesel_builders::TrySetColumn<device_enrolment_scopes::enrolment_id>
            + ::diesel_builders::TrySetColumn<device_enrolment_scopes::table_name>
            + ::diesel_builders::TrySetColumn<device_enrolment_scopes::verb>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                device_enrolment_scopes::enrolment_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                device_enrolment_scopes::table_name,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                device_enrolment_scopes::verb,
            >>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: DeviceEnrolmentScopeKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                device_enrolment_scopes::enrolment_id,
            >::try_set_column(self, key.enrolment_id)?;
            ::diesel_builders::TrySetColumn::<
                device_enrolment_scopes::table_name,
            >::try_set_column(self, key.table_name)?;
            ::diesel_builders::TrySetColumn::<
                device_enrolment_scopes::verb,
            >::try_set_column(self, key.verb)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<DeviceEnrolmentScopeKey>
    for (
        device_enrolment_scopes::enrolment_id,
        device_enrolment_scopes::table_name,
        device_enrolment_scopes::verb,
    ) {
        type Output = <(
            device_enrolment_scopes::enrolment_id,
            device_enrolment_scopes::table_name,
            device_enrolment_scopes::verb,
        ) as ::diesel::expression_methods::EqAll<
            (Vec<u8>, String, ::connetto_schema::authz_list_verb::ListVerb),
        >>::Output;
        #[inline]
        fn eq_all(self, key: DeviceEnrolmentScopeKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(
                self,
                (key.enrolment_id, key.table_name, key.verb),
            )
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        device_enrolment_scopes, ::connetto_schema::device_enrolments
    );
}
#[cfg(feature = "models")]
pub use device_enrolment_scopes_model::*;
#[cfg(feature = "models")]
pub mod device_enrolments_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel::Associations,
        ::diesel_builders::prelude::TableModel
    )]
    ///Device public keys enrolled by users through active login sessions.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[diesel(belongs_to(connetto_schema::User, foreign_key = user_id))]
    #[table_model(foreign_key((user_id), (::connetto_schema::users::id)))]
    #[diesel(table_name = device_enrolments)]
    pub struct DeviceEnrolment {
        ///SHA-256 digest of the enrolled public key.
        id: Vec<u8>,
        ///User who owns the enrolled device.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        user_id: ::rosetta_uuid::Uuid,
        ///Login session used for enrolment or the latest renewal.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        session_id: ::rosetta_uuid::Uuid,
        ///Time the device was enrolled, defaulting to the current transaction time.
        #[table_model(database_default)]
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        enrolled_at: ::rosetta_utc::TimestampUTC,
        ///Time of enrolment or the most recent device renewal.
        #[table_model(database_default)]
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        last_seen: ::rosetta_utc::TimestampUTC,
        ///Time the enrolment was revoked, or `NULL` while unrevoked.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        revoked_at: Option<::rosetta_utc::TimestampUTC>,
        ///Enrolled public key bytes, between 1 and 4096 bytes long.
        public_key: Vec<u8>,
        ///Attestation level of `chip-proven`, `app-attested` or `unproven`.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema::authz_device_attestation::sql_types::DeviceAttestation
        )]
        attestation: ::connetto_schema::authz_device_attestation::DeviceAttestation,
        ///Whether the device scope permits every table and verb.
        #[table_model(database_default)]
        #[infallible]
        unrestricted: bool,
    }
    ::diesel_builders::prelude::unique_index!(
        device_enrolments::id, device_enrolments::unrestricted
    );
    impl ::diesel_builders::ValidateColumn<device_enrolments::id>
    for <device_enrolments::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(id: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if id.len() != 32usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::device_enrolments::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::device_enrolments::id::NAME],
                        "octet_length(id) = 32",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<device_enrolments::public_key>
    for <device_enrolments::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(public_key: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if public_key.is_empty() {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::device_enrolments::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::device_enrolments::public_key::NAME],
                        "octet_length(public_key) >= 1",
                    ),
                );
            }
            if public_key.len() > 4096usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::device_enrolments::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::device_enrolments::public_key::NAME],
                        "octet_length(public_key) <= 4096",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateRecord<device_enrolments::table>
    for <device_enrolments::table as ::diesel_builders::TableExt>::NewValues {
        #[inline]
        fn validate_record(&self) -> Result<(), ::validation_errors::ValidationError> {
            use diesel::Column;
            if let (Some(last_seen), Some(enrolled_at)) = (
                <Self as diesel_builders::MayGetColumn<
                    device_enrolments::last_seen,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    device_enrolments::enrolled_at,
                >>::may_get_column_ref(self),
            ) && last_seen < enrolled_at
            {
                return Err(
                    ::validation_errors::ValidationError::greater_than(
                        <crate::device_enrolments::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::device_enrolments::last_seen::NAME,
                        crate::device_enrolments::enrolled_at::NAME,
                    ),
                );
            }
            if let (Some(revoked_at), Some(enrolled_at)) = (
                <Self as diesel_builders::MayGetColumn<
                    device_enrolments::revoked_at,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    device_enrolments::enrolled_at,
                >>::may_get_column_ref(self),
            ) && revoked_at.as_ref().is_some_and(|revoked_at| revoked_at < enrolled_at)
            {
                return Err(
                    ::validation_errors::ValidationError::greater_than(
                        <crate::device_enrolments::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::device_enrolments::revoked_at::NAME,
                        crate::device_enrolments::enrolled_at::NAME,
                    ),
                );
            }
            Ok(())
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        device_enrolments, ::connetto_schema::users
    );
}
#[cfg(feature = "models")]
pub use device_enrolments_model::*;
#[cfg(feature = "models")]
pub mod grantees_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel::Associations,
        ::diesel_builders::prelude::TableModel
    )]
    ///The two audiences hold the reserved namespace, which no client creates in.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[diesel(belongs_to(connetto_schema::Namespace, foreign_key = namespace_id))]
    #[diesel(primary_key(namespace_id, id))]
    #[table_model(foreign_key((namespace_id), (::connetto_schema::namespaces::id)))]
    #[diesel(table_name = grantees)]
    pub struct Grantee {
        ///Namespace containing the grantee identity.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        namespace_id: ::rosetta_uuid::Uuid,
        ///Grantee identifier within its namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        ///Principal category excluding individual users.
        #[diesel(
            sql_type = ::connetto_schema::authz_grantee_kind::sql_types::GranteeKind
        )]
        kind: ::connetto_schema::authz_grantee_kind::GranteeKind,
    }
    ::diesel_builders::prelude::unique_index!(
        grantees::namespace_id, grantees::id, grantees::kind
    );
    impl ::diesel_builders::ValidateColumn<grantees::kind>
    for <grantees::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(
            kind: &::connetto_schema::authz_grantee_kind::GranteeKind,
        ) -> Result<(), Self::Error> {
            use diesel::Column;
            if *kind == ::connetto_schema::authz_grantee_kind::GranteeKind::User {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::grantees::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::grantees::kind::NAME],
                        "kind <> 'user'::authz.grantee_kind",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateRecord<grantees::table>
    for <grantees::table as ::diesel_builders::TableExt>::NewValues {
        #[inline]
        fn validate_record(&self) -> Result<(), ::validation_errors::ValidationError> {
            use diesel::Column;
            if let (Some(kind), Some(namespace_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    grantees::kind,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    grantees::namespace_id,
                >>::may_get_column_ref(self),
            )
                && ((*kind
                    == ::connetto_schema::authz_grantee_kind::GranteeKind::Everyone)
                    || (*kind
                        == ::connetto_schema::authz_grantee_kind::GranteeKind::SignedIn))
                    != (*namespace_id
                        == ::rosetta_uuid::Uuid::from([
                            0xbc, 0x3c, 0xf2, 0xe2, 0x76, 0x8c, 0x4a, 0xf9, 0xbf, 0x86,
                            0x65, 0xf2, 0x33, 0x78, 0xa2, 0x12,
                        ]))
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::grantees::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::grantees::kind::NAME,
                            crate::grantees::namespace_id::NAME,
                        ],
                        "(kind IN ('everyone'::authz.grantee_kind, 'signed_in'::authz.grantee_kind)) = (namespace_id = 'bc3cf2e2-768c-4af9-bf86-65f23378a212'::UUID)",
                    ),
                );
            }
            Ok(())
        }
    }
    impl Grantee {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> GranteeKey {
            GranteeKey {
                namespace_id: self.namespace_id,
                id: self.id,
            }
        }
    }
    ///The primary key of a row of `grantees`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct GranteeKey {
        ///The `namespace_id` column of the key.
        pub namespace_id: ::rosetta_uuid::Uuid,
        ///The `id` column of the key.
        pub id: ::rosetta_uuid::Uuid,
    }
    ///Sets the primary key of a `grantees` row from one key on its builder.
    pub trait SetGranteeKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: GranteeKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: GranteeKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetGranteeKey for T
    where
        T: ::diesel::associations::HasTable<Table = grantees::table>
            + ::diesel_builders::SetColumn<grantees::namespace_id>
            + ::diesel_builders::SetColumn<grantees::id>,
    {
        #[inline]
        fn key_ref(&mut self, key: GranteeKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                grantees::namespace_id,
            >::set_column(self, key.namespace_id);
            ::diesel_builders::SetColumn::<grantees::id>::set_column(self, key.id);
            self
        }
    }
    ///Checks and sets the primary key of a `grantees` row from one key on its builder.
    pub trait TrySetGranteeKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: GranteeKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: GranteeKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetGranteeKey for T
    where
        T: ::diesel::associations::HasTable<Table = grantees::table>
            + ::diesel_builders::TrySetColumn<grantees::namespace_id>
            + ::diesel_builders::TrySetColumn<grantees::id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<grantees::namespace_id>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<grantees::id>>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: GranteeKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                grantees::namespace_id,
            >::try_set_column(self, key.namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                grantees::id,
            >::try_set_column(self, key.id)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<GranteeKey>
    for (grantees::namespace_id, grantees::id) {
        type Output = <(
            grantees::namespace_id,
            grantees::id,
        ) as ::diesel::expression_methods::EqAll<
            (::rosetta_uuid::Uuid, ::rosetta_uuid::Uuid),
        >>::Output;
        #[inline]
        fn eq_all(self, key: GranteeKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(self, (key.namespace_id, key.id))
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        grantees, ::connetto_schema::namespaces
    );
}
#[cfg(feature = "models")]
pub use grantees_model::*;
#[cfg(feature = "models")]
pub mod grants_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Resource roles assigned to non-user grantees.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[diesel(
        primary_key(
            resource_namespace_id,
            resource_id,
            resource_kind,
            organization_namespace_id,
            organization_id,
            grantee_namespace_id,
            grantee_id
        )
    )]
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
    #[table_model(
        foreign_key(
            (resource_namespace_id, resource_id, resource_archived),
            (
                ::connetto_schema::resources::namespace_id,
                ::connetto_schema::resources::id,
                ::connetto_schema::resources::archived
            )
        )
    )]
    #[table_model(
        foreign_key(
            (grantee_namespace_id, grantee_id, grantee_kind),
            (
                ::connetto_schema::grantees::namespace_id,
                ::connetto_schema::grantees::id,
                ::connetto_schema::grantees::kind
            )
        )
    )]
    #[diesel(table_name = grants)]
    pub struct Grant {
        ///Namespace of the resource covered by the grant.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        resource_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the resource covered by the grant.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        resource_id: ::rosetta_uuid::Uuid,
        ///Kind of the resource covered by the grant.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema::authz_resource_kind::sql_types::ResourceKind
        )]
        resource_kind: ::connetto_schema::authz_resource_kind::ResourceKind,
        ///Namespace of the organization containing the granted resource.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the organization containing the granted resource.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///Namespace of the principal receiving the grant.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        grantee_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the principal receiving the grant.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        grantee_id: ::rosetta_uuid::Uuid,
        ///Grantee category used to restrict audience and link privileges.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema::authz_grantee_kind::sql_types::GranteeKind
        )]
        grantee_kind: ::connetto_schema::authz_grantee_kind::GranteeKind,
        ///Granted access level, one of `reader`, `writer` or `admin`.
        #[infallible]
        #[diesel(sql_type = ::connetto_schema::authz_role::sql_types::Role)]
        role: ::connetto_schema::authz_role::Role,
        ///Grant expiration time, absent for an indefinite grant.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        expires_at: Option<::rosetta_utc::TimestampUTC>,
        ///Resource archive state maintained through cascading updates.
        #[table_model(generated)]
        resource_archived: bool,
    }
    impl ::diesel_builders::ValidateRecord<grants::table>
    for <grants::table as ::diesel_builders::TableExt>::NewValues {
        #[inline]
        fn validate_record(&self) -> Result<(), ::validation_errors::ValidationError> {
            use diesel::Column;
            if let (Some(grantee_kind), Some(role)) = (
                <Self as diesel_builders::MayGetColumn<
                    grants::grantee_kind,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    grants::role,
                >>::may_get_column_ref(self),
            )
                && !((((*grantee_kind
                    != ::connetto_schema::authz_grantee_kind::GranteeKind::Everyone)
                    && (*grantee_kind
                        != ::connetto_schema::authz_grantee_kind::GranteeKind::SignedIn))
                    && (*grantee_kind
                        != ::connetto_schema::authz_grantee_kind::GranteeKind::Link))
                    || (*role < ::connetto_schema::authz_role::Role::Admin))
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::grants::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::grants::grantee_kind::NAME, crate::grants::role::NAME],
                        "grantee_kind NOT IN ('everyone'::authz.grantee_kind, 'signed_in'::authz.grantee_kind, 'link'::authz.grantee_kind) OR role < 'admin'::authz.role",
                    ),
                );
            }
            Ok(())
        }
    }
    impl Grant {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> GrantKey {
            GrantKey {
                resource_namespace_id: self.resource_namespace_id,
                resource_id: self.resource_id,
                resource_kind: self.resource_kind,
                organization_namespace_id: self.organization_namespace_id,
                organization_id: self.organization_id,
                grantee_namespace_id: self.grantee_namespace_id,
                grantee_id: self.grantee_id,
            }
        }
    }
    ///The primary key of a row of `grants`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct GrantKey {
        ///The `resource_namespace_id` column of the key.
        pub resource_namespace_id: ::rosetta_uuid::Uuid,
        ///The `resource_id` column of the key.
        pub resource_id: ::rosetta_uuid::Uuid,
        ///The `resource_kind` column of the key.
        pub resource_kind: ::connetto_schema::authz_resource_kind::ResourceKind,
        ///The `organization_namespace_id` column of the key.
        pub organization_namespace_id: ::rosetta_uuid::Uuid,
        ///The `organization_id` column of the key.
        pub organization_id: ::rosetta_uuid::Uuid,
        ///The `grantee_namespace_id` column of the key.
        pub grantee_namespace_id: ::rosetta_uuid::Uuid,
        ///The `grantee_id` column of the key.
        pub grantee_id: ::rosetta_uuid::Uuid,
    }
    ///Sets the primary key of a `grants` row from one key on its builder.
    pub trait SetGrantKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: GrantKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: GrantKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetGrantKey for T
    where
        T: ::diesel::associations::HasTable<Table = grants::table>
            + ::diesel_builders::SetColumn<grants::resource_namespace_id>
            + ::diesel_builders::SetColumn<grants::resource_id>
            + ::diesel_builders::SetColumn<grants::resource_kind>
            + ::diesel_builders::SetColumn<grants::organization_namespace_id>
            + ::diesel_builders::SetColumn<grants::organization_id>
            + ::diesel_builders::SetColumn<grants::grantee_namespace_id>
            + ::diesel_builders::SetColumn<grants::grantee_id>,
    {
        #[inline]
        fn key_ref(&mut self, key: GrantKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                grants::resource_namespace_id,
            >::set_column(self, key.resource_namespace_id);
            ::diesel_builders::SetColumn::<
                grants::resource_id,
            >::set_column(self, key.resource_id);
            ::diesel_builders::SetColumn::<
                grants::resource_kind,
            >::set_column(self, key.resource_kind);
            ::diesel_builders::SetColumn::<
                grants::organization_namespace_id,
            >::set_column(self, key.organization_namespace_id);
            ::diesel_builders::SetColumn::<
                grants::organization_id,
            >::set_column(self, key.organization_id);
            ::diesel_builders::SetColumn::<
                grants::grantee_namespace_id,
            >::set_column(self, key.grantee_namespace_id);
            ::diesel_builders::SetColumn::<
                grants::grantee_id,
            >::set_column(self, key.grantee_id);
            self
        }
    }
    ///Checks and sets the primary key of a `grants` row from one key on its builder.
    pub trait TrySetGrantKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: GrantKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: GrantKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetGrantKey for T
    where
        T: ::diesel::associations::HasTable<Table = grants::table>
            + ::diesel_builders::TrySetColumn<grants::resource_namespace_id>
            + ::diesel_builders::TrySetColumn<grants::resource_id>
            + ::diesel_builders::TrySetColumn<grants::resource_kind>
            + ::diesel_builders::TrySetColumn<grants::organization_namespace_id>
            + ::diesel_builders::TrySetColumn<grants::organization_id>
            + ::diesel_builders::TrySetColumn<grants::grantee_namespace_id>
            + ::diesel_builders::TrySetColumn<grants::grantee_id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                grants::resource_namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<grants::resource_id>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<grants::resource_kind>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                grants::organization_namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<grants::organization_id>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<grants::grantee_namespace_id>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<grants::grantee_id>>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: GrantKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                grants::resource_namespace_id,
            >::try_set_column(self, key.resource_namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                grants::resource_id,
            >::try_set_column(self, key.resource_id)?;
            ::diesel_builders::TrySetColumn::<
                grants::resource_kind,
            >::try_set_column(self, key.resource_kind)?;
            ::diesel_builders::TrySetColumn::<
                grants::organization_namespace_id,
            >::try_set_column(self, key.organization_namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                grants::organization_id,
            >::try_set_column(self, key.organization_id)?;
            ::diesel_builders::TrySetColumn::<
                grants::grantee_namespace_id,
            >::try_set_column(self, key.grantee_namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                grants::grantee_id,
            >::try_set_column(self, key.grantee_id)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<GrantKey>
    for (
        grants::resource_namespace_id,
        grants::resource_id,
        grants::resource_kind,
        grants::organization_namespace_id,
        grants::organization_id,
        grants::grantee_namespace_id,
        grants::grantee_id,
    ) {
        type Output = <(
            grants::resource_namespace_id,
            grants::resource_id,
            grants::resource_kind,
            grants::organization_namespace_id,
            grants::organization_id,
            grants::grantee_namespace_id,
            grants::grantee_id,
        ) as ::diesel::expression_methods::EqAll<
            (
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
                ::connetto_schema::authz_resource_kind::ResourceKind,
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
            ),
        >>::Output;
        #[inline]
        fn eq_all(self, key: GrantKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(
                self,
                (
                    key.resource_namespace_id,
                    key.resource_id,
                    key.resource_kind,
                    key.organization_namespace_id,
                    key.organization_id,
                    key.grantee_namespace_id,
                    key.grantee_id,
                ),
            )
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(grants, ::connetto_schema::grantees);
    ::diesel::allow_tables_to_appear_in_same_query!(
        grants, ::connetto_schema::resources
    );
}
#[cfg(feature = "models")]
pub use grants_model::*;
#[cfg(feature = "models")]
pub mod installation_blocks_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Organization access blocks for installed applications.
    #[diesel(
        primary_key(
            organization_namespace_id,
            organization_id,
            installation_namespace_id,
            installation_id
        )
    )]
    #[table_model(
        foreign_key(
            (
                organization_namespace_id,
                organization_id,
                installation_namespace_id,
                installation_id
            ),
            (
                ::connetto_schema::app_installations::organization_namespace_id,
                ::connetto_schema::app_installations::organization_id,
                ::connetto_schema::app_installations::namespace_id,
                ::connetto_schema::app_installations::id
            )
        )
    )]
    #[diesel(table_name = installation_blocks)]
    pub struct InstallationBlock {
        ///Namespace of the organization blocking the installation.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the organization blocking the installation.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///Namespace of the blocked installation.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the blocked installation.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_id: ::rosetta_uuid::Uuid,
        ///Installation block expiration time, absent for an indefinite block.
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        expires_at: Option<::rosetta_utc::TimestampUTC>,
    }
    impl InstallationBlock {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> InstallationBlockKey {
            InstallationBlockKey {
                organization_namespace_id: self.organization_namespace_id,
                organization_id: self.organization_id,
                installation_namespace_id: self.installation_namespace_id,
                installation_id: self.installation_id,
            }
        }
    }
    ///The primary key of a row of `installation_blocks`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct InstallationBlockKey {
        ///The `organization_namespace_id` column of the key.
        pub organization_namespace_id: ::rosetta_uuid::Uuid,
        ///The `organization_id` column of the key.
        pub organization_id: ::rosetta_uuid::Uuid,
        ///The `installation_namespace_id` column of the key.
        pub installation_namespace_id: ::rosetta_uuid::Uuid,
        ///The `installation_id` column of the key.
        pub installation_id: ::rosetta_uuid::Uuid,
    }
    ///Sets the primary key of a `installation_blocks` row from one key on its builder.
    pub trait SetInstallationBlockKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: InstallationBlockKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: InstallationBlockKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetInstallationBlockKey for T
    where
        T: ::diesel::associations::HasTable<Table = installation_blocks::table>
            + ::diesel_builders::SetColumn<
                installation_blocks::organization_namespace_id,
            > + ::diesel_builders::SetColumn<installation_blocks::organization_id>
            + ::diesel_builders::SetColumn<
                installation_blocks::installation_namespace_id,
            > + ::diesel_builders::SetColumn<installation_blocks::installation_id>,
    {
        #[inline]
        fn key_ref(&mut self, key: InstallationBlockKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                installation_blocks::organization_namespace_id,
            >::set_column(self, key.organization_namespace_id);
            ::diesel_builders::SetColumn::<
                installation_blocks::organization_id,
            >::set_column(self, key.organization_id);
            ::diesel_builders::SetColumn::<
                installation_blocks::installation_namespace_id,
            >::set_column(self, key.installation_namespace_id);
            ::diesel_builders::SetColumn::<
                installation_blocks::installation_id,
            >::set_column(self, key.installation_id);
            self
        }
    }
    impl ::diesel::expression_methods::EqAll<InstallationBlockKey>
    for (
        installation_blocks::organization_namespace_id,
        installation_blocks::organization_id,
        installation_blocks::installation_namespace_id,
        installation_blocks::installation_id,
    ) {
        type Output = <(
            installation_blocks::organization_namespace_id,
            installation_blocks::organization_id,
            installation_blocks::installation_namespace_id,
            installation_blocks::installation_id,
        ) as ::diesel::expression_methods::EqAll<
            (
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
            ),
        >>::Output;
        #[inline]
        fn eq_all(self, key: InstallationBlockKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(
                self,
                (
                    key.organization_namespace_id,
                    key.organization_id,
                    key.installation_namespace_id,
                    key.installation_id,
                ),
            )
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        installation_blocks, ::connetto_schema::app_installations
    );
}
#[cfg(feature = "models")]
pub use installation_blocks_model::*;
#[cfg(feature = "models")]
pub mod installation_optional_tables_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Optional application tables explicitly accepted by an installation.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(
        primary_key(
            organization_namespace_id,
            organization_id,
            installation_namespace_id,
            installation_id,
            table_name
        )
    )]
    #[table_model(
        foreign_key(
            (
                organization_namespace_id,
                organization_id,
                installation_namespace_id,
                installation_id
            ),
            (
                ::connetto_schema::app_installations::organization_namespace_id,
                ::connetto_schema::app_installations::organization_id,
                ::connetto_schema::app_installations::namespace_id,
                ::connetto_schema::app_installations::id
            )
        )
    )]
    #[diesel(table_name = installation_optional_tables)]
    pub struct InstallationOptionalTable {
        ///Namespace of the installation accepting optional access.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the installation accepting optional access.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_id: ::rosetta_uuid::Uuid,
        ///Namespace of the organization hosting the accepting installation.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the organization hosting the accepting installation.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///Accepted optional table identifier from the installation's access-list version.
        table_name: String,
    }
    impl ::diesel_builders::ValidateColumn<installation_optional_tables::table_name>
    for <installation_optional_tables::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(table_name: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if !({
                static PATTERN: ::std::sync::LazyLock<::regex::Regex> = ::std::sync::LazyLock::new(||
                {
                    ::regex::Regex::new("(?:\\A[_a-z][0-9_a-z]*\\z)")
                        .expect("synql compiled the pattern when generating this crate")
                });
                PATTERN.is_match(table_name.as_str())
            }) {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::installation_optional_tables::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::installation_optional_tables::table_name::NAME],
                        "table_name ~ '^[a-z_][a-z0-9_]*$'",
                    ),
                );
            }
            if table_name.chars().count() > 63usize {
                return Err(
                    ::validation_errors::ValidationError::exceeds_max_length(
                        <crate::installation_optional_tables::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::installation_optional_tables::table_name::NAME,
                        63usize,
                    ),
                );
            }
            Ok(())
        }
    }
    impl InstallationOptionalTable {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> InstallationOptionalTableKey {
            InstallationOptionalTableKey {
                organization_namespace_id: self.organization_namespace_id,
                organization_id: self.organization_id,
                installation_namespace_id: self.installation_namespace_id,
                installation_id: self.installation_id,
                table_name: self.table_name.clone(),
            }
        }
    }
    ///The primary key of a row of `installation_optional_tables`.
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct InstallationOptionalTableKey {
        ///The `organization_namespace_id` column of the key.
        pub organization_namespace_id: ::rosetta_uuid::Uuid,
        ///The `organization_id` column of the key.
        pub organization_id: ::rosetta_uuid::Uuid,
        ///The `installation_namespace_id` column of the key.
        pub installation_namespace_id: ::rosetta_uuid::Uuid,
        ///The `installation_id` column of the key.
        pub installation_id: ::rosetta_uuid::Uuid,
        ///The `table_name` column of the key.
        pub table_name: String,
    }
    ///Sets the primary key of a `installation_optional_tables` row from one key on its builder.
    pub trait SetInstallationOptionalTableKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: InstallationOptionalTableKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: InstallationOptionalTableKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetInstallationOptionalTableKey for T
    where
        T: ::diesel::associations::HasTable<Table = installation_optional_tables::table>
            + ::diesel_builders::SetColumn<
                installation_optional_tables::organization_namespace_id,
            >
            + ::diesel_builders::SetColumn<installation_optional_tables::organization_id>
            + ::diesel_builders::SetColumn<
                installation_optional_tables::installation_namespace_id,
            >
            + ::diesel_builders::SetColumn<installation_optional_tables::installation_id>
            + ::diesel_builders::SetColumn<installation_optional_tables::table_name>,
    {
        #[inline]
        fn key_ref(&mut self, key: InstallationOptionalTableKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                installation_optional_tables::organization_namespace_id,
            >::set_column(self, key.organization_namespace_id);
            ::diesel_builders::SetColumn::<
                installation_optional_tables::organization_id,
            >::set_column(self, key.organization_id);
            ::diesel_builders::SetColumn::<
                installation_optional_tables::installation_namespace_id,
            >::set_column(self, key.installation_namespace_id);
            ::diesel_builders::SetColumn::<
                installation_optional_tables::installation_id,
            >::set_column(self, key.installation_id);
            ::diesel_builders::SetColumn::<
                installation_optional_tables::table_name,
            >::set_column(self, key.table_name);
            self
        }
    }
    ///Checks and sets the primary key of a `installation_optional_tables` row from one key on its builder.
    pub trait TrySetInstallationOptionalTableKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: InstallationOptionalTableKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: InstallationOptionalTableKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetInstallationOptionalTableKey for T
    where
        T: ::diesel::associations::HasTable<Table = installation_optional_tables::table>
            + ::diesel_builders::TrySetColumn<
                installation_optional_tables::organization_namespace_id,
            >
            + ::diesel_builders::TrySetColumn<
                installation_optional_tables::organization_id,
            >
            + ::diesel_builders::TrySetColumn<
                installation_optional_tables::installation_namespace_id,
            >
            + ::diesel_builders::TrySetColumn<
                installation_optional_tables::installation_id,
            >
            + ::diesel_builders::TrySetColumn<installation_optional_tables::table_name>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                installation_optional_tables::organization_namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                installation_optional_tables::organization_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                installation_optional_tables::installation_namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                installation_optional_tables::installation_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                installation_optional_tables::table_name,
            >>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: InstallationOptionalTableKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                installation_optional_tables::organization_namespace_id,
            >::try_set_column(self, key.organization_namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                installation_optional_tables::organization_id,
            >::try_set_column(self, key.organization_id)?;
            ::diesel_builders::TrySetColumn::<
                installation_optional_tables::installation_namespace_id,
            >::try_set_column(self, key.installation_namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                installation_optional_tables::installation_id,
            >::try_set_column(self, key.installation_id)?;
            ::diesel_builders::TrySetColumn::<
                installation_optional_tables::table_name,
            >::try_set_column(self, key.table_name)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<InstallationOptionalTableKey>
    for (
        installation_optional_tables::organization_namespace_id,
        installation_optional_tables::organization_id,
        installation_optional_tables::installation_namespace_id,
        installation_optional_tables::installation_id,
        installation_optional_tables::table_name,
    ) {
        type Output = <(
            installation_optional_tables::organization_namespace_id,
            installation_optional_tables::organization_id,
            installation_optional_tables::installation_namespace_id,
            installation_optional_tables::installation_id,
            installation_optional_tables::table_name,
        ) as ::diesel::expression_methods::EqAll<
            (
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
                String,
            ),
        >>::Output;
        #[inline]
        fn eq_all(self, key: InstallationOptionalTableKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(
                self,
                (
                    key.organization_namespace_id,
                    key.organization_id,
                    key.installation_namespace_id,
                    key.installation_id,
                    key.table_name,
                ),
            )
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        installation_optional_tables, ::connetto_schema::app_installations
    );
}
#[cfg(feature = "models")]
pub use installation_optional_tables_model::*;
#[cfg(feature = "models")]
pub mod installation_permissions_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Per-resource-category ceilings on installation access roles.
    #[diesel(
        primary_key(
            organization_namespace_id,
            organization_id,
            installation_namespace_id,
            installation_id,
            kind
        )
    )]
    #[table_model(
        foreign_key(
            (
                organization_namespace_id,
                organization_id,
                installation_namespace_id,
                installation_id
            ),
            (
                ::connetto_schema::app_installations::organization_namespace_id,
                ::connetto_schema::app_installations::organization_id,
                ::connetto_schema::app_installations::namespace_id,
                ::connetto_schema::app_installations::id
            )
        )
    )]
    #[diesel(table_name = installation_permissions)]
    pub struct InstallationPermission {
        ///Namespace of the installation whose access is capped.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the installation whose access is capped.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_id: ::rosetta_uuid::Uuid,
        ///Namespace of the organization hosting the capped installation.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the organization hosting the capped installation.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///Resource category to which the role ceiling applies.
        #[diesel(
            sql_type = ::connetto_schema::authz_resource_kind::sql_types::ResourceKind
        )]
        kind: ::connetto_schema::authz_resource_kind::ResourceKind,
        ///Highest permitted access level, one of `reader`, `writer` or `admin`.
        #[diesel(sql_type = ::connetto_schema::authz_role::sql_types::Role)]
        max_role: ::connetto_schema::authz_role::Role,
    }
    impl InstallationPermission {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> InstallationPermissionKey {
            InstallationPermissionKey {
                organization_namespace_id: self.organization_namespace_id,
                organization_id: self.organization_id,
                installation_namespace_id: self.installation_namespace_id,
                installation_id: self.installation_id,
                kind: self.kind,
            }
        }
    }
    ///The primary key of a row of `installation_permissions`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct InstallationPermissionKey {
        ///The `organization_namespace_id` column of the key.
        pub organization_namespace_id: ::rosetta_uuid::Uuid,
        ///The `organization_id` column of the key.
        pub organization_id: ::rosetta_uuid::Uuid,
        ///The `installation_namespace_id` column of the key.
        pub installation_namespace_id: ::rosetta_uuid::Uuid,
        ///The `installation_id` column of the key.
        pub installation_id: ::rosetta_uuid::Uuid,
        ///The `kind` column of the key.
        pub kind: ::connetto_schema::authz_resource_kind::ResourceKind,
    }
    ///Sets the primary key of a `installation_permissions` row from one key on its builder.
    pub trait SetInstallationPermissionKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: InstallationPermissionKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: InstallationPermissionKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetInstallationPermissionKey for T
    where
        T: ::diesel::associations::HasTable<Table = installation_permissions::table>
            + ::diesel_builders::SetColumn<
                installation_permissions::organization_namespace_id,
            > + ::diesel_builders::SetColumn<installation_permissions::organization_id>
            + ::diesel_builders::SetColumn<
                installation_permissions::installation_namespace_id,
            > + ::diesel_builders::SetColumn<installation_permissions::installation_id>
            + ::diesel_builders::SetColumn<installation_permissions::kind>,
    {
        #[inline]
        fn key_ref(&mut self, key: InstallationPermissionKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                installation_permissions::organization_namespace_id,
            >::set_column(self, key.organization_namespace_id);
            ::diesel_builders::SetColumn::<
                installation_permissions::organization_id,
            >::set_column(self, key.organization_id);
            ::diesel_builders::SetColumn::<
                installation_permissions::installation_namespace_id,
            >::set_column(self, key.installation_namespace_id);
            ::diesel_builders::SetColumn::<
                installation_permissions::installation_id,
            >::set_column(self, key.installation_id);
            ::diesel_builders::SetColumn::<
                installation_permissions::kind,
            >::set_column(self, key.kind);
            self
        }
    }
    impl ::diesel::expression_methods::EqAll<InstallationPermissionKey>
    for (
        installation_permissions::organization_namespace_id,
        installation_permissions::organization_id,
        installation_permissions::installation_namespace_id,
        installation_permissions::installation_id,
        installation_permissions::kind,
    ) {
        type Output = <(
            installation_permissions::organization_namespace_id,
            installation_permissions::organization_id,
            installation_permissions::installation_namespace_id,
            installation_permissions::installation_id,
            installation_permissions::kind,
        ) as ::diesel::expression_methods::EqAll<
            (
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
                ::connetto_schema::authz_resource_kind::ResourceKind,
            ),
        >>::Output;
        #[inline]
        fn eq_all(self, key: InstallationPermissionKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(
                self,
                (
                    key.organization_namespace_id,
                    key.organization_id,
                    key.installation_namespace_id,
                    key.installation_id,
                    key.kind,
                ),
            )
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        installation_permissions, ::connetto_schema::app_installations
    );
}
#[cfg(feature = "models")]
pub use installation_permissions_model::*;
#[cfg(feature = "models")]
pub mod invitations_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Email invitations to join an organization.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(namespace_id, id))]
    #[table_model(
        foreign_key(
            (organization_namespace_id, organization_id),
            (
                ::connetto_schema::organizations::namespace_id,
                ::connetto_schema::organizations::id
            )
        )
    )]
    #[diesel(table_name = invitations)]
    pub struct Invitation {
        ///Namespace containing the invitation.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        namespace_id: ::rosetta_uuid::Uuid,
        ///Invitation identifier within its namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        ///Namespace of the organization offering membership.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the organization offering membership.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///Lowercase recipient email address, limited to 320 characters.
        email: String,
        ///Time after which the invitation cannot be accepted.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        expires_at: ::rosetta_utc::TimestampUTC,
        ///Identity of the user who issued the invitation.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        invited_by_id: ::rosetta_uuid::Uuid,
        ///Identity of the accepting user, absent until acceptance.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        accepted_by_id: Option<::rosetta_uuid::Uuid>,
    }
    ::diesel_builders::prelude::unique_index!(
        invitations::organization_namespace_id, invitations::organization_id,
        invitations::namespace_id, invitations::id
    );
    impl ::diesel_builders::ValidateColumn<invitations::email>
    for <invitations::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(email: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if email.is_empty() {
                return Err(
                    ::validation_errors::ValidationError::empty(
                        <crate::invitations::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::invitations::email::NAME,
                    ),
                );
            }
            if email.chars().count() > 320usize {
                return Err(
                    ::validation_errors::ValidationError::exceeds_max_length(
                        <crate::invitations::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::invitations::email::NAME,
                        320usize,
                    ),
                );
            }
            if !({
                let text = email.as_str();
                'like: {
                    let mut rest = text.chars();
                    loop {
                        let mut candidate = rest.clone();
                        if candidate.next().is_some() && candidate.next() == Some('@')
                            && candidate.next().is_some()
                        {
                            break 'like true;
                        }
                        if rest.next().is_none() {
                            break 'like false;
                        }
                    }
                }
            }) {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::invitations::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::invitations::email::NAME],
                        "email LIKE '%_@_%'",
                    ),
                );
            }
            if email.as_str() != email.as_str().to_lowercase().as_str() {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::invitations::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::invitations::email::NAME],
                        "email = lower(email)",
                    ),
                );
            }
            Ok(())
        }
    }
    impl Invitation {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> InvitationKey {
            InvitationKey {
                namespace_id: self.namespace_id,
                id: self.id,
            }
        }
        ///Returns the key of the `organizations` row that foreign key `invitations (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id)` references.
        #[inline]
        #[must_use]
        pub fn organization_key(&self) -> ::connetto_schema::OrganizationKey {
            ::connetto_schema::OrganizationKey {
                namespace_id: self.organization_namespace_id,
                id: self.organization_id,
            }
        }
    }
    ///The primary key of a row of `invitations`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct InvitationKey {
        ///The `namespace_id` column of the key.
        pub namespace_id: ::rosetta_uuid::Uuid,
        ///The `id` column of the key.
        pub id: ::rosetta_uuid::Uuid,
    }
    ///Sets the primary key of a `invitations` row from one key on its builder.
    pub trait SetInvitationKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: InvitationKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: InvitationKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetInvitationKey for T
    where
        T: ::diesel::associations::HasTable<Table = invitations::table>
            + ::diesel_builders::SetColumn<invitations::namespace_id>
            + ::diesel_builders::SetColumn<invitations::id>,
    {
        #[inline]
        fn key_ref(&mut self, key: InvitationKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                invitations::namespace_id,
            >::set_column(self, key.namespace_id);
            ::diesel_builders::SetColumn::<invitations::id>::set_column(self, key.id);
            self
        }
    }
    ///Checks and sets the primary key of a `invitations` row from one key on its builder.
    pub trait TrySetInvitationKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: InvitationKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: InvitationKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetInvitationKey for T
    where
        T: ::diesel::associations::HasTable<Table = invitations::table>
            + ::diesel_builders::TrySetColumn<invitations::namespace_id>
            + ::diesel_builders::TrySetColumn<invitations::id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<invitations::namespace_id>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<invitations::id>>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: InvitationKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                invitations::namespace_id,
            >::try_set_column(self, key.namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                invitations::id,
            >::try_set_column(self, key.id)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<InvitationKey>
    for (invitations::namespace_id, invitations::id) {
        type Output = <(
            invitations::namespace_id,
            invitations::id,
        ) as ::diesel::expression_methods::EqAll<
            (::rosetta_uuid::Uuid, ::rosetta_uuid::Uuid),
        >>::Output;
        #[inline]
        fn eq_all(self, key: InvitationKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(self, (key.namespace_id, key.id))
        }
    }
    ///Sets the `organization_namespace_id, organization_id` columns of a `invitations` row from one key on its builder.
    pub trait SetInvitationOrganizationKey: Sized {
        ///Sets `organization_namespace_id`, `organization_id` from `key`.
        fn organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> &mut Self;
        ///Sets `organization_namespace_id`, `organization_id` from `key`.
        #[inline]
        #[must_use]
        fn organization_key(mut self, key: ::connetto_schema::OrganizationKey) -> Self {
            self.organization_key_ref(key);
            self
        }
    }
    impl<T> SetInvitationOrganizationKey for T
    where
        T: ::diesel_builders::SetColumn<invitations::organization_namespace_id>
            + ::diesel_builders::SetColumn<invitations::organization_id>,
    {
        #[inline]
        fn organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> &mut Self {
            ::diesel_builders::SetColumn::<
                invitations::organization_namespace_id,
            >::set_column(self, key.namespace_id);
            ::diesel_builders::SetColumn::<
                invitations::organization_id,
            >::set_column(self, key.id);
            self
        }
    }
    ///Checks and sets the `organization_namespace_id, organization_id` columns of a `invitations` row from one key on its builder.
    pub trait TrySetInvitationOrganizationKey: Sized {
        ///Checks and sets `organization_namespace_id`, `organization_id` from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets `organization_namespace_id`, `organization_id` from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_organization_key(
            mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_organization_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetInvitationOrganizationKey for T
    where
        T: ::diesel_builders::TrySetColumn<invitations::organization_namespace_id>
            + ::diesel_builders::TrySetColumn<invitations::organization_id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                invitations::organization_namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<invitations::organization_id>>::Error,
        >,
    {
        #[inline]
        fn try_organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                invitations::organization_namespace_id,
            >::try_set_column(self, key.namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                invitations::organization_id,
            >::try_set_column(self, key.id)?;
            Ok(self)
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        invitations, ::connetto_schema::organizations
    );
}
#[cfg(feature = "models")]
pub use invitations_model::*;
#[cfg(feature = "models")]
pub mod login_provider_tokens_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel::Associations,
        ::diesel_builders::prelude::TableModel
    )]
    ///Provider tokens stored for individual login sessions.
    #[table_model(ancestors(connetto_schema::login_sessions))]
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(belongs_to(connetto_schema::LoginSession, foreign_key = id))]
    #[table_model(foreign_key((id), (::connetto_schema::login_sessions::id)))]
    #[diesel(table_name = login_provider_tokens)]
    pub struct LoginProviderToken {
        ///Login session whose provider tokens are stored.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        ///HTTPS address of the token issuer.
        token_issuer: String,
        ///Nonempty provider access token of at most 16384 bytes.
        access_token: String,
        ///Optional provider refresh token of at most 16384 bytes.
        refresh_token: Option<String>,
        ///Provider token expiration time supplied by the account service, if known.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        expires_at: Option<::rosetta_utc::TimestampUTC>,
    }
    impl ::diesel_builders::ValidateColumn<login_provider_tokens::token_issuer>
    for <login_provider_tokens::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(token_issuer: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if !({
                let text = token_issuer.as_str();
                'like: {
                    let mut rest = text.chars();
                    if !(rest.next() == Some('h') && rest.next() == Some('t')
                        && rest.next() == Some('t') && rest.next() == Some('p')
                        && rest.next() == Some('s') && rest.next() == Some(':')
                        && rest.next() == Some('/') && rest.next() == Some('/'))
                    {
                        break 'like false;
                    }
                    true
                }
            }) {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::login_provider_tokens::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::login_provider_tokens::token_issuer::NAME],
                        "token_issuer LIKE 'https://%'",
                    ),
                );
            }
            if token_issuer.chars().count() > 2048usize {
                return Err(
                    ::validation_errors::ValidationError::exceeds_max_length(
                        <crate::login_provider_tokens::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::login_provider_tokens::token_issuer::NAME,
                        2048usize,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<login_provider_tokens::access_token>
    for <login_provider_tokens::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(access_token: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if access_token.is_empty() {
                return Err(
                    ::validation_errors::ValidationError::empty(
                        <crate::login_provider_tokens::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::login_provider_tokens::access_token::NAME,
                    ),
                );
            }
            if access_token.as_str().len() > 16384usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::login_provider_tokens::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::login_provider_tokens::access_token::NAME],
                        "octet_length(access_token) <= 16384",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<login_provider_tokens::refresh_token>
    for <login_provider_tokens::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(refresh_token: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if refresh_token.is_empty() {
                return Err(
                    ::validation_errors::ValidationError::empty(
                        <crate::login_provider_tokens::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::login_provider_tokens::refresh_token::NAME,
                    ),
                );
            }
            if refresh_token.as_str().len() > 16384usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::login_provider_tokens::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::login_provider_tokens::refresh_token::NAME],
                        "octet_length(refresh_token) <= 16384",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::GetColumn<connetto_schema::login_sessions::id>
    for LoginProviderToken {
        fn get_column_ref(
            &self,
        ) -> &<login_provider_tokens::id as ::diesel_builders::ColumnTyped>::ColumnType {
            &self.id
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        login_provider_tokens, ::connetto_schema::login_sessions
    );
}
#[cfg(feature = "models")]
pub use login_provider_tokens_model::*;
#[cfg(feature = "models")]
pub mod login_sessions_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel::Associations,
        ::diesel_builders::prelude::TableModel
    )]
    ///User login sessions with refresh credentials and expiration deadlines.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[diesel(belongs_to(connetto_schema::User, foreign_key = user_id))]
    #[table_model(foreign_key((user_id), (::connetto_schema::users::id)))]
    #[diesel(table_name = login_sessions)]
    pub struct LoginSession {
        ///Session identifier supplied by the account service.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        ///User who owns the login session.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        user_id: ::rosetta_uuid::Uuid,
        ///Current 32-byte refresh credential hash checked during rotation.
        current_refresh_hash: Vec<u8>,
        ///Idle expiration time extended by successful refreshes within the absolute deadline.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        idle_deadline: ::rosetta_utc::TimestampUTC,
        ///Final expiration time that session refreshes cannot extend.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        absolute_deadline: ::rosetta_utc::TimestampUTC,
        ///Time the session was revoked, or `NULL` while unrevoked.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        revoked_at: Option<::rosetta_utc::TimestampUTC>,
        ///Session creation time, defaulting to the current transaction time.
        #[table_model(database_default)]
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        created_at: ::rosetta_utc::TimestampUTC,
        ///Time of the last successful refresh, or `NULL` before the first refresh.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        refreshed_at: Option<::rosetta_utc::TimestampUTC>,
        ///Login provider name using lowercase letters, digits and underscores.
        provider: String,
        ///HTTPS issuer address recorded when the session is created.
        issuer: String,
    }
    impl ::diesel_builders::ValidateColumn<login_sessions::current_refresh_hash>
    for <login_sessions::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(current_refresh_hash: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if current_refresh_hash.len() != 32usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::login_sessions::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::login_sessions::current_refresh_hash::NAME],
                        "octet_length(current_refresh_hash) = 32",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<login_sessions::provider>
    for <login_sessions::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(provider: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if !({
                static PATTERN: ::std::sync::LazyLock<::regex::Regex> = ::std::sync::LazyLock::new(||
                {
                    ::regex::Regex::new("(?:\\A[a-z][0-9_a-z]{0,62}\\z)")
                        .expect("synql compiled the pattern when generating this crate")
                });
                PATTERN.is_match(provider.as_str())
            }) {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::login_sessions::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::login_sessions::provider::NAME],
                        "provider ~ '^[a-z][a-z0-9_]{0,62}$'",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<login_sessions::issuer>
    for <login_sessions::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(issuer: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if !({
                let text = issuer.as_str();
                'like: {
                    let mut rest = text.chars();
                    if !(rest.next() == Some('h') && rest.next() == Some('t')
                        && rest.next() == Some('t') && rest.next() == Some('p')
                        && rest.next() == Some('s') && rest.next() == Some(':')
                        && rest.next() == Some('/') && rest.next() == Some('/'))
                    {
                        break 'like false;
                    }
                    true
                }
            }) {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::login_sessions::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::login_sessions::issuer::NAME],
                        "issuer LIKE 'https://%'",
                    ),
                );
            }
            if issuer.chars().count() > 2048usize {
                return Err(
                    ::validation_errors::ValidationError::exceeds_max_length(
                        <crate::login_sessions::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::login_sessions::issuer::NAME,
                        2048usize,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateRecord<login_sessions::table>
    for <login_sessions::table as ::diesel_builders::TableExt>::NewValues {
        #[inline]
        fn validate_record(&self) -> Result<(), ::validation_errors::ValidationError> {
            use diesel::Column;
            if let (Some(created_at), Some(idle_deadline), Some(absolute_deadline)) = (
                <Self as diesel_builders::MayGetColumn<
                    login_sessions::created_at,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    login_sessions::idle_deadline,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    login_sessions::absolute_deadline,
                >>::may_get_column_ref(self),
            ) {
                if created_at > idle_deadline {
                    return Err(
                        ::validation_errors::ValidationError::smaller_than(
                            <crate::login_sessions::table as ::diesel_builders::TableExt>::TABLE_NAME,
                            crate::login_sessions::created_at::NAME,
                            crate::login_sessions::idle_deadline::NAME,
                        ),
                    );
                }
                if idle_deadline > absolute_deadline {
                    return Err(
                        ::validation_errors::ValidationError::smaller_than(
                            <crate::login_sessions::table as ::diesel_builders::TableExt>::TABLE_NAME,
                            crate::login_sessions::idle_deadline::NAME,
                            crate::login_sessions::absolute_deadline::NAME,
                        ),
                    );
                }
            }
            if let (Some(refreshed_at), Some(created_at)) = (
                <Self as diesel_builders::MayGetColumn<
                    login_sessions::refreshed_at,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    login_sessions::created_at,
                >>::may_get_column_ref(self),
            )
                && refreshed_at
                    .as_ref()
                    .is_some_and(|refreshed_at| refreshed_at < created_at)
            {
                return Err(
                    ::validation_errors::ValidationError::greater_than(
                        <crate::login_sessions::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::login_sessions::refreshed_at::NAME,
                        crate::login_sessions::created_at::NAME,
                    ),
                );
            }
            if let (Some(revoked_at), Some(created_at)) = (
                <Self as diesel_builders::MayGetColumn<
                    login_sessions::revoked_at,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    login_sessions::created_at,
                >>::may_get_column_ref(self),
            ) && revoked_at.as_ref().is_some_and(|revoked_at| revoked_at < created_at)
            {
                return Err(
                    ::validation_errors::ValidationError::greater_than(
                        <crate::login_sessions::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::login_sessions::revoked_at::NAME,
                        crate::login_sessions::created_at::NAME,
                    ),
                );
            }
            Ok(())
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        login_sessions, ::connetto_schema::users
    );
}
#[cfg(feature = "models")]
pub use login_sessions_model::*;
#[cfg(feature = "models")]
pub mod memberships_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel::Associations,
        ::diesel_builders::prelude::TableModel
    )]
    ///User membership and activation state within each organization.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[diesel(belongs_to(connetto_schema::User, foreign_key = user_id))]
    #[diesel(primary_key(organization_namespace_id, organization_id, user_id))]
    #[table_model(
        foreign_key(
            (organization_namespace_id, organization_id),
            (
                ::connetto_schema::organizations::namespace_id,
                ::connetto_schema::organizations::id
            )
        )
    )]
    #[table_model(foreign_key((user_id), (::connetto_schema::users::id)))]
    #[diesel(table_name = memberships)]
    pub struct Membership {
        ///Namespace of the organization the user belongs to.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the organization the user belongs to.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///Identity of the member user.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        user_id: ::rosetta_uuid::Uuid,
        ///Membership status, either `active` or `deactivated`.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema::authz_membership_state::sql_types::MembershipState
        )]
        state: ::connetto_schema::authz_membership_state::MembershipState,
        ///Namespace of the invitation associated with this membership, when present.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        invitation_namespace_id: Option<::rosetta_uuid::Uuid>,
        ///Identifier of the invitation associated with this membership, when present.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        invitation_id: Option<::rosetta_uuid::Uuid>,
    }
    ::diesel_builders::prelude::unique_index!(
        memberships::invitation_namespace_id, memberships::invitation_id
    );
    impl ::diesel_builders::ValidateRecord<memberships::table>
    for <memberships::table as ::diesel_builders::TableExt>::NewValues {
        #[inline]
        fn validate_record(&self) -> Result<(), ::validation_errors::ValidationError> {
            use diesel::Column;
            if let (Some(invitation_namespace_id), Some(invitation_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    memberships::invitation_namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    memberships::invitation_id,
                >>::may_get_column_ref(self),
            ) && (*invitation_namespace_id).is_none() != (*invitation_id).is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::memberships::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::memberships::invitation_namespace_id::NAME,
                            crate::memberships::invitation_id::NAME,
                        ],
                        "(invitation_namespace_id IS NULL) = (invitation_id IS NULL)",
                    ),
                );
            }
            Ok(())
        }
    }
    impl Membership {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> MembershipKey {
            MembershipKey {
                organization_namespace_id: self.organization_namespace_id,
                organization_id: self.organization_id,
                user_id: self.user_id,
            }
        }
        ///Returns the key of the `organizations` row that foreign key `memberships (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id)` references.
        #[inline]
        #[must_use]
        pub fn organization_key(&self) -> ::connetto_schema::OrganizationKey {
            ::connetto_schema::OrganizationKey {
                namespace_id: self.organization_namespace_id,
                id: self.organization_id,
            }
        }
    }
    ///The primary key of a row of `memberships`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct MembershipKey {
        ///The `organization_namespace_id` column of the key.
        pub organization_namespace_id: ::rosetta_uuid::Uuid,
        ///The `organization_id` column of the key.
        pub organization_id: ::rosetta_uuid::Uuid,
        ///The `user_id` column of the key.
        pub user_id: ::rosetta_uuid::Uuid,
    }
    ///Sets the primary key of a `memberships` row from one key on its builder.
    pub trait SetMembershipKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: MembershipKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: MembershipKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetMembershipKey for T
    where
        T: ::diesel::associations::HasTable<Table = memberships::table>
            + ::diesel_builders::SetColumn<memberships::organization_namespace_id>
            + ::diesel_builders::SetColumn<memberships::organization_id>
            + ::diesel_builders::SetColumn<memberships::user_id>,
    {
        #[inline]
        fn key_ref(&mut self, key: MembershipKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                memberships::organization_namespace_id,
            >::set_column(self, key.organization_namespace_id);
            ::diesel_builders::SetColumn::<
                memberships::organization_id,
            >::set_column(self, key.organization_id);
            ::diesel_builders::SetColumn::<
                memberships::user_id,
            >::set_column(self, key.user_id);
            self
        }
    }
    ///Checks and sets the primary key of a `memberships` row from one key on its builder.
    pub trait TrySetMembershipKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: MembershipKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: MembershipKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetMembershipKey for T
    where
        T: ::diesel::associations::HasTable<Table = memberships::table>
            + ::diesel_builders::TrySetColumn<memberships::organization_namespace_id>
            + ::diesel_builders::TrySetColumn<memberships::organization_id>
            + ::diesel_builders::TrySetColumn<memberships::user_id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                memberships::organization_namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<memberships::organization_id>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<memberships::user_id>>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: MembershipKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                memberships::organization_namespace_id,
            >::try_set_column(self, key.organization_namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                memberships::organization_id,
            >::try_set_column(self, key.organization_id)?;
            ::diesel_builders::TrySetColumn::<
                memberships::user_id,
            >::try_set_column(self, key.user_id)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<MembershipKey>
    for (
        memberships::organization_namespace_id,
        memberships::organization_id,
        memberships::user_id,
    ) {
        type Output = <(
            memberships::organization_namespace_id,
            memberships::organization_id,
            memberships::user_id,
        ) as ::diesel::expression_methods::EqAll<
            (::rosetta_uuid::Uuid, ::rosetta_uuid::Uuid, ::rosetta_uuid::Uuid),
        >>::Output;
        #[inline]
        fn eq_all(self, key: MembershipKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(
                self,
                (key.organization_namespace_id, key.organization_id, key.user_id),
            )
        }
    }
    ///Sets the `organization_namespace_id, organization_id` columns of a `memberships` row from one key on its builder.
    pub trait SetMembershipOrganizationKey: Sized {
        ///Sets `organization_namespace_id`, `organization_id` from `key`.
        fn organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> &mut Self;
        ///Sets `organization_namespace_id`, `organization_id` from `key`.
        #[inline]
        #[must_use]
        fn organization_key(mut self, key: ::connetto_schema::OrganizationKey) -> Self {
            self.organization_key_ref(key);
            self
        }
    }
    impl<T> SetMembershipOrganizationKey for T
    where
        T: ::diesel_builders::SetColumn<memberships::organization_namespace_id>
            + ::diesel_builders::SetColumn<memberships::organization_id>,
    {
        #[inline]
        fn organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> &mut Self {
            ::diesel_builders::SetColumn::<
                memberships::organization_namespace_id,
            >::set_column(self, key.namespace_id);
            ::diesel_builders::SetColumn::<
                memberships::organization_id,
            >::set_column(self, key.id);
            self
        }
    }
    ///Checks and sets the `organization_namespace_id, organization_id` columns of a `memberships` row from one key on its builder.
    pub trait TrySetMembershipOrganizationKey: Sized {
        ///Checks and sets `organization_namespace_id`, `organization_id` from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets `organization_namespace_id`, `organization_id` from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_organization_key(
            mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_organization_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetMembershipOrganizationKey for T
    where
        T: ::diesel_builders::TrySetColumn<memberships::organization_namespace_id>
            + ::diesel_builders::TrySetColumn<memberships::organization_id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                memberships::organization_namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<memberships::organization_id>>::Error,
        >,
    {
        #[inline]
        fn try_organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                memberships::organization_namespace_id,
            >::try_set_column(self, key.namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                memberships::organization_id,
            >::try_set_column(self, key.id)?;
            Ok(self)
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        memberships, ::connetto_schema::organizations
    );
    ::diesel::allow_tables_to_appear_in_same_query!(
        memberships, ::connetto_schema::users
    );
}
#[cfg(feature = "models")]
pub use memberships_model::*;
#[cfg(feature = "models")]
pub mod namespaces_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Holds no reference to its owner, which names it through `owned_namespace_id`, so a namespace outlives its owner.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[diesel(table_name = namespaces)]
    pub struct Namespace {
        ///Randomly generated namespace identifier.
        #[table_model(default = ::rosetta_uuid::Uuid::new_v4())]
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        ///Whether this is the fixed namespace for public audiences.
        #[table_model(database_default)]
        #[infallible]
        reserved: bool,
    }
    impl ::diesel_builders::ValidateRecord<namespaces::table>
    for <namespaces::table as ::diesel_builders::TableExt>::NewValues {
        #[inline]
        fn validate_record(&self) -> Result<(), ::validation_errors::ValidationError> {
            use diesel::Column;
            if let (Some(reserved), Some(id)) = (
                <Self as diesel_builders::MayGetColumn<
                    namespaces::reserved,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    namespaces::id,
                >>::may_get_column_ref(self),
            )
                && *reserved
                    != (*id
                        == ::rosetta_uuid::Uuid::from([
                            0xbc, 0x3c, 0xf2, 0xe2, 0x76, 0x8c, 0x4a, 0xf9, 0xbf, 0x86,
                            0x65, 0xf2, 0x33, 0x78, 0xa2, 0x12,
                        ]))
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::namespaces::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::namespaces::reserved::NAME,
                            crate::namespaces::id::NAME,
                        ],
                        "reserved = (id = 'bc3cf2e2-768c-4af9-bf86-65f23378a212'::UUID)",
                    ),
                );
            }
            Ok(())
        }
    }
}
#[cfg(feature = "models")]
pub use namespaces_model::*;
#[cfg(feature = "models")]
pub mod organizations_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Organization identities that scope memberships, resources and applications.
    #[table_model(ancestors(connetto_schema::grantees))]
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(namespace_id, id))]
    #[table_model(
        default(
            connetto_schema::grantees::kind,
            ::connetto_schema::authz_grantee_kind::GranteeKind::Organization
        )
    )]
    #[diesel(table_name = organizations)]
    pub struct Organization {
        ///Namespace containing the organization grantee.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        namespace_id: ::rosetta_uuid::Uuid,
        ///Organization identifier within its namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        ///Constant `organization` discriminator for the grantee reference.
        #[same_as(connetto_schema::grantees::kind)]
        #[table_model(database_default)]
        #[diesel(
            sql_type = ::connetto_schema::authz_grantee_kind::sql_types::GranteeKind
        )]
        kind: ::connetto_schema::authz_grantee_kind::GranteeKind,
        ///Identity of the user who created the organization.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        created_by_id: ::rosetta_uuid::Uuid,
        ///The founder membership writes the admin grant that stamps `founded_at`.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        founded_at: Option<::rosetta_utc::TimestampUTC>,
    }
    impl ::diesel_builders::ValidateColumn<organizations::kind>
    for <organizations::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(
            kind: &::connetto_schema::authz_grantee_kind::GranteeKind,
        ) -> Result<(), Self::Error> {
            use diesel::Column;
            if *kind != ::connetto_schema::authz_grantee_kind::GranteeKind::Organization
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::organizations::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::organizations::kind::NAME],
                        "kind = 'organization'::authz.grantee_kind",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::GetColumn<connetto_schema::grantees::namespace_id>
    for Organization {
        fn get_column_ref(
            &self,
        ) -> &<organizations::namespace_id as ::diesel_builders::ColumnTyped>::ColumnType {
            &self.namespace_id
        }
    }
    impl ::diesel_builders::GetColumn<connetto_schema::grantees::id> for Organization {
        fn get_column_ref(
            &self,
        ) -> &<organizations::id as ::diesel_builders::ColumnTyped>::ColumnType {
            &self.id
        }
    }
    impl Organization {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> OrganizationKey {
            OrganizationKey {
                namespace_id: self.namespace_id,
                id: self.id,
            }
        }
    }
    ///The primary key of a row of `organizations`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct OrganizationKey {
        ///The `namespace_id` column of the key.
        pub namespace_id: ::rosetta_uuid::Uuid,
        ///The `id` column of the key.
        pub id: ::rosetta_uuid::Uuid,
    }
    ///Sets the primary key of a `organizations` row from one key on its builder.
    pub trait SetOrganizationKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: OrganizationKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: OrganizationKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetOrganizationKey for T
    where
        T: ::diesel::associations::HasTable<Table = organizations::table>
            + ::diesel_builders::SetColumn<organizations::namespace_id>
            + ::diesel_builders::SetColumn<organizations::id>
            + ::diesel_builders::SetColumn<::connetto_schema::grantees::namespace_id>
            + ::diesel_builders::SetColumn<::connetto_schema::grantees::id>,
    {
        #[inline]
        fn key_ref(&mut self, key: OrganizationKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                organizations::namespace_id,
            >::set_column(self, key.namespace_id);
            ::diesel_builders::SetColumn::<organizations::id>::set_column(self, key.id);
            ::diesel_builders::SetColumn::<
                ::connetto_schema::grantees::namespace_id,
            >::set_column(self, key.namespace_id);
            ::diesel_builders::SetColumn::<
                ::connetto_schema::grantees::id,
            >::set_column(self, key.id);
            self
        }
    }
    ///Checks and sets the primary key of a `organizations` row from one key on its builder.
    pub trait TrySetOrganizationKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: OrganizationKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: OrganizationKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetOrganizationKey for T
    where
        T: ::diesel::associations::HasTable<Table = organizations::table>
            + ::diesel_builders::TrySetColumn<organizations::namespace_id>
            + ::diesel_builders::TrySetColumn<organizations::id>
            + ::diesel_builders::TrySetColumn<::connetto_schema::grantees::namespace_id>
            + ::diesel_builders::TrySetColumn<::connetto_schema::grantees::id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<organizations::namespace_id>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<organizations::id>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                ::connetto_schema::grantees::namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                ::connetto_schema::grantees::id,
            >>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: OrganizationKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                organizations::namespace_id,
            >::try_set_column(self, key.namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                organizations::id,
            >::try_set_column(self, key.id)?;
            ::diesel_builders::TrySetColumn::<
                ::connetto_schema::grantees::namespace_id,
            >::try_set_column(self, key.namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                ::connetto_schema::grantees::id,
            >::try_set_column(self, key.id)?;
            Ok(self)
        }
    }
    impl From<OrganizationKey> for ::connetto_schema::GranteeKey {
        #[inline]
        fn from(key: OrganizationKey) -> Self {
            Self {
                namespace_id: key.namespace_id,
                id: key.id,
            }
        }
    }
    impl ::diesel::expression_methods::EqAll<OrganizationKey>
    for (organizations::namespace_id, organizations::id) {
        type Output = <(
            organizations::namespace_id,
            organizations::id,
        ) as ::diesel::expression_methods::EqAll<
            (::rosetta_uuid::Uuid, ::rosetta_uuid::Uuid),
        >>::Output;
        #[inline]
        fn eq_all(self, key: OrganizationKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(self, (key.namespace_id, key.id))
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        organizations, ::connetto_schema::grantees
    );
}
#[cfg(feature = "models")]
pub use organizations_model::*;
#[cfg(feature = "models")]
pub mod platform_audit_events_model {
    #[derive(Clone, Debug, Hash, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Changes to users, organizations and platform operators, which no organization can hold, since deleting an organization removes its admins.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[table_model(surrogate_key)]
    #[diesel(table_name = platform_audit_events)]
    pub struct PlatformAuditEvent {
        ///Database-generated identifier for the platform audit event.
        id: i64,
        ///Time at which the audited platform change occurred.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        at: ::rosetta_utc::TimestampUTC,
        ///User identity associated with the platform change, when present.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        actor_id: Option<::rosetta_uuid::Uuid>,
        ///Namespace of the installation acting on the platform, when present.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_namespace_id: Option<::rosetta_uuid::Uuid>,
        ///Identifier of the installation acting on the platform, when present.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_id: Option<::rosetta_uuid::Uuid>,
        ///Name of the changed platform table, limited to 63 characters.
        table_name: String,
        ///Recorded platform operation, one of `INSERT`, `UPDATE` or `DELETE`.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema::authz_audit_operation::sql_types::AuditOperation
        )]
        operation: ::connetto_schema::authz_audit_operation::AuditOperation,
        ///Platform row contents before the change, absent for an `INSERT`.
        #[infallible]
        #[diesel(sql_type = ::diesel::sql_types::Jsonb)]
        old_row: Option<::serde_json::Value>,
        ///Platform row contents after the change, absent for a `DELETE`.
        #[infallible]
        #[diesel(sql_type = ::diesel::sql_types::Jsonb)]
        new_row: Option<::serde_json::Value>,
    }
    impl ::diesel_builders::ValidateColumn<platform_audit_events::table_name>
    for <platform_audit_events::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(table_name: &String) -> Result<(), Self::Error> {
            use diesel::Column;
            if table_name.is_empty() {
                return Err(
                    ::validation_errors::ValidationError::empty(
                        <crate::platform_audit_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::platform_audit_events::table_name::NAME,
                    ),
                );
            }
            if table_name.chars().count() > 63usize {
                return Err(
                    ::validation_errors::ValidationError::exceeds_max_length(
                        <crate::platform_audit_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::platform_audit_events::table_name::NAME,
                        63usize,
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateRecord<platform_audit_events::table>
    for <platform_audit_events::table as ::diesel_builders::TableExt>::NewValues {
        #[inline]
        fn validate_record(&self) -> Result<(), ::validation_errors::ValidationError> {
            use diesel::Column;
            if let (Some(installation_namespace_id), Some(installation_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    platform_audit_events::installation_namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    platform_audit_events::installation_id,
                >>::may_get_column_ref(self),
            ) && (*installation_namespace_id).is_none() != (*installation_id).is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::platform_audit_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::platform_audit_events::installation_namespace_id::NAME,
                            crate::platform_audit_events::installation_id::NAME,
                        ],
                        "(installation_namespace_id IS NULL) = (installation_id IS NULL)",
                    ),
                );
            }
            if let (Some(operation), Some(old_row), Some(new_row)) = (
                <Self as diesel_builders::MayGetColumn<
                    platform_audit_events::operation,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    platform_audit_events::old_row,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    platform_audit_events::new_row,
                >>::may_get_column_ref(self),
            ) {
                if (*operation
                    == ::connetto_schema::authz_audit_operation::AuditOperation::Insert)
                    != old_row.as_ref().is_none()
                {
                    return Err(
                        ::validation_errors::ValidationError::check_violated(
                            <crate::platform_audit_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                            &[
                                crate::platform_audit_events::operation::NAME,
                                crate::platform_audit_events::old_row::NAME,
                            ],
                            "(operation = 'INSERT'::authz.audit_operation) = (old_row IS NULL)",
                        ),
                    );
                }
                if (*operation
                    == ::connetto_schema::authz_audit_operation::AuditOperation::Delete)
                    != new_row.as_ref().is_none()
                {
                    return Err(
                        ::validation_errors::ValidationError::check_violated(
                            <crate::platform_audit_events::table as ::diesel_builders::TableExt>::TABLE_NAME,
                            &[
                                crate::platform_audit_events::operation::NAME,
                                crate::platform_audit_events::new_row::NAME,
                            ],
                            "(operation = 'DELETE'::authz.audit_operation) = (new_row IS NULL)",
                        ),
                    );
                }
            }
            Ok(())
        }
    }
}
#[cfg(feature = "models")]
pub use platform_audit_events_model::*;
#[cfg(feature = "models")]
pub mod platform_operators_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel::Associations,
        ::diesel_builders::prelude::TableModel
    )]
    ///Users authorized to administer the platform.
    #[table_model(ancestors(connetto_schema::users))]
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(belongs_to(connetto_schema::User, foreign_key = id))]
    #[table_model(foreign_key((id), (::connetto_schema::users::id)))]
    #[diesel(table_name = platform_operators)]
    pub struct PlatformOperator {
        ///Identity of the user holding platform operator privileges.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
    }
    impl ::diesel_builders::GetColumn<connetto_schema::users::id> for PlatformOperator {
        fn get_column_ref(
            &self,
        ) -> &<platform_operators::id as ::diesel_builders::ColumnTyped>::ColumnType {
            &self.id
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        platform_operators, ::connetto_schema::users
    );
}
#[cfg(feature = "models")]
pub use platform_operators_model::*;
#[cfg(feature = "models")]
pub mod platform_user_blocks_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Platform-wide user blocks imposed by operators or the abuse service.
    #[diesel(table_name = platform_user_blocks)]
    pub struct PlatformUserBlock {
        ///Identifier of the blocked user.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        ///Time the block ends, or `NULL` for an indefinite block.
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        expires_at: Option<::rosetta_utc::TimestampUTC>,
    }
}
#[cfg(feature = "models")]
pub use platform_user_blocks_model::*;
#[cfg(feature = "models")]
pub mod resources_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Hierarchical authorization resources with organization scope and inherited archive state.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(namespace_id, id))]
    #[table_model(
        foreign_key(
            (organization_namespace_id, organization_id),
            (
                ::connetto_schema::organizations::namespace_id,
                ::connetto_schema::organizations::id
            )
        )
    )]
    #[table_model(
        foreign_key(
            (
                organization_namespace_id,
                organization_id,
                parent_namespace_id,
                parent_id,
                parent_kind
            ),
            (
                resources::organization_namespace_id,
                resources::organization_id,
                resources::namespace_id,
                resources::id,
                resources::kind
            )
        )
    )]
    #[table_model(
        foreign_key(
            (parent_namespace_id, parent_id, parent_archived),
            (resources::namespace_id, resources::id, resources::archived)
        )
    )]
    #[diesel(table_name = resources)]
    pub struct Resource {
        ///Namespace containing the resource.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        namespace_id: ::rosetta_uuid::Uuid,
        ///Resource identifier within its namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        ///Resource category, one of `organization`, `folder`, `project` or `ownable`.
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema::authz_resource_kind::sql_types::ResourceKind
        )]
        kind: ::connetto_schema::authz_resource_kind::ResourceKind,
        ///Namespace of the organization containing the resource.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the organization containing the resource.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///Namespace of the parent resource, absent for organizations.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        parent_namespace_id: Option<::rosetta_uuid::Uuid>,
        ///Identifier of the parent resource within the same organization.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        parent_id: Option<::rosetta_uuid::Uuid>,
        ///Parent category used to constrain the resource hierarchy.
        #[table_model(generated)]
        #[diesel(
            sql_type = ::connetto_schema::authz_resource_kind::sql_types::ResourceKind
        )]
        parent_kind: Option<::connetto_schema::authz_resource_kind::ResourceKind>,
        ///Identity of the user who created an ownable, absent for installation-created ownables.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        created_by_id: Option<::rosetta_uuid::Uuid>,
        ///Namespace of the installation that created an ownable, when present.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        created_by_installation_namespace_id: Option<::rosetta_uuid::Uuid>,
        ///Identifier of the installation that created an ownable, when present.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        created_by_installation_id: Option<::rosetta_uuid::Uuid>,
        ///Time of direct archival, absent when the resource is not directly archived.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        archived_at: Option<::rosetta_utc::TimestampUTC>,
        ///Parent archive state maintained through cascading updates.
        #[table_model(generated)]
        parent_archived: bool,
        ///Whether archival is inherited, constrained to match the parent archive state.
        #[table_model(generated)]
        inherits_archive: bool,
        ///Generated effective archive state combining direct and inherited archival.
        #[table_model(generated)]
        archived: bool,
        ///Whether writers may share this resource.
        #[table_model(database_default)]
        #[infallible]
        writers_can_share: bool,
    }
    ::diesel_builders::prelude::unique_index!(
        resources::organization_namespace_id, resources::organization_id,
        resources::namespace_id, resources::id
    );
    ::diesel_builders::prelude::unique_index!(
        resources::organization_namespace_id, resources::organization_id,
        resources::namespace_id, resources::id, resources::kind
    );
    ::diesel_builders::prelude::unique_index!(
        resources::namespace_id, resources::id, resources::archived
    );
    ::diesel_builders::prelude::unique_index!(
        resources::organization_namespace_id, resources::organization_id,
        resources::namespace_id, resources::id, resources::archived
    );
    ::diesel_builders::prelude::unique_index!(
        resources::organization_namespace_id, resources::organization_id,
        resources::namespace_id, resources::id, resources::kind, resources::archived
    );
    ::diesel_builders::prelude::unique_index!(
        resources::namespace_id, resources::id, resources::parent_namespace_id,
        resources::parent_id
    );
    impl ::diesel_builders::ValidateRecord<resources::table>
    for <resources::table as ::diesel_builders::TableExt>::NewValues {
        #[inline]
        fn validate_record(&self) -> Result<(), ::validation_errors::ValidationError> {
            use diesel::Column;
            if let (Some(parent_namespace_id), Some(parent_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    resources::parent_namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    resources::parent_id,
                >>::may_get_column_ref(self),
            ) && (*parent_namespace_id).is_none() != (*parent_id).is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::resources::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::resources::parent_namespace_id::NAME,
                            crate::resources::parent_id::NAME,
                        ],
                        "(parent_namespace_id IS NULL) = (parent_id IS NULL)",
                    ),
                );
            }
            if let (
                Some(parent_namespace_id),
                Some(parent_id),
                Some(namespace_id),
                Some(id),
            ) = (
                <Self as diesel_builders::MayGetColumn<
                    resources::parent_namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    resources::parent_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    resources::namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    resources::id,
                >>::may_get_column_ref(self),
            )
                && (match (
                    (*parent_namespace_id)
                        .zip(Some(*namespace_id))
                        .map(|(left, right)| left != right),
                    (*parent_id).zip(Some(*id)).map(|(left, right)| left != right),
                ) {
                    (Some(true), _) | (_, Some(true)) => Some(true),
                    (Some(_), Some(_)) => Some(!true),
                    _ => None,
                }) == Some(false)
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::resources::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::resources::parent_namespace_id::NAME,
                            crate::resources::namespace_id::NAME,
                            crate::resources::parent_id::NAME,
                            crate::resources::id::NAME,
                        ],
                        "(parent_namespace_id, parent_id) <> (namespace_id, id)",
                    ),
                );
            }
            if let (
                Some(kind),
                Some(namespace_id),
                Some(id),
                Some(organization_namespace_id),
                Some(organization_id),
            ) = (
                <Self as diesel_builders::MayGetColumn<
                    resources::kind,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    resources::namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    resources::id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    resources::organization_namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    resources::organization_id,
                >>::may_get_column_ref(self),
            )
                && (*kind
                    == ::connetto_schema::authz_resource_kind::ResourceKind::Organization)
                    != ((*namespace_id == *organization_namespace_id)
                        && (*id == *organization_id))
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::resources::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::resources::kind::NAME,
                            crate::resources::namespace_id::NAME,
                            crate::resources::organization_namespace_id::NAME,
                            crate::resources::id::NAME,
                            crate::resources::organization_id::NAME,
                        ],
                        "(kind = 'organization'::authz.resource_kind) = ((namespace_id, id) = (organization_namespace_id, organization_id))",
                    ),
                );
            }
            if let (Some(kind), Some(parent_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    resources::kind,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    resources::parent_id,
                >>::may_get_column_ref(self),
            )
                && (*kind
                    == ::connetto_schema::authz_resource_kind::ResourceKind::Organization)
                    != (*parent_id).is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::resources::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::resources::kind::NAME,
                            crate::resources::parent_id::NAME,
                        ],
                        "(kind = 'organization'::authz.resource_kind) = (parent_id IS NULL)",
                    ),
                );
            }
            if let (
                Some(created_by_installation_namespace_id),
                Some(created_by_installation_id),
            ) = (
                <Self as diesel_builders::MayGetColumn<
                    resources::created_by_installation_namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    resources::created_by_installation_id,
                >>::may_get_column_ref(self),
            )
                && (*created_by_installation_namespace_id).is_none()
                    != (*created_by_installation_id).is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::resources::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::resources::created_by_installation_namespace_id::NAME,
                            crate::resources::created_by_installation_id::NAME,
                        ],
                        "(created_by_installation_namespace_id IS NULL) = (created_by_installation_id IS NULL)",
                    ),
                );
            }
            if let (Some(created_by_id), Some(created_by_installation_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    resources::created_by_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    resources::created_by_installation_id,
                >>::may_get_column_ref(self),
            ) && !((*created_by_id).is_none() || (*created_by_installation_id).is_none())
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::resources::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::resources::created_by_id::NAME,
                            crate::resources::created_by_installation_id::NAME,
                        ],
                        "created_by_id IS NULL OR created_by_installation_id IS NULL",
                    ),
                );
            }
            if let (Some(kind), Some(created_by_id), Some(created_by_installation_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    resources::kind,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    resources::created_by_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    resources::created_by_installation_id,
                >>::may_get_column_ref(self),
            )
                && (*kind
                    == ::connetto_schema::authz_resource_kind::ResourceKind::Ownable)
                    != ((*created_by_id).is_some()
                        || (*created_by_installation_id).is_some())
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::resources::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::resources::kind::NAME,
                            crate::resources::created_by_id::NAME,
                            crate::resources::created_by_installation_id::NAME,
                        ],
                        "(kind = 'ownable'::authz.resource_kind) = (created_by_id IS NOT NULL OR created_by_installation_id IS NOT NULL)",
                    ),
                );
            }
            Ok(())
        }
    }
    impl Resource {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> ResourceKey {
            ResourceKey {
                namespace_id: self.namespace_id,
                id: self.id,
            }
        }
        ///Returns the key of the `organizations` row that foreign key `resources (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id)` references.
        #[inline]
        #[must_use]
        pub fn organization_key(&self) -> ::connetto_schema::OrganizationKey {
            ::connetto_schema::OrganizationKey {
                namespace_id: self.organization_namespace_id,
                id: self.organization_id,
            }
        }
    }
    ///The primary key of a row of `resources`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct ResourceKey {
        ///The `namespace_id` column of the key.
        pub namespace_id: ::rosetta_uuid::Uuid,
        ///The `id` column of the key.
        pub id: ::rosetta_uuid::Uuid,
    }
    ///Sets the primary key of a `resources` row from one key on its builder.
    pub trait SetResourceKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: ResourceKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: ResourceKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetResourceKey for T
    where
        T: ::diesel::associations::HasTable<Table = resources::table>
            + ::diesel_builders::SetColumn<resources::namespace_id>
            + ::diesel_builders::SetColumn<resources::id>,
    {
        #[inline]
        fn key_ref(&mut self, key: ResourceKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                resources::namespace_id,
            >::set_column(self, key.namespace_id);
            ::diesel_builders::SetColumn::<resources::id>::set_column(self, key.id);
            self
        }
    }
    ///Checks and sets the primary key of a `resources` row from one key on its builder.
    pub trait TrySetResourceKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: ResourceKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: ResourceKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetResourceKey for T
    where
        T: ::diesel::associations::HasTable<Table = resources::table>
            + ::diesel_builders::TrySetColumn<resources::namespace_id>
            + ::diesel_builders::TrySetColumn<resources::id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<resources::namespace_id>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<resources::id>>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: ResourceKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                resources::namespace_id,
            >::try_set_column(self, key.namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                resources::id,
            >::try_set_column(self, key.id)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<ResourceKey>
    for (resources::namespace_id, resources::id) {
        type Output = <(
            resources::namespace_id,
            resources::id,
        ) as ::diesel::expression_methods::EqAll<
            (::rosetta_uuid::Uuid, ::rosetta_uuid::Uuid),
        >>::Output;
        #[inline]
        fn eq_all(self, key: ResourceKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(self, (key.namespace_id, key.id))
        }
    }
    ///Sets the `organization_namespace_id, organization_id` columns of a `resources` row from one key on its builder.
    pub trait SetResourceOrganizationKey: Sized {
        ///Sets `organization_namespace_id`, `organization_id` from `key`.
        fn organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> &mut Self;
        ///Sets `organization_namespace_id`, `organization_id` from `key`.
        #[inline]
        #[must_use]
        fn organization_key(mut self, key: ::connetto_schema::OrganizationKey) -> Self {
            self.organization_key_ref(key);
            self
        }
    }
    impl<T> SetResourceOrganizationKey for T
    where
        T: ::diesel_builders::SetColumn<resources::organization_namespace_id>
            + ::diesel_builders::SetColumn<resources::organization_id>,
    {
        #[inline]
        fn organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> &mut Self {
            ::diesel_builders::SetColumn::<
                resources::organization_namespace_id,
            >::set_column(self, key.namespace_id);
            ::diesel_builders::SetColumn::<
                resources::organization_id,
            >::set_column(self, key.id);
            self
        }
    }
    ///Checks and sets the `organization_namespace_id, organization_id` columns of a `resources` row from one key on its builder.
    pub trait TrySetResourceOrganizationKey: Sized {
        ///Checks and sets `organization_namespace_id`, `organization_id` from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets `organization_namespace_id`, `organization_id` from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_organization_key(
            mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_organization_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetResourceOrganizationKey for T
    where
        T: ::diesel_builders::TrySetColumn<resources::organization_namespace_id>
            + ::diesel_builders::TrySetColumn<resources::organization_id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                resources::organization_namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<resources::organization_id>>::Error,
        >,
    {
        #[inline]
        fn try_organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                resources::organization_namespace_id,
            >::try_set_column(self, key.namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                resources::organization_id,
            >::try_set_column(self, key.id)?;
            Ok(self)
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        resources, ::connetto_schema::organizations
    );
}
#[cfg(feature = "models")]
pub use resources_model::*;
#[cfg(feature = "models")]
pub mod revoked_device_certificates_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Revoked device certificates retained through expiration and acceptance skew.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(issuer, serial))]
    #[diesel(table_name = revoked_device_certificates)]
    pub struct RevokedDeviceCertificate {
        ///32-byte identifier of the revoked certificate's issuer.
        issuer: Vec<u8>,
        ///Revoked certificate serial encoded in 16 bytes.
        serial: Vec<u8>,
        ///Time certificate revocation was recorded.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        revoked_at: ::rosetta_utc::TimestampUTC,
        ///Certificate expiration time used with acceptance skew to determine retention.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        expires_at: ::rosetta_utc::TimestampUTC,
    }
    impl ::diesel_builders::ValidateColumn<revoked_device_certificates::issuer>
    for <revoked_device_certificates::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(issuer: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if issuer.len() != 32usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::revoked_device_certificates::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::revoked_device_certificates::issuer::NAME],
                        "octet_length(issuer) = 32",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateColumn<revoked_device_certificates::serial>
    for <revoked_device_certificates::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(serial: &Vec<u8>) -> Result<(), Self::Error> {
            use diesel::Column;
            if serial.len() != 16usize {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::revoked_device_certificates::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::revoked_device_certificates::serial::NAME],
                        "octet_length(serial) = 16",
                    ),
                );
            }
            Ok(())
        }
    }
    impl RevokedDeviceCertificate {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> RevokedDeviceCertificateKey {
            RevokedDeviceCertificateKey {
                issuer: self.issuer.clone(),
                serial: self.serial.clone(),
            }
        }
    }
    ///The primary key of a row of `revoked_device_certificates`.
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct RevokedDeviceCertificateKey {
        ///The `issuer` column of the key.
        pub issuer: Vec<u8>,
        ///The `serial` column of the key.
        pub serial: Vec<u8>,
    }
    ///Sets the primary key of a `revoked_device_certificates` row from one key on its builder.
    pub trait SetRevokedDeviceCertificateKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: RevokedDeviceCertificateKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: RevokedDeviceCertificateKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetRevokedDeviceCertificateKey for T
    where
        T: ::diesel::associations::HasTable<Table = revoked_device_certificates::table>
            + ::diesel_builders::SetColumn<revoked_device_certificates::issuer>
            + ::diesel_builders::SetColumn<revoked_device_certificates::serial>,
    {
        #[inline]
        fn key_ref(&mut self, key: RevokedDeviceCertificateKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                revoked_device_certificates::issuer,
            >::set_column(self, key.issuer);
            ::diesel_builders::SetColumn::<
                revoked_device_certificates::serial,
            >::set_column(self, key.serial);
            self
        }
    }
    ///Checks and sets the primary key of a `revoked_device_certificates` row from one key on its builder.
    pub trait TrySetRevokedDeviceCertificateKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: RevokedDeviceCertificateKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: RevokedDeviceCertificateKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetRevokedDeviceCertificateKey for T
    where
        T: ::diesel::associations::HasTable<Table = revoked_device_certificates::table>
            + ::diesel_builders::TrySetColumn<revoked_device_certificates::issuer>
            + ::diesel_builders::TrySetColumn<revoked_device_certificates::serial>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                revoked_device_certificates::issuer,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                revoked_device_certificates::serial,
            >>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: RevokedDeviceCertificateKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                revoked_device_certificates::issuer,
            >::try_set_column(self, key.issuer)?;
            ::diesel_builders::TrySetColumn::<
                revoked_device_certificates::serial,
            >::try_set_column(self, key.serial)?;
            Ok(self)
        }
    }
    impl ::diesel::expression_methods::EqAll<RevokedDeviceCertificateKey>
    for (revoked_device_certificates::issuer, revoked_device_certificates::serial) {
        type Output = <(
            revoked_device_certificates::issuer,
            revoked_device_certificates::serial,
        ) as ::diesel::expression_methods::EqAll<(Vec<u8>, Vec<u8>)>>::Output;
        #[inline]
        fn eq_all(self, key: RevokedDeviceCertificateKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(self, (key.issuer, key.serial))
        }
    }
}
#[cfg(feature = "models")]
pub use revoked_device_certificates_model::*;
#[cfg(feature = "models")]
pub mod share_links_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Revocable share-link identities used as grant recipients.
    #[table_model(ancestors(connetto_schema::grantees))]
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(namespace_id, id))]
    #[table_model(
        foreign_key(
            (organization_namespace_id, organization_id),
            (
                ::connetto_schema::organizations::namespace_id,
                ::connetto_schema::organizations::id
            )
        )
    )]
    #[table_model(
        default(
            connetto_schema::grantees::kind,
            ::connetto_schema::authz_grantee_kind::GranteeKind::Link
        )
    )]
    #[diesel(table_name = share_links)]
    pub struct ShareLink {
        ///Namespace containing the share-link grantee.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        namespace_id: ::rosetta_uuid::Uuid,
        ///Share-link identifier within its namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        ///Generated `link` discriminator for the grantee reference.
        #[table_model(generated)]
        #[diesel(
            sql_type = ::connetto_schema::authz_grantee_kind::sql_types::GranteeKind
        )]
        kind: ::connetto_schema::authz_grantee_kind::GranteeKind,
        ///Namespace of the organization containing the share link.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the organization containing the share link.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///Link expiration time, absent for a link without an expiration.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        expires_at: Option<::rosetta_utc::TimestampUTC>,
        ///Time of link revocation, absent while unrevoked.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        revoked_at: Option<::rosetta_utc::TimestampUTC>,
        ///Identity of the user who created the share link.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        created_by_id: ::rosetta_uuid::Uuid,
    }
    impl ::diesel_builders::GetColumn<connetto_schema::grantees::namespace_id>
    for ShareLink {
        fn get_column_ref(
            &self,
        ) -> &<share_links::namespace_id as ::diesel_builders::ColumnTyped>::ColumnType {
            &self.namespace_id
        }
    }
    impl ::diesel_builders::GetColumn<connetto_schema::grantees::id> for ShareLink {
        fn get_column_ref(
            &self,
        ) -> &<share_links::id as ::diesel_builders::ColumnTyped>::ColumnType {
            &self.id
        }
    }
    impl ShareLink {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> ShareLinkKey {
            ShareLinkKey {
                namespace_id: self.namespace_id,
                id: self.id,
            }
        }
        ///Returns the key of the `organizations` row that foreign key `share_links (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id)` references.
        #[inline]
        #[must_use]
        pub fn organization_key(&self) -> ::connetto_schema::OrganizationKey {
            ::connetto_schema::OrganizationKey {
                namespace_id: self.organization_namespace_id,
                id: self.organization_id,
            }
        }
    }
    ///The primary key of a row of `share_links`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct ShareLinkKey {
        ///The `namespace_id` column of the key.
        pub namespace_id: ::rosetta_uuid::Uuid,
        ///The `id` column of the key.
        pub id: ::rosetta_uuid::Uuid,
    }
    ///Sets the primary key of a `share_links` row from one key on its builder.
    pub trait SetShareLinkKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: ShareLinkKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: ShareLinkKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetShareLinkKey for T
    where
        T: ::diesel::associations::HasTable<Table = share_links::table>
            + ::diesel_builders::SetColumn<share_links::namespace_id>
            + ::diesel_builders::SetColumn<share_links::id>
            + ::diesel_builders::SetColumn<::connetto_schema::grantees::namespace_id>
            + ::diesel_builders::SetColumn<::connetto_schema::grantees::id>,
    {
        #[inline]
        fn key_ref(&mut self, key: ShareLinkKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                share_links::namespace_id,
            >::set_column(self, key.namespace_id);
            ::diesel_builders::SetColumn::<share_links::id>::set_column(self, key.id);
            ::diesel_builders::SetColumn::<
                ::connetto_schema::grantees::namespace_id,
            >::set_column(self, key.namespace_id);
            ::diesel_builders::SetColumn::<
                ::connetto_schema::grantees::id,
            >::set_column(self, key.id);
            self
        }
    }
    ///Checks and sets the primary key of a `share_links` row from one key on its builder.
    pub trait TrySetShareLinkKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: ShareLinkKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: ShareLinkKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetShareLinkKey for T
    where
        T: ::diesel::associations::HasTable<Table = share_links::table>
            + ::diesel_builders::TrySetColumn<share_links::namespace_id>
            + ::diesel_builders::TrySetColumn<share_links::id>
            + ::diesel_builders::TrySetColumn<::connetto_schema::grantees::namespace_id>
            + ::diesel_builders::TrySetColumn<::connetto_schema::grantees::id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<share_links::namespace_id>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<share_links::id>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                ::connetto_schema::grantees::namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                ::connetto_schema::grantees::id,
            >>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: ShareLinkKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                share_links::namespace_id,
            >::try_set_column(self, key.namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                share_links::id,
            >::try_set_column(self, key.id)?;
            ::diesel_builders::TrySetColumn::<
                ::connetto_schema::grantees::namespace_id,
            >::try_set_column(self, key.namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                ::connetto_schema::grantees::id,
            >::try_set_column(self, key.id)?;
            Ok(self)
        }
    }
    impl From<ShareLinkKey> for ::connetto_schema::GranteeKey {
        #[inline]
        fn from(key: ShareLinkKey) -> Self {
            Self {
                namespace_id: key.namespace_id,
                id: key.id,
            }
        }
    }
    impl ::diesel::expression_methods::EqAll<ShareLinkKey>
    for (share_links::namespace_id, share_links::id) {
        type Output = <(
            share_links::namespace_id,
            share_links::id,
        ) as ::diesel::expression_methods::EqAll<
            (::rosetta_uuid::Uuid, ::rosetta_uuid::Uuid),
        >>::Output;
        #[inline]
        fn eq_all(self, key: ShareLinkKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(self, (key.namespace_id, key.id))
        }
    }
    ///Sets the `organization_namespace_id, organization_id` columns of a `share_links` row from one key on its builder.
    pub trait SetShareLinkOrganizationKey: Sized {
        ///Sets `organization_namespace_id`, `organization_id` from `key`.
        fn organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> &mut Self;
        ///Sets `organization_namespace_id`, `organization_id` from `key`.
        #[inline]
        #[must_use]
        fn organization_key(mut self, key: ::connetto_schema::OrganizationKey) -> Self {
            self.organization_key_ref(key);
            self
        }
    }
    impl<T> SetShareLinkOrganizationKey for T
    where
        T: ::diesel_builders::SetColumn<share_links::organization_namespace_id>
            + ::diesel_builders::SetColumn<share_links::organization_id>,
    {
        #[inline]
        fn organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> &mut Self {
            ::diesel_builders::SetColumn::<
                share_links::organization_namespace_id,
            >::set_column(self, key.namespace_id);
            ::diesel_builders::SetColumn::<
                share_links::organization_id,
            >::set_column(self, key.id);
            self
        }
    }
    ///Checks and sets the `organization_namespace_id, organization_id` columns of a `share_links` row from one key on its builder.
    pub trait TrySetShareLinkOrganizationKey: Sized {
        ///Checks and sets `organization_namespace_id`, `organization_id` from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets `organization_namespace_id`, `organization_id` from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_organization_key(
            mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_organization_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetShareLinkOrganizationKey for T
    where
        T: ::diesel_builders::TrySetColumn<share_links::organization_namespace_id>
            + ::diesel_builders::TrySetColumn<share_links::organization_id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                share_links::organization_namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<share_links::organization_id>>::Error,
        >,
    {
        #[inline]
        fn try_organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                share_links::organization_namespace_id,
            >::try_set_column(self, key.namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                share_links::organization_id,
            >::try_set_column(self, key.id)?;
            Ok(self)
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        share_links, ::connetto_schema::grantees
    );
    ::diesel::allow_tables_to_appear_in_same_query!(
        share_links, ::connetto_schema::organizations
    );
}
#[cfg(feature = "models")]
pub use share_links_model::*;
#[cfg(feature = "models")]
pub mod team_members_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Organization members assigned a role in a team.
    #[diesel(
        primary_key(
            organization_namespace_id,
            organization_id,
            team_namespace_id,
            team_id,
            user_id
        )
    )]
    #[table_model(
        foreign_key(
            (organization_namespace_id, organization_id, team_namespace_id, team_id),
            (
                ::connetto_schema::teams::organization_namespace_id,
                ::connetto_schema::teams::organization_id,
                ::connetto_schema::teams::namespace_id,
                ::connetto_schema::teams::id
            )
        )
    )]
    #[table_model(
        foreign_key(
            (organization_namespace_id, organization_id, user_id),
            (
                ::connetto_schema::memberships::organization_namespace_id,
                ::connetto_schema::memberships::organization_id,
                ::connetto_schema::memberships::user_id
            )
        )
    )]
    #[diesel(table_name = team_members)]
    pub struct TeamMember {
        ///Namespace of the team receiving the member.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        team_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the team receiving the member.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        team_id: ::rosetta_uuid::Uuid,
        ///Namespace of the organization shared by the team and membership.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the organization shared by the team and membership.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///Identity of the organization member assigned to the team.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        user_id: ::rosetta_uuid::Uuid,
        ///Team privilege level, either `member` or `admin`.
        #[diesel(sql_type = ::connetto_schema::authz_team_role::sql_types::TeamRole)]
        team_role: ::connetto_schema::authz_team_role::TeamRole,
    }
    impl TeamMember {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> TeamMemberKey {
            TeamMemberKey {
                organization_namespace_id: self.organization_namespace_id,
                organization_id: self.organization_id,
                team_namespace_id: self.team_namespace_id,
                team_id: self.team_id,
                user_id: self.user_id,
            }
        }
        ///Returns the key of the `memberships` row that foreign key `team_members (organization_namespace_id, organization_id, user_id) REFERENCES memberships (organization_namespace_id, organization_id, user_id)` references.
        #[inline]
        #[must_use]
        pub fn membership_key(&self) -> ::connetto_schema::MembershipKey {
            ::connetto_schema::MembershipKey {
                organization_namespace_id: self.organization_namespace_id,
                organization_id: self.organization_id,
                user_id: self.user_id,
            }
        }
    }
    ///The primary key of a row of `team_members`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct TeamMemberKey {
        ///The `organization_namespace_id` column of the key.
        pub organization_namespace_id: ::rosetta_uuid::Uuid,
        ///The `organization_id` column of the key.
        pub organization_id: ::rosetta_uuid::Uuid,
        ///The `team_namespace_id` column of the key.
        pub team_namespace_id: ::rosetta_uuid::Uuid,
        ///The `team_id` column of the key.
        pub team_id: ::rosetta_uuid::Uuid,
        ///The `user_id` column of the key.
        pub user_id: ::rosetta_uuid::Uuid,
    }
    ///Sets the primary key of a `team_members` row from one key on its builder.
    pub trait SetTeamMemberKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: TeamMemberKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: TeamMemberKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetTeamMemberKey for T
    where
        T: ::diesel::associations::HasTable<Table = team_members::table>
            + ::diesel_builders::SetColumn<team_members::organization_namespace_id>
            + ::diesel_builders::SetColumn<team_members::organization_id>
            + ::diesel_builders::SetColumn<team_members::team_namespace_id>
            + ::diesel_builders::SetColumn<team_members::team_id>
            + ::diesel_builders::SetColumn<team_members::user_id>,
    {
        #[inline]
        fn key_ref(&mut self, key: TeamMemberKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                team_members::organization_namespace_id,
            >::set_column(self, key.organization_namespace_id);
            ::diesel_builders::SetColumn::<
                team_members::organization_id,
            >::set_column(self, key.organization_id);
            ::diesel_builders::SetColumn::<
                team_members::team_namespace_id,
            >::set_column(self, key.team_namespace_id);
            ::diesel_builders::SetColumn::<
                team_members::team_id,
            >::set_column(self, key.team_id);
            ::diesel_builders::SetColumn::<
                team_members::user_id,
            >::set_column(self, key.user_id);
            self
        }
    }
    impl ::diesel::expression_methods::EqAll<TeamMemberKey>
    for (
        team_members::organization_namespace_id,
        team_members::organization_id,
        team_members::team_namespace_id,
        team_members::team_id,
        team_members::user_id,
    ) {
        type Output = <(
            team_members::organization_namespace_id,
            team_members::organization_id,
            team_members::team_namespace_id,
            team_members::team_id,
            team_members::user_id,
        ) as ::diesel::expression_methods::EqAll<
            (
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
            ),
        >>::Output;
        #[inline]
        fn eq_all(self, key: TeamMemberKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(
                self,
                (
                    key.organization_namespace_id,
                    key.organization_id,
                    key.team_namespace_id,
                    key.team_id,
                    key.user_id,
                ),
            )
        }
    }
    ///Sets the `organization_namespace_id, organization_id, user_id` columns of a `team_members` row from one key on its builder.
    pub trait SetTeamMemberMembershipKey: Sized {
        ///Sets `organization_namespace_id`, `organization_id`, `user_id` from `key`.
        fn membership_key_ref(
            &mut self,
            key: ::connetto_schema::MembershipKey,
        ) -> &mut Self;
        ///Sets `organization_namespace_id`, `organization_id`, `user_id` from `key`.
        #[inline]
        #[must_use]
        fn membership_key(mut self, key: ::connetto_schema::MembershipKey) -> Self {
            self.membership_key_ref(key);
            self
        }
    }
    impl<T> SetTeamMemberMembershipKey for T
    where
        T: ::diesel_builders::SetColumn<team_members::organization_namespace_id>
            + ::diesel_builders::SetColumn<team_members::organization_id>
            + ::diesel_builders::SetColumn<team_members::user_id>,
    {
        #[inline]
        fn membership_key_ref(
            &mut self,
            key: ::connetto_schema::MembershipKey,
        ) -> &mut Self {
            ::diesel_builders::SetColumn::<
                team_members::organization_namespace_id,
            >::set_column(self, key.organization_namespace_id);
            ::diesel_builders::SetColumn::<
                team_members::organization_id,
            >::set_column(self, key.organization_id);
            ::diesel_builders::SetColumn::<
                team_members::user_id,
            >::set_column(self, key.user_id);
            self
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        team_members, ::connetto_schema::memberships
    );
    ::diesel::allow_tables_to_appear_in_same_query!(
        team_members, ::connetto_schema::teams
    );
}
#[cfg(feature = "models")]
pub use team_members_model::*;
#[cfg(feature = "models")]
pub mod teams_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Organization teams arranged in a parent hierarchy.
    #[table_model(ancestors(connetto_schema::grantees))]
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[diesel(primary_key(namespace_id, id))]
    #[table_model(
        foreign_key(
            (organization_namespace_id, organization_id),
            (
                ::connetto_schema::organizations::namespace_id,
                ::connetto_schema::organizations::id
            )
        )
    )]
    #[table_model(
        foreign_key(
            (organization_namespace_id, organization_id, parent_namespace_id, parent_id),
            (
                teams::organization_namespace_id,
                teams::organization_id,
                teams::namespace_id,
                teams::id
            )
        )
    )]
    #[table_model(
        default(
            connetto_schema::grantees::kind,
            ::connetto_schema::authz_grantee_kind::GranteeKind::Team
        )
    )]
    #[diesel(table_name = teams)]
    pub struct Team {
        ///Namespace containing the team grantee.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        namespace_id: ::rosetta_uuid::Uuid,
        ///Team identifier within its namespace.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        ///Constant `team` discriminator for the grantee reference.
        #[same_as(connetto_schema::grantees::kind)]
        #[table_model(database_default)]
        #[diesel(
            sql_type = ::connetto_schema::authz_grantee_kind::sql_types::GranteeKind
        )]
        kind: ::connetto_schema::authz_grantee_kind::GranteeKind,
        ///Namespace of the organization containing the team.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the organization containing the team.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///Namespace of the parent team, absent for a root team.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        parent_namespace_id: Option<::rosetta_uuid::Uuid>,
        ///Identifier of the parent team within the same organization.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        parent_id: Option<::rosetta_uuid::Uuid>,
    }
    ::diesel_builders::prelude::unique_index!(
        teams::organization_namespace_id, teams::organization_id, teams::namespace_id,
        teams::id
    );
    impl ::diesel_builders::ValidateColumn<teams::kind>
    for <teams::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(
            kind: &::connetto_schema::authz_grantee_kind::GranteeKind,
        ) -> Result<(), Self::Error> {
            use diesel::Column;
            if *kind != ::connetto_schema::authz_grantee_kind::GranteeKind::Team {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::teams::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[crate::teams::kind::NAME],
                        "kind = 'team'::authz.grantee_kind",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::ValidateRecord<teams::table>
    for <teams::table as ::diesel_builders::TableExt>::NewValues {
        #[inline]
        fn validate_record(&self) -> Result<(), ::validation_errors::ValidationError> {
            use diesel::Column;
            if let (Some(parent_namespace_id), Some(parent_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    teams::parent_namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    teams::parent_id,
                >>::may_get_column_ref(self),
            ) && (*parent_namespace_id).is_none() != (*parent_id).is_none()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::teams::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::teams::parent_namespace_id::NAME,
                            crate::teams::parent_id::NAME,
                        ],
                        "(parent_namespace_id IS NULL) = (parent_id IS NULL)",
                    ),
                );
            }
            if let (
                Some(parent_namespace_id),
                Some(parent_id),
                Some(namespace_id),
                Some(id),
            ) = (
                <Self as diesel_builders::MayGetColumn<
                    teams::parent_namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    teams::parent_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    teams::namespace_id,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    teams::id,
                >>::may_get_column_ref(self),
            )
                && (match (
                    (*parent_namespace_id)
                        .zip(Some(*namespace_id))
                        .map(|(left, right)| left != right),
                    (*parent_id).zip(Some(*id)).map(|(left, right)| left != right),
                ) {
                    (Some(true), _) | (_, Some(true)) => Some(true),
                    (Some(_), Some(_)) => Some(!true),
                    _ => None,
                }) == Some(false)
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::teams::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::teams::parent_namespace_id::NAME,
                            crate::teams::namespace_id::NAME,
                            crate::teams::parent_id::NAME,
                            crate::teams::id::NAME,
                        ],
                        "(parent_namespace_id, parent_id) <> (namespace_id, id)",
                    ),
                );
            }
            Ok(())
        }
    }
    impl ::diesel_builders::GetColumn<connetto_schema::grantees::namespace_id> for Team {
        fn get_column_ref(
            &self,
        ) -> &<teams::namespace_id as ::diesel_builders::ColumnTyped>::ColumnType {
            &self.namespace_id
        }
    }
    impl ::diesel_builders::GetColumn<connetto_schema::grantees::id> for Team {
        fn get_column_ref(
            &self,
        ) -> &<teams::id as ::diesel_builders::ColumnTyped>::ColumnType {
            &self.id
        }
    }
    impl Team {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> TeamKey {
            TeamKey {
                namespace_id: self.namespace_id,
                id: self.id,
            }
        }
        ///Returns the key of the `organizations` row that foreign key `teams (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id)` references.
        #[inline]
        #[must_use]
        pub fn organization_key(&self) -> ::connetto_schema::OrganizationKey {
            ::connetto_schema::OrganizationKey {
                namespace_id: self.organization_namespace_id,
                id: self.organization_id,
            }
        }
    }
    ///The primary key of a row of `teams`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct TeamKey {
        ///The `namespace_id` column of the key.
        pub namespace_id: ::rosetta_uuid::Uuid,
        ///The `id` column of the key.
        pub id: ::rosetta_uuid::Uuid,
    }
    ///Sets the primary key of a `teams` row from one key on its builder.
    pub trait SetTeamKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: TeamKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: TeamKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetTeamKey for T
    where
        T: ::diesel::associations::HasTable<Table = teams::table>
            + ::diesel_builders::SetColumn<teams::namespace_id>
            + ::diesel_builders::SetColumn<teams::id>
            + ::diesel_builders::SetColumn<::connetto_schema::grantees::namespace_id>
            + ::diesel_builders::SetColumn<::connetto_schema::grantees::id>,
    {
        #[inline]
        fn key_ref(&mut self, key: TeamKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                teams::namespace_id,
            >::set_column(self, key.namespace_id);
            ::diesel_builders::SetColumn::<teams::id>::set_column(self, key.id);
            ::diesel_builders::SetColumn::<
                ::connetto_schema::grantees::namespace_id,
            >::set_column(self, key.namespace_id);
            ::diesel_builders::SetColumn::<
                ::connetto_schema::grantees::id,
            >::set_column(self, key.id);
            self
        }
    }
    ///Checks and sets the primary key of a `teams` row from one key on its builder.
    pub trait TrySetTeamKey: Sized {
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_key_ref(
            &mut self,
            key: TeamKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets every column of the primary key from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_key(
            mut self,
            key: TeamKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetTeamKey for T
    where
        T: ::diesel::associations::HasTable<Table = teams::table>
            + ::diesel_builders::TrySetColumn<teams::namespace_id>
            + ::diesel_builders::TrySetColumn<teams::id>
            + ::diesel_builders::TrySetColumn<::connetto_schema::grantees::namespace_id>
            + ::diesel_builders::TrySetColumn<::connetto_schema::grantees::id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<teams::namespace_id>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<teams::id>>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                ::connetto_schema::grantees::namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                ::connetto_schema::grantees::id,
            >>::Error,
        >,
    {
        #[inline]
        fn try_key_ref(
            &mut self,
            key: TeamKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                teams::namespace_id,
            >::try_set_column(self, key.namespace_id)?;
            ::diesel_builders::TrySetColumn::<teams::id>::try_set_column(self, key.id)?;
            ::diesel_builders::TrySetColumn::<
                ::connetto_schema::grantees::namespace_id,
            >::try_set_column(self, key.namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                ::connetto_schema::grantees::id,
            >::try_set_column(self, key.id)?;
            Ok(self)
        }
    }
    impl From<TeamKey> for ::connetto_schema::GranteeKey {
        #[inline]
        fn from(key: TeamKey) -> Self {
            Self {
                namespace_id: key.namespace_id,
                id: key.id,
            }
        }
    }
    impl ::diesel::expression_methods::EqAll<TeamKey>
    for (teams::namespace_id, teams::id) {
        type Output = <(
            teams::namespace_id,
            teams::id,
        ) as ::diesel::expression_methods::EqAll<
            (::rosetta_uuid::Uuid, ::rosetta_uuid::Uuid),
        >>::Output;
        #[inline]
        fn eq_all(self, key: TeamKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(self, (key.namespace_id, key.id))
        }
    }
    ///Sets the `organization_namespace_id, organization_id` columns of a `teams` row from one key on its builder.
    pub trait SetTeamOrganizationKey: Sized {
        ///Sets `organization_namespace_id`, `organization_id` from `key`.
        fn organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> &mut Self;
        ///Sets `organization_namespace_id`, `organization_id` from `key`.
        #[inline]
        #[must_use]
        fn organization_key(mut self, key: ::connetto_schema::OrganizationKey) -> Self {
            self.organization_key_ref(key);
            self
        }
    }
    impl<T> SetTeamOrganizationKey for T
    where
        T: ::diesel_builders::SetColumn<teams::organization_namespace_id>
            + ::diesel_builders::SetColumn<teams::organization_id>,
    {
        #[inline]
        fn organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> &mut Self {
            ::diesel_builders::SetColumn::<
                teams::organization_namespace_id,
            >::set_column(self, key.namespace_id);
            ::diesel_builders::SetColumn::<
                teams::organization_id,
            >::set_column(self, key.id);
            self
        }
    }
    ///Checks and sets the `organization_namespace_id, organization_id` columns of a `teams` row from one key on its builder.
    pub trait TrySetTeamOrganizationKey: Sized {
        ///Checks and sets `organization_namespace_id`, `organization_id` from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        fn try_organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError>;
        ///Checks and sets `organization_namespace_id`, `organization_id` from `key`.
        ///
        ///# Errors
        ///
        ///Returns a validation error if a column or a propagated value is rejected.
        #[inline]
        fn try_organization_key(
            mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<Self, ::validation_errors::ValidationError> {
            self.try_organization_key_ref(key)?;
            Ok(self)
        }
    }
    impl<T> TrySetTeamOrganizationKey for T
    where
        T: ::diesel_builders::TrySetColumn<teams::organization_namespace_id>
            + ::diesel_builders::TrySetColumn<teams::organization_id>,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<
                teams::organization_namespace_id,
            >>::Error,
        >,
        ::validation_errors::ValidationError: From<
            <T as ::diesel_builders::ValidateColumn<teams::organization_id>>::Error,
        >,
    {
        #[inline]
        fn try_organization_key_ref(
            &mut self,
            key: ::connetto_schema::OrganizationKey,
        ) -> Result<&mut Self, ::validation_errors::ValidationError> {
            ::diesel_builders::TrySetColumn::<
                teams::organization_namespace_id,
            >::try_set_column(self, key.namespace_id)?;
            ::diesel_builders::TrySetColumn::<
                teams::organization_id,
            >::try_set_column(self, key.id)?;
            Ok(self)
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(teams, ::connetto_schema::grantees);
    ::diesel::allow_tables_to_appear_in_same_query!(
        teams, ::connetto_schema::organizations
    );
}
#[cfg(feature = "models")]
pub use teams_model::*;
#[cfg(feature = "models")]
pub mod user_blocks_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
    ///Organization-specific access blocks for user identities.
    #[diesel(primary_key(organization_namespace_id, organization_id, user_id))]
    #[diesel(table_name = user_blocks)]
    pub struct UserBlock {
        ///Namespace of the organization applying the user block.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the organization applying the user block.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///Identity of the blocked user.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        user_id: ::rosetta_uuid::Uuid,
        ///User block expiration time, absent for an indefinite block.
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        expires_at: Option<::rosetta_utc::TimestampUTC>,
    }
    impl UserBlock {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> UserBlockKey {
            UserBlockKey {
                organization_namespace_id: self.organization_namespace_id,
                organization_id: self.organization_id,
                user_id: self.user_id,
            }
        }
    }
    ///The primary key of a row of `user_blocks`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct UserBlockKey {
        ///The `organization_namespace_id` column of the key.
        pub organization_namespace_id: ::rosetta_uuid::Uuid,
        ///The `organization_id` column of the key.
        pub organization_id: ::rosetta_uuid::Uuid,
        ///The `user_id` column of the key.
        pub user_id: ::rosetta_uuid::Uuid,
    }
    ///Sets the primary key of a `user_blocks` row from one key on its builder.
    pub trait SetUserBlockKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: UserBlockKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: UserBlockKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetUserBlockKey for T
    where
        T: ::diesel::associations::HasTable<Table = user_blocks::table>
            + ::diesel_builders::SetColumn<user_blocks::organization_namespace_id>
            + ::diesel_builders::SetColumn<user_blocks::organization_id>
            + ::diesel_builders::SetColumn<user_blocks::user_id>,
    {
        #[inline]
        fn key_ref(&mut self, key: UserBlockKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                user_blocks::organization_namespace_id,
            >::set_column(self, key.organization_namespace_id);
            ::diesel_builders::SetColumn::<
                user_blocks::organization_id,
            >::set_column(self, key.organization_id);
            ::diesel_builders::SetColumn::<
                user_blocks::user_id,
            >::set_column(self, key.user_id);
            self
        }
    }
    impl ::diesel::expression_methods::EqAll<UserBlockKey>
    for (
        user_blocks::organization_namespace_id,
        user_blocks::organization_id,
        user_blocks::user_id,
    ) {
        type Output = <(
            user_blocks::organization_namespace_id,
            user_blocks::organization_id,
            user_blocks::user_id,
        ) as ::diesel::expression_methods::EqAll<
            (::rosetta_uuid::Uuid, ::rosetta_uuid::Uuid, ::rosetta_uuid::Uuid),
        >>::Output;
        #[inline]
        fn eq_all(self, key: UserBlockKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(
                self,
                (key.organization_namespace_id, key.organization_id, key.user_id),
            )
        }
    }
}
#[cfg(feature = "models")]
pub use user_blocks_model::*;
#[cfg(feature = "models")]
pub mod user_grants_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel::Associations,
        ::diesel_builders::prelude::TableModel
    )]
    ///Resource roles granted directly to individual users.
    #[diesel(belongs_to(connetto_schema::User, foreign_key = user_id))]
    #[diesel(
        primary_key(
            resource_namespace_id,
            resource_id,
            resource_kind,
            organization_namespace_id,
            organization_id,
            user_id
        )
    )]
    #[table_model(foreign_key((user_id), (::connetto_schema::users::id)))]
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
    #[table_model(
        foreign_key(
            (resource_namespace_id, resource_id, resource_archived),
            (
                ::connetto_schema::resources::namespace_id,
                ::connetto_schema::resources::id,
                ::connetto_schema::resources::archived
            )
        )
    )]
    #[diesel(table_name = user_grants)]
    pub struct UserGrant {
        ///Namespace of the resource covered by the user grant.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        resource_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the resource covered by the user grant.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        resource_id: ::rosetta_uuid::Uuid,
        ///Kind of the resource covered by the user grant.
        #[diesel(
            sql_type = ::connetto_schema::authz_resource_kind::sql_types::ResourceKind
        )]
        resource_kind: ::connetto_schema::authz_resource_kind::ResourceKind,
        ///Namespace of the organization containing the granted resource.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        ///Identifier of the organization containing the granted resource.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        ///Identity of the user receiving access.
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        user_id: ::rosetta_uuid::Uuid,
        ///User access level, one of `reader`, `writer` or `admin`.
        #[diesel(sql_type = ::connetto_schema::authz_role::sql_types::Role)]
        role: ::connetto_schema::authz_role::Role,
        ///User grant expiration time, absent for indefinite access.
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        expires_at: Option<::rosetta_utc::TimestampUTC>,
        ///Resource archive state maintained through cascading updates.
        #[table_model(generated)]
        resource_archived: bool,
    }
    impl UserGrant {
        /// Returns the primary key of this row.
        #[inline]
        #[must_use]
        pub fn key(&self) -> UserGrantKey {
            UserGrantKey {
                resource_namespace_id: self.resource_namespace_id,
                resource_id: self.resource_id,
                resource_kind: self.resource_kind,
                organization_namespace_id: self.organization_namespace_id,
                organization_id: self.organization_id,
                user_id: self.user_id,
            }
        }
    }
    ///The primary key of a row of `user_grants`.
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    pub struct UserGrantKey {
        ///The `resource_namespace_id` column of the key.
        pub resource_namespace_id: ::rosetta_uuid::Uuid,
        ///The `resource_id` column of the key.
        pub resource_id: ::rosetta_uuid::Uuid,
        ///The `resource_kind` column of the key.
        pub resource_kind: ::connetto_schema::authz_resource_kind::ResourceKind,
        ///The `organization_namespace_id` column of the key.
        pub organization_namespace_id: ::rosetta_uuid::Uuid,
        ///The `organization_id` column of the key.
        pub organization_id: ::rosetta_uuid::Uuid,
        ///The `user_id` column of the key.
        pub user_id: ::rosetta_uuid::Uuid,
    }
    ///Sets the primary key of a `user_grants` row from one key on its builder.
    pub trait SetUserGrantKey: Sized {
        ///Sets every column of the primary key from `key`.
        fn key_ref(&mut self, key: UserGrantKey) -> &mut Self;
        ///Sets every column of the primary key from `key`.
        #[inline]
        #[must_use]
        fn key(mut self, key: UserGrantKey) -> Self {
            self.key_ref(key);
            self
        }
    }
    impl<T> SetUserGrantKey for T
    where
        T: ::diesel::associations::HasTable<Table = user_grants::table>
            + ::diesel_builders::SetColumn<user_grants::resource_namespace_id>
            + ::diesel_builders::SetColumn<user_grants::resource_id>
            + ::diesel_builders::SetColumn<user_grants::resource_kind>
            + ::diesel_builders::SetColumn<user_grants::organization_namespace_id>
            + ::diesel_builders::SetColumn<user_grants::organization_id>
            + ::diesel_builders::SetColumn<user_grants::user_id>,
    {
        #[inline]
        fn key_ref(&mut self, key: UserGrantKey) -> &mut Self {
            ::diesel_builders::SetColumn::<
                user_grants::resource_namespace_id,
            >::set_column(self, key.resource_namespace_id);
            ::diesel_builders::SetColumn::<
                user_grants::resource_id,
            >::set_column(self, key.resource_id);
            ::diesel_builders::SetColumn::<
                user_grants::resource_kind,
            >::set_column(self, key.resource_kind);
            ::diesel_builders::SetColumn::<
                user_grants::organization_namespace_id,
            >::set_column(self, key.organization_namespace_id);
            ::diesel_builders::SetColumn::<
                user_grants::organization_id,
            >::set_column(self, key.organization_id);
            ::diesel_builders::SetColumn::<
                user_grants::user_id,
            >::set_column(self, key.user_id);
            self
        }
    }
    impl ::diesel::expression_methods::EqAll<UserGrantKey>
    for (
        user_grants::resource_namespace_id,
        user_grants::resource_id,
        user_grants::resource_kind,
        user_grants::organization_namespace_id,
        user_grants::organization_id,
        user_grants::user_id,
    ) {
        type Output = <(
            user_grants::resource_namespace_id,
            user_grants::resource_id,
            user_grants::resource_kind,
            user_grants::organization_namespace_id,
            user_grants::organization_id,
            user_grants::user_id,
        ) as ::diesel::expression_methods::EqAll<
            (
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
                ::connetto_schema::authz_resource_kind::ResourceKind,
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
                ::rosetta_uuid::Uuid,
            ),
        >>::Output;
        #[inline]
        fn eq_all(self, key: UserGrantKey) -> Self::Output {
            ::diesel::expression_methods::EqAll::eq_all(
                self,
                (
                    key.resource_namespace_id,
                    key.resource_id,
                    key.resource_kind,
                    key.organization_namespace_id,
                    key.organization_id,
                    key.user_id,
                ),
            )
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        user_grants, ::connetto_schema::resources
    );
    ::diesel::allow_tables_to_appear_in_same_query!(
        user_grants, ::connetto_schema::users
    );
}
#[cfg(feature = "models")]
pub use user_grants_model::*;
#[cfg(feature = "models")]
pub mod users_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel::Associations,
        ::diesel_builders::prelude::TableModel
    )]
    ///`owned_namespace_id` is the namespace the user creates in, never the namespace of its own identity.
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(belongs_to(connetto_schema::Namespace, foreign_key = owned_namespace_id))]
    #[table_model(
        foreign_key((owned_namespace_id), (::connetto_schema::namespaces::id))
    )]
    #[diesel(table_name = users)]
    pub struct User {
        ///User identity shared by memberships and individual grants.
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        ///Exclusive namespace in which this user creates objects.
        #[table_model(database_default)]
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        owned_namespace_id: ::rosetta_uuid::Uuid,
        ///Percentage of the user's allowance reserved for agents, from 0 to 100.
        #[table_model(database_default)]
        agent_share_percent: i32,
    }
    ::diesel_builders::prelude::unique_index!(users::owned_namespace_id);
    impl ::diesel_builders::ValidateColumn<users::agent_share_percent>
    for <users::table as ::diesel_builders::TableExt>::NewValues {
        type Error = ::validation_errors::ValidationError;
        #[inline]
        fn validate_column(agent_share_percent: &i32) -> Result<(), Self::Error> {
            use diesel::Column;
            if agent_share_percent < &0i32 {
                return Err(
                    ::validation_errors::ValidationError::greater_than_value(
                        <crate::users::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::users::agent_share_percent::NAME,
                        0f64,
                    ),
                );
            }
            if agent_share_percent > &100i32 {
                return Err(
                    ::validation_errors::ValidationError::smaller_than_value(
                        <crate::users::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        crate::users::agent_share_percent::NAME,
                        100f64,
                    ),
                );
            }
            Ok(())
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        users, ::connetto_schema::namespaces
    );
}
#[cfg(feature = "models")]
pub use users_model::*;
