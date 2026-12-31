//! Rows in `COPY` text format, grouped per table in the order the loader
//! writes them, so every foreign key finds its row in an earlier `COPY`.

use std::fmt::Write as _;

use super::id::Id;

/// Declares `Table`, its `ALL` list and its position in that list from one
/// list of variants.
macro_rules! tables {
    ($($table:ident),+ $(,)?) => {
        /// A table the generator writes, listed in loading order.
        #[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
        pub enum Table {
            $($table),+
        }

        impl Table {
            /// Every table in loading order.
            pub const ALL: [Self; 0 $(+ tables!(@one $table))+] = [$(Self::$table),+];

            /// The position of the table in `ALL`.
            const fn index(self) -> usize {
                tables!(@arms self, 0, [], $($table)+)
            }
        }
    };
    (@one $table:ident) => {
        1
    };
    (@arms $value:ident, $position:expr, [$($arms:tt)*], $head:ident $($tail:ident)*) => {
        tables!(@arms $value, $position + 1, [$($arms)* Self::$head => $position,], $($tail)*)
    };
    (@arms $value:ident, $position:expr, [$($arms:tt)*],) => {
        match $value {
            $($arms)*
        }
    };
}

tables!(
    Users,
    PlatformOperators,
    Organizations,
    Resources,
    Memberships,
    Teams,
    TeamMembers,
    Apps,
    AppListVersions,
    AppInstallations,
    InstallationPermissions,
    AgentConsents,
    ShareLinks,
    Grants,
    UserGrants,
    UserBlocks,
    InstallationBlocks,
    Invitations,
    AuditEvents,
    PlatformAuditEvents,
    EditClaims,
);

impl Table {
    /// The `COPY ... FROM STDIN` statement whose columns the rows of this
    /// table spell, in order.
    #[must_use]
    pub const fn copy_statement(self) -> &'static str {
        match self {
            Self::Users => "COPY public.users (id, owned_namespace_id) FROM STDIN",
            Self::PlatformOperators => "COPY public.platform_operators (id) FROM STDIN",
            Self::Organizations => {
                "COPY public.organizations (namespace_id, id, created_by_id) FROM STDIN"
            }
            Self::Resources => {
                "COPY public.resources (namespace_id, id, kind, organization_namespace_id, organization_id, \
                 parent_namespace_id, parent_id, created_by_id, archived_at, writers_can_share) FROM STDIN"
            }
            Self::Memberships => {
                "COPY public.memberships (organization_namespace_id, organization_id, user_id, state) FROM STDIN"
            }
            Self::Teams => {
                "COPY public.teams (namespace_id, id, organization_namespace_id, organization_id, \
                 parent_namespace_id, parent_id) FROM STDIN"
            }
            Self::TeamMembers => {
                "COPY public.team_members (team_namespace_id, team_id, organization_namespace_id, \
                 organization_id, user_id, team_role) FROM STDIN"
            }
            Self::Apps => {
                "COPY public.apps (namespace_id, id, organization_namespace_id, organization_id, name) FROM STDIN"
            }
            Self::AppListVersions => {
                "COPY public.app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version) FROM STDIN"
            }
            Self::AppInstallations => {
                "COPY public.app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, \
                 organization_id, owned_namespace_id, accepted_version) FROM STDIN"
            }
            Self::InstallationPermissions => {
                "COPY public.installation_permissions (installation_namespace_id, installation_id, \
                 organization_namespace_id, organization_id, kind, max_role) FROM STDIN"
            }
            Self::AgentConsents => {
                "COPY public.agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id) FROM STDIN"
            }
            Self::ShareLinks => {
                "COPY public.share_links (namespace_id, id, organization_namespace_id, organization_id, \
                 expires_at, revoked_at, created_by_id) FROM STDIN"
            }
            Self::Grants => {
                "COPY public.grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, \
                 grantee_namespace_id, grantee_id, grantee_kind, role, expires_at) FROM STDIN"
            }
            Self::UserGrants => {
                "COPY public.user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, \
                 organization_id, user_id, role, expires_at) FROM STDIN"
            }
            Self::UserBlocks => {
                "COPY public.user_blocks (organization_namespace_id, organization_id, user_id, expires_at) \
                 FROM STDIN"
            }
            Self::InstallationBlocks => {
                "COPY public.installation_blocks (organization_namespace_id, organization_id, \
                 installation_namespace_id, installation_id, expires_at) FROM STDIN"
            }
            Self::Invitations => {
                "COPY public.invitations (namespace_id, id, organization_namespace_id, organization_id, \
                 email, expires_at, invited_by_id) FROM STDIN"
            }
            Self::AuditEvents => {
                "COPY public.audit_events (at, organization_namespace_id, organization_id, actor_id, \
                 table_name, operation, new_row) FROM STDIN"
            }
            Self::PlatformAuditEvents => {
                "COPY public.platform_audit_events (at, actor_id, table_name, operation, new_row) FROM STDIN"
            }
            Self::EditClaims => {
                "COPY public.edit_claims (namespace_id, id, organization_namespace_id, organization_id, \
                 resource_namespace_id, resource_id, resource_kind, user_id, holding, started_at, expires_at) FROM STDIN"
            }
        }
    }
}

/// One column value.
#[derive(Clone, Copy, Debug)]
pub enum Value<'a> {
    Null,
    Id(Id),
    Text(&'a str),
    Bytes(&'a [u8]),
    Bool(bool),
}

impl From<Id> for Value<'_> {
    fn from(id: Id) -> Self {
        Self::Id(id)
    }
}

impl<'a> From<&'a str> for Value<'a> {
    fn from(text: &'a str) -> Self {
        Self::Text(text)
    }
}

impl From<Option<Id>> for Value<'_> {
    fn from(id: Option<Id>) -> Self {
        id.map_or(Self::Null, Self::Id)
    }
}

impl From<bool> for Value<'_> {
    fn from(flag: bool) -> Self {
        Self::Bool(flag)
    }
}

/// Rows per table, ready for `COPY`, the core tables first and then the
/// tables of a schema built on the core in the order it first wrote them.
#[derive(Debug, Default)]
pub struct Batch {
    rows: [String; Table::ALL.len()],
    counts: [u64; Table::ALL.len()],
    extra: Vec<(&'static str, String, u64)>,
}

impl Batch {
    /// Appends one row to `table`.
    pub fn push(&mut self, table: Table, values: &[Value<'_>]) {
        write_row(&mut self.rows[table.index()], values);
        self.counts[table.index()] += 1;
    }

    /// Appends one row to the table `copy_statement` loads, a
    /// `COPY ... FROM STDIN` of a table outside the core.
    pub fn push_extra(&mut self, copy_statement: &'static str, values: &[Value<'_>]) {
        let position = self
            .extra
            .iter()
            .position(|(statement, _, _)| *statement == copy_statement);
        let position = position.unwrap_or_else(|| {
            self.extra.push((copy_statement, String::new(), 0));
            self.extra.len() - 1
        });
        let (_, rows, count) = &mut self.extra[position];
        write_row(rows, values);
        *count += 1;
    }

    /// Every `COPY` statement with its text and row count, in loading order,
    /// skipping tables the batch holds no row of.
    pub fn copies(&self) -> impl Iterator<Item = (&'static str, &str, u64)> {
        Table::ALL
            .iter()
            .map(|table| {
                (
                    table.copy_statement(),
                    self.rows[table.index()].as_str(),
                    self.counts[table.index()],
                )
            })
            .chain(
                self.extra
                    .iter()
                    .map(|(statement, rows, count)| (*statement, rows.as_str(), *count)),
            )
            .filter(|(_, _, count)| *count > 0)
    }

    /// The `COPY` text of `table`, empty when the batch holds no row of it.
    #[must_use]
    pub fn text(&self, table: Table) -> &str {
        &self.rows[table.index()]
    }

    /// How many rows of `table` the batch holds.
    #[must_use]
    pub fn count(&self, table: Table) -> u64 {
        self.counts[table.index()]
    }
}

fn write_row(line: &mut String, values: &[Value<'_>]) {
    for (position, value) in values.iter().enumerate() {
        if position > 0 {
            line.push('\t');
        }
        match value {
            Value::Null => line.push_str("\\N"),
            Value::Id(id) => write!(line, "{id}").expect("writing to a String succeeds"),
            Value::Text(text) => escape_into(line, text),
            Value::Bytes(bytes) => {
                line.push_str("\\\\x");
                for byte in *bytes {
                    write!(line, "{byte:02x}").expect("writing to a String succeeds");
                }
            }
            Value::Bool(flag) => line.push(if *flag { 't' } else { 'f' }),
        }
    }
    line.push('\n');
}

fn escape_into(line: &mut String, text: &str) {
    for character in text.chars() {
        match character {
            '\\' => line.push_str("\\\\"),
            '\t' => line.push_str("\\t"),
            '\n' => line.push_str("\\n"),
            '\r' => line.push_str("\\r"),
            other => line.push(other),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::{Batch, Table, Value};
    use crate::generate::id::{Id, Kind};

    #[test]
    fn every_table_sits_at_its_position_in_all() {
        for (position, table) in Table::ALL.into_iter().enumerate() {
            assert_eq!(table.index(), position, "{table:?}");
        }
    }

    #[test]
    fn rows_escape_text_bytes_and_nulls() {
        let mut batch = Batch::default();
        batch.push(
            Table::ShareLinks,
            &[
                Id::new(Kind::Link, 1, 2).into(),
                Value::Text("a\tb\\c\n"),
                Value::Bytes(&[0, 255]),
                Value::Null,
                true.into(),
            ],
        );
        assert_eq!(
            batch.text(Table::ShareLinks),
            "05000001-0000-7000-8000-000000000002\ta\\tb\\\\c\\n\t\\\\x00ff\t\\N\tt\n"
        );
        assert_eq!(batch.count(Table::ShareLinks), 1);
        assert_eq!(batch.text(Table::Users), "");
    }
}
