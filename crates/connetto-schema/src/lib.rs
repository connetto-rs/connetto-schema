#![allow(
    ambiguous_glob_reexports,
    reason = "TableModel trait names can collide across tables"
)]
extern crate self as connetto_schema;
/// The description of the workspace, which `synql` parses as a
/// `BaseWorkspace` to generate another schema on top of it.
pub const DESCRIPTION: &str = include_str!("../synql.toml");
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
            (app_namespace_id, app_id),
            (::connetto_schema::apps::namespace_id, ::connetto_schema::apps::id)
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
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        namespace_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        #[table_model(generated)]
        #[diesel(
            sql_type = ::connetto_schema::authz_grantee_kind::sql_types::GranteeKind
        )]
        kind: ::connetto_schema::authz_grantee_kind::GranteeKind,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        app_namespace_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        app_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        #[table_model(default = ::rosetta_uuid::Uuid::new_v4())]
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        owned_namespace_id: ::rosetta_uuid::Uuid,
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
    ::diesel::allow_tables_to_appear_in_same_query!(
        app_installations, ::connetto_schema::apps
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
pub mod apps_model {
    #[derive(Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel_builders::prelude::TableModel
    )]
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
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        namespace_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        name: String,
    }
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
        id: i64,
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        at: ::rosetta_utc::TimestampUTC,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        actor_id: Option<::rosetta_uuid::Uuid>,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        original_actor_id: Option<::rosetta_uuid::Uuid>,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_namespace_id: Option<::rosetta_uuid::Uuid>,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_id: Option<::rosetta_uuid::Uuid>,
        table_name: String,
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema::authz_audit_operation::sql_types::AuditOperation
        )]
        operation: ::connetto_schema::authz_audit_operation::AuditOperation,
        #[infallible]
        #[diesel(sql_type = ::diesel::sql_types::Jsonb)]
        old_row: Option<::serde_json::Value>,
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
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        namespace_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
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
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[diesel(
        primary_key(resource_namespace_id, resource_id, grantee_namespace_id, grantee_id)
    )]
    #[table_model(
        foreign_key(
            (
                organization_namespace_id,
                organization_id,
                resource_namespace_id,
                resource_id,
                resource_archived
            ),
            (
                ::connetto_schema::resources::organization_namespace_id,
                ::connetto_schema::resources::organization_id,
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
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        resource_namespace_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        resource_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        grantee_namespace_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        grantee_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema::authz_grantee_kind::sql_types::GranteeKind
        )]
        grantee_kind: ::connetto_schema::authz_grantee_kind::GranteeKind,
        #[infallible]
        #[diesel(sql_type = ::connetto_schema::authz_role::sql_types::Role)]
        role: ::connetto_schema::authz_role::Role,
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        expires_at: Option<::rosetta_utc::TimestampUTC>,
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
            (organization_namespace_id, organization_id),
            (
                ::connetto_schema::organizations::namespace_id,
                ::connetto_schema::organizations::id
            )
        )
    )]
    #[table_model(
        foreign_key(
            (installation_namespace_id, installation_id),
            (
                ::connetto_schema::app_installations::namespace_id,
                ::connetto_schema::app_installations::id
            )
        )
    )]
    #[diesel(table_name = installation_blocks)]
    pub struct InstallationBlock {
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_namespace_id: ::rosetta_uuid::Uuid,
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_id: ::rosetta_uuid::Uuid,
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        expires_at: Option<::rosetta_utc::TimestampUTC>,
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        installation_blocks, ::connetto_schema::app_installations
    );
    ::diesel::allow_tables_to_appear_in_same_query!(
        installation_blocks, ::connetto_schema::organizations
    );
}
#[cfg(feature = "models")]
pub use installation_blocks_model::*;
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
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_namespace_id: ::rosetta_uuid::Uuid,
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_id: ::rosetta_uuid::Uuid,
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        #[diesel(
            sql_type = ::connetto_schema::authz_resource_kind::sql_types::ResourceKind
        )]
        kind: ::connetto_schema::authz_resource_kind::ResourceKind,
        #[diesel(sql_type = ::connetto_schema::authz_role::sql_types::Role)]
        max_role: ::connetto_schema::authz_role::Role,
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
    #[table_model(foreign_key((invited_by_id), (::connetto_schema::users::id)))]
    #[table_model(foreign_key((accepted_by_id), (::connetto_schema::users::id)))]
    #[diesel(table_name = invitations)]
    pub struct Invitation {
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        namespace_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        email: String,
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        expires_at: ::rosetta_utc::TimestampUTC,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        invited_by_id: ::rosetta_uuid::Uuid,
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
    ::diesel::allow_tables_to_appear_in_same_query!(
        invitations, ::connetto_schema::organizations
    );
    ::diesel::allow_tables_to_appear_in_same_query!(
        invitations, ::connetto_schema::users
    );
}
#[cfg(feature = "models")]
pub use invitations_model::*;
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
    #[table_model(
        foreign_key(
            (
                organization_namespace_id,
                organization_id,
                invitation_namespace_id,
                invitation_id
            ),
            (
                ::connetto_schema::invitations::organization_namespace_id,
                ::connetto_schema::invitations::organization_id,
                ::connetto_schema::invitations::namespace_id,
                ::connetto_schema::invitations::id
            )
        )
    )]
    #[diesel(table_name = memberships)]
    pub struct Membership {
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        user_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema::authz_membership_state::sql_types::MembershipState
        )]
        state: ::connetto_schema::authz_membership_state::MembershipState,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        invitation_namespace_id: Option<::rosetta_uuid::Uuid>,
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
    ::diesel::allow_tables_to_appear_in_same_query!(
        memberships, ::connetto_schema::invitations
    );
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
        #[table_model(default = ::rosetta_uuid::Uuid::new_v4())]
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        #[table_model(default = false)]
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
        ::diesel::Associations,
        ::diesel_builders::prelude::TableModel
    )]
    #[table_model(ancestors(connetto_schema::grantees))]
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(belongs_to(connetto_schema::User, foreign_key = created_by_id))]
    #[diesel(primary_key(namespace_id, id))]
    #[table_model(foreign_key((created_by_id), (::connetto_schema::users::id)))]
    #[table_model(
        default(
            connetto_schema::grantees::kind,
            ::connetto_schema::authz_grantee_kind::GranteeKind::Organization
        )
    )]
    #[diesel(table_name = organizations)]
    pub struct Organization {
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        namespace_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        #[table_model(generated)]
        #[diesel(
            sql_type = ::connetto_schema::authz_grantee_kind::sql_types::GranteeKind
        )]
        kind: ::connetto_schema::authz_grantee_kind::GranteeKind,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        created_by_id: ::rosetta_uuid::Uuid,
        ///The founder membership writes the admin grant that stamps `founded_at`.
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        founded_at: Option<::rosetta_utc::TimestampUTC>,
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
    ::diesel::allow_tables_to_appear_in_same_query!(
        organizations, ::connetto_schema::grantees
    );
    ::diesel::allow_tables_to_appear_in_same_query!(
        organizations, ::connetto_schema::users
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
        id: i64,
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        at: ::rosetta_utc::TimestampUTC,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        actor_id: Option<::rosetta_uuid::Uuid>,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        original_actor_id: Option<::rosetta_uuid::Uuid>,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_namespace_id: Option<::rosetta_uuid::Uuid>,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        installation_id: Option<::rosetta_uuid::Uuid>,
        table_name: String,
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema::authz_audit_operation::sql_types::AuditOperation
        )]
        operation: ::connetto_schema::authz_audit_operation::AuditOperation,
        #[infallible]
        #[diesel(sql_type = ::diesel::sql_types::Jsonb)]
        old_row: Option<::serde_json::Value>,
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
    #[table_model(ancestors(connetto_schema::users))]
    #[diesel(belongs_to(connetto_schema::User, foreign_key = id))]
    #[table_model(foreign_key((id), (::connetto_schema::users::id)))]
    #[diesel(table_name = platform_operators)]
    pub struct PlatformOperator {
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
pub mod resources_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel::Associations,
        ::diesel_builders::prelude::TableModel
    )]
    #[table_model(error = ::validation_errors::ValidationError)]
    #[table_model(record_error = ::validation_errors::ValidationError)]
    #[diesel(belongs_to(connetto_schema::User, foreign_key = created_by_id))]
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
    #[table_model(foreign_key((created_by_id), (::connetto_schema::users::id)))]
    #[table_model(
        foreign_key(
            (
                organization_namespace_id,
                organization_id,
                parent_namespace_id,
                parent_id,
                parent_kind,
                parent_archived
            ),
            (
                resources::organization_namespace_id,
                resources::organization_id,
                resources::namespace_id,
                resources::id,
                resources::kind,
                resources::archived
            )
        )
    )]
    #[diesel(table_name = resources)]
    pub struct Resource {
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        namespace_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(
            sql_type = ::connetto_schema::authz_resource_kind::sql_types::ResourceKind
        )]
        kind: ::connetto_schema::authz_resource_kind::ResourceKind,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        parent_namespace_id: Option<::rosetta_uuid::Uuid>,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        parent_id: Option<::rosetta_uuid::Uuid>,
        #[table_model(generated)]
        #[diesel(
            sql_type = ::connetto_schema::authz_resource_kind::sql_types::ResourceKind
        )]
        parent_kind: Option<::connetto_schema::authz_resource_kind::ResourceKind>,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        created_by_id: Option<::rosetta_uuid::Uuid>,
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        archived_at: Option<::rosetta_utc::TimestampUTC>,
        #[table_model(generated)]
        parent_archived: bool,
        #[table_model(generated)]
        inherits_archive: bool,
        #[table_model(generated)]
        archived: bool,
        #[table_model(default = false)]
        #[infallible]
        writers_can_share: bool,
    }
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
            if let (Some(kind), Some(created_by_id)) = (
                <Self as diesel_builders::MayGetColumn<
                    resources::kind,
                >>::may_get_column_ref(self),
                <Self as diesel_builders::MayGetColumn<
                    resources::created_by_id,
                >>::may_get_column_ref(self),
            )
                && (*kind
                    == ::connetto_schema::authz_resource_kind::ResourceKind::Ownable)
                    != (*created_by_id).is_some()
            {
                return Err(
                    ::validation_errors::ValidationError::check_violated(
                        <crate::resources::table as ::diesel_builders::TableExt>::TABLE_NAME,
                        &[
                            crate::resources::kind::NAME,
                            crate::resources::created_by_id::NAME,
                        ],
                        "(kind = 'ownable'::authz.resource_kind) = (created_by_id IS NOT NULL)",
                    ),
                );
            }
            Ok(())
        }
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        resources, ::connetto_schema::organizations
    );
    ::diesel::allow_tables_to_appear_in_same_query!(resources, ::connetto_schema::users);
}
#[cfg(feature = "models")]
pub use resources_model::*;
#[cfg(feature = "models")]
pub mod share_links_model {
    #[derive(Copy, Clone, Debug, Hash, Ord, PartialOrd, Eq, PartialEq)]
    #[derive(::serde::Serialize, ::serde::Deserialize)]
    #[derive(
        ::diesel::Queryable,
        ::diesel::Selectable,
        ::diesel::Identifiable,
        ::diesel::Associations,
        ::diesel_builders::prelude::TableModel
    )]
    #[table_model(ancestors(connetto_schema::grantees))]
    #[table_model(error = ::validation_errors::ValidationError)]
    #[diesel(belongs_to(connetto_schema::User, foreign_key = created_by_id))]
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
    #[table_model(foreign_key((created_by_id), (::connetto_schema::users::id)))]
    #[table_model(
        default(
            connetto_schema::grantees::kind,
            ::connetto_schema::authz_grantee_kind::GranteeKind::Link
        )
    )]
    #[diesel(table_name = share_links)]
    pub struct ShareLink {
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        namespace_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        #[table_model(generated)]
        #[diesel(
            sql_type = ::connetto_schema::authz_grantee_kind::sql_types::GranteeKind
        )]
        kind: ::connetto_schema::authz_grantee_kind::GranteeKind,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        expires_at: Option<::rosetta_utc::TimestampUTC>,
        #[infallible]
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        revoked_at: Option<::rosetta_utc::TimestampUTC>,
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
    ::diesel::allow_tables_to_appear_in_same_query!(
        share_links, ::connetto_schema::grantees
    );
    ::diesel::allow_tables_to_appear_in_same_query!(
        share_links, ::connetto_schema::organizations
    );
    ::diesel::allow_tables_to_appear_in_same_query!(
        share_links, ::connetto_schema::users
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
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        team_namespace_id: ::rosetta_uuid::Uuid,
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        team_id: ::rosetta_uuid::Uuid,
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        user_id: ::rosetta_uuid::Uuid,
        #[diesel(sql_type = ::connetto_schema::authz_team_role::sql_types::TeamRole)]
        team_role: ::connetto_schema::authz_team_role::TeamRole,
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
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        namespace_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        #[table_model(generated)]
        #[diesel(
            sql_type = ::connetto_schema::authz_grantee_kind::sql_types::GranteeKind
        )]
        kind: ::connetto_schema::authz_grantee_kind::GranteeKind,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        parent_namespace_id: Option<::rosetta_uuid::Uuid>,
        #[infallible]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        parent_id: Option<::rosetta_uuid::Uuid>,
    }
    ::diesel_builders::prelude::unique_index!(
        teams::organization_namespace_id, teams::organization_id, teams::namespace_id,
        teams::id
    );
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
        ::diesel::Associations,
        ::diesel_builders::prelude::TableModel
    )]
    #[diesel(belongs_to(connetto_schema::User, foreign_key = user_id))]
    #[diesel(primary_key(organization_namespace_id, organization_id, user_id))]
    #[table_model(foreign_key((user_id), (::connetto_schema::users::id)))]
    #[table_model(
        foreign_key(
            (organization_namespace_id, organization_id),
            (
                ::connetto_schema::organizations::namespace_id,
                ::connetto_schema::organizations::id
            )
        )
    )]
    #[diesel(table_name = user_blocks)]
    pub struct UserBlock {
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        user_id: ::rosetta_uuid::Uuid,
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        expires_at: Option<::rosetta_utc::TimestampUTC>,
    }
    ::diesel::allow_tables_to_appear_in_same_query!(
        user_blocks, ::connetto_schema::organizations
    );
    ::diesel::allow_tables_to_appear_in_same_query!(
        user_blocks, ::connetto_schema::users
    );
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
    #[diesel(belongs_to(connetto_schema::User, foreign_key = user_id))]
    #[diesel(primary_key(resource_namespace_id, resource_id, user_id))]
    #[table_model(foreign_key((user_id), (::connetto_schema::users::id)))]
    #[table_model(
        foreign_key(
            (
                organization_namespace_id,
                organization_id,
                resource_namespace_id,
                resource_id,
                resource_archived
            ),
            (
                ::connetto_schema::resources::organization_namespace_id,
                ::connetto_schema::resources::organization_id,
                ::connetto_schema::resources::namespace_id,
                ::connetto_schema::resources::id,
                ::connetto_schema::resources::archived
            )
        )
    )]
    #[diesel(table_name = user_grants)]
    pub struct UserGrant {
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        resource_namespace_id: ::rosetta_uuid::Uuid,
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        resource_id: ::rosetta_uuid::Uuid,
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_namespace_id: ::rosetta_uuid::Uuid,
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        organization_id: ::rosetta_uuid::Uuid,
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        user_id: ::rosetta_uuid::Uuid,
        #[diesel(sql_type = ::connetto_schema::authz_role::sql_types::Role)]
        role: ::connetto_schema::authz_role::Role,
        #[diesel(sql_type = ::rosetta_utc::diesel_impls::TimestampUTC)]
        expires_at: Option<::rosetta_utc::TimestampUTC>,
        #[table_model(generated)]
        resource_archived: bool,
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
    #[diesel(belongs_to(connetto_schema::Namespace, foreign_key = owned_namespace_id))]
    #[table_model(
        foreign_key((owned_namespace_id), (::connetto_schema::namespaces::id))
    )]
    #[diesel(table_name = users)]
    pub struct User {
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        id: ::rosetta_uuid::Uuid,
        #[table_model(default = ::rosetta_uuid::Uuid::new_v4())]
        #[diesel(sql_type = ::rosetta_uuid::diesel_impls::Uuid)]
        owned_namespace_id: ::rosetta_uuid::Uuid,
    }
    ::diesel_builders::prelude::unique_index!(users::owned_namespace_id);
    ::diesel::allow_tables_to_appear_in_same_query!(
        users, ::connetto_schema::namespaces
    );
}
#[cfg(feature = "models")]
pub use users_model::*;
