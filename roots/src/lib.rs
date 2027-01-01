//! Generates the SQL that versions an application's roots, from a
//! `pg_diesel` read of the applied application schema.
//!
//! A root is a table holding one row per live resource and per copy of it. The
//! tables it owns are found through their keys, and an application declares
//! only what its keys cannot say, the [`ReadCarrying`] references, each
//! [`Root`]'s freeze check and the tables that reference ownables without
//! belonging to one. [`generate()`] writes the policies, freeze guards,
//! scope policies, audit triggers, live views, conflict tables and copy
//! functions as [`Documents`], which the application commits. [`check()`]
//! reports the keys the generator cannot build on, and [`LintFacts`] holds
//! what a `SQLippy` run over the applied documents needs.

mod lint;
mod model;
mod sql;

use std::{collections::BTreeSet, fmt};

use pg_diesel::PgDieselDatabase;
use sql_traits::errors::LookupError;

pub use lint::LintFacts;

/// A table holding one row per live resource and per copy of it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Root {
    pub(crate) schema: String,
    pub(crate) table: String,
    pub(crate) freeze_check: Option<(String, String)>,
}

impl Root {
    /// The root table `table` of `schema`.
    pub fn new(schema: impl Into<String>, table: impl Into<String>) -> Self {
        Self {
            schema: schema.into(),
            table: table.into(),
            freeze_check: None,
        }
    }

    /// Runs `function` of `schema` on every proposal and revision once its
    /// rows are copied. It takes the root key as `(UUID, UUID)`, returns
    /// `VOID` and raises to refuse the copy.
    #[must_use]
    pub fn with_freeze_check(
        mut self,
        schema: impl Into<String>,
        function: impl Into<String>,
    ) -> Self {
        self.freeze_check = Some((schema.into(), function.into()));
        self
    }
}

/// A frozen reference of an owned table that admits the readers of its root to
/// the revision it names.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ReadCarrying {
    pub(crate) schema: String,
    pub(crate) table: String,
    pub(crate) foreign_key: String,
}

impl ReadCarrying {
    /// The reference held by the constraint `foreign_key` of `table`.
    pub fn new(
        schema: impl Into<String>,
        table: impl Into<String>,
        foreign_key: impl Into<String>,
    ) -> Self {
        Self {
            schema: schema.into(),
            table: table.into(),
            foreign_key: foreign_key.into(),
        }
    }
}

/// What an application declares about its roots.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Declarations {
    pub(crate) roots: Vec<Root>,
    pub(crate) read_carrying: Vec<ReadCarrying>,
    pub(crate) unowned: BTreeSet<(String, String)>,
}

impl Declarations {
    /// Adds a root.
    #[must_use]
    pub fn with_root(mut self, root: Root) -> Self {
        self.roots.push(root);
        self
    }

    /// Adds a read-carrying reference.
    #[must_use]
    pub fn with_read_carrying(mut self, reference: ReadCarrying) -> Self {
        self.read_carrying.push(reference);
        self
    }

    /// States that the rows of `table` belong to none of the ownables they are
    /// deleted with, so no edit claim covers them or the rows they own.
    #[must_use]
    pub fn with_unowned(mut self, schema: impl Into<String>, table: impl Into<String>) -> Self {
        self.unowned.insert((schema.into(), table.into()));
        self
    }
}

/// A key or declaration the generator cannot build on.
#[derive(Debug, Clone, PartialEq, Eq)]
#[non_exhaustive]
pub enum Finding {
    /// The declared root is no table of the read.
    MissingRoot {
        /// The declared table.
        root: String,
    },
    /// Two roots, or two tables callers write under an ownable or a fork, have
    /// one name in different schemas. The requests, the scopes of an
    /// installation and the checks of edit claims cannot tell them apart.
    SameName {
        /// The name.
        name: String,
    },
    /// The root lacks one of the keys every root holds.
    IncompleteRoot {
        /// The root table.
        root: String,
        /// The key it lacks.
        missing: &'static str,
    },
    /// The root's freeze check is no function of the read.
    MissingFreezeCheck {
        /// The root table.
        root: String,
        /// The declared function.
        function: String,
    },
    /// A table references a root with its own kind column, but its primary key
    /// does not start with that root's key.
    KeyWithoutRoot {
        /// The table.
        table: String,
        /// The foreign key onto the root.
        foreign_key: String,
    },
    /// A table's primary key starts with a root's key, but no foreign key
    /// checks that key together with the root's kind.
    OwnershipWithoutKind {
        /// The table.
        table: String,
        /// The root its primary key starts with.
        root: String,
    },
    /// A copied table lacks `organization_namespace_id` or `organization_id`.
    WithoutOrganization {
        /// The table.
        table: String,
    },
    /// Several foreign keys declare the ownership of one table.
    SeveralOwners {
        /// The table.
        table: String,
        /// The foreign keys.
        foreign_keys: Vec<String>,
    },
    /// A table shared between owners, or one whose rows belong to a shared
    /// row, does not reference `resources` with the key and kind of its owner.
    SharedWithoutKind {
        /// The table.
        table: String,
    },
    /// A table's rows belong to a shared row and to its owner, but its primary
    /// key does not start with the owner key.
    SharedWithoutOwnerKey {
        /// The table.
        table: String,
        /// The foreign key onto the shared row.
        foreign_key: String,
    },
    /// Two roots own rows of one shared table, which the generated policies
    /// cannot tell apart.
    SharedBetweenRoots {
        /// The table.
        table: String,
    },
    /// The declared read-carrying reference is no foreign key of an owned
    /// table onto a declared root.
    MissingReference {
        /// The table.
        table: String,
        /// The declared constraint.
        foreign_key: String,
    },
    /// A read-carrying reference does not pin its target's kind to `revision`
    /// through a constant generated column.
    ReferenceNotFrozen {
        /// The table.
        table: String,
        /// The foreign key.
        foreign_key: String,
    },
    /// A foreign key leaving the copied rows of a root deletes or changes them
    /// with the row it references, frozen ones included.
    DeleteActionLeavingRoot {
        /// The table.
        table: String,
        /// The foreign key.
        foreign_key: String,
    },
    /// A foreign key deletes or changes a row with a row of the same table or
    /// of a table that references it, so a merge would lose rows unseen.
    DeleteActionWithinTable {
        /// The table.
        table: String,
        /// The foreign key.
        foreign_key: String,
    },
    /// A foreign key references a row that names a revision in its primary key,
    /// or in a column no caller updates, so publication writes that row again
    /// under another key.
    MovedTarget {
        /// The table.
        table: String,
        /// The foreign key.
        foreign_key: String,
    },
    /// Foreign keys checked immediately form a cycle, so no order of tables
    /// copies the root.
    Cycle {
        /// The tables of the cycle and those that wait on it.
        tables: Vec<String>,
    },
    /// Callers write a table whose rows are deleted with an ownable, but no
    /// foreign key deleting them holds the ownable's key, so an edit claim
    /// cannot cover them.
    UnnamedOwner {
        /// The table.
        table: String,
    },
    /// Callers write a table whose rows are deleted with several ownables, so
    /// no edit claim covers them alone. [`Declarations::with_unowned`] names a
    /// table whose rows belong to none of them.
    AmbiguousOwner {
        /// The table.
        table: String,
        /// The columns naming each ownable.
        owners: Vec<String>,
    },
    /// A table declared unowned is copied with a root or holds one row per
    /// ownable, so its rows do belong to one.
    OwnedUnowned {
        /// The declared table.
        table: String,
    },
    /// A table declared unowned is no table of the read, is not written by
    /// callers, or has no rows deleted with an ownable.
    UnusedUnowned {
        /// The declared table.
        table: String,
    },
    /// A column of type `authz.co_edited_text` sits in a table no edit claim
    /// covers, so no claim can name its values.
    UnclaimableField {
        /// The table.
        table: String,
        /// The column.
        column: String,
    },
    /// A column of type `authz.co_edited_text` sits in a table whose
    /// `namespace_id` and `id` do not find one row of an ownable, so an edit
    /// claim cannot name its values.
    UnnamedField {
        /// The table.
        table: String,
        /// The column.
        column: String,
    },
    /// A generated name exceeds the 63 bytes `PostgreSQL` keeps.
    LongName {
        /// The name.
        name: String,
    },
    /// The conflict table of a table would hold two columns of one name, such
    /// as `base_present` for a data column `present`.
    RepeatedConflictColumn {
        /// The table whose rows conflict.
        table: String,
        /// The repeated name.
        column: String,
    },
}

impl fmt::Display for Finding {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::MissingRoot { root } => write!(formatter, "the root {root} is no table"),
            Self::SameName { name } => write!(formatter, "several tables are named {name}"),
            Self::IncompleteRoot { root, missing } => {
                write!(formatter, "the root {root} lacks {missing}")
            }
            Self::MissingFreezeCheck { root, function } => write!(
                formatter,
                "the freeze check {function} of {root} is no function"
            ),
            Self::KeyWithoutRoot { table, foreign_key } => write!(
                formatter,
                "the primary key of {table} does not start with the root key its foreign key {foreign_key} holds"
            ),
            Self::OwnershipWithoutKind { table, root } => write!(
                formatter,
                "the primary key of {table} starts with the key of {root}, but no foreign key checks it with the root's kind"
            ),
            Self::SeveralOwners {
                table,
                foreign_keys,
            } => write!(
                formatter,
                "{table} declares its ownership through {}",
                foreign_keys.join(", ")
            ),
            Self::WithoutOrganization { table } => write!(
                formatter,
                "{table} lacks organization_namespace_id or organization_id"
            ),
            Self::SharedWithoutKind { table } => write!(
                formatter,
                "the shared table {table} does not reference resources with its owner's key and kind"
            ),
            Self::SharedWithoutOwnerKey { table, foreign_key } => write!(
                formatter,
                "the primary key of {table} does not start with the owner key its foreign key {foreign_key} holds, so its rows are not copied"
            ),
            Self::SharedBetweenRoots { table } => {
                write!(formatter, "several roots own rows of {table}")
            }
            Self::MissingReference { table, foreign_key } => write!(
                formatter,
                "the read-carrying {foreign_key} of {table} is no foreign key of an owned table onto a root"
            ),
            Self::ReferenceNotFrozen { table, foreign_key } => write!(
                formatter,
                "the read-carrying {foreign_key} of {table} does not pin its target to a revision"
            ),
            Self::DeleteActionLeavingRoot { table, foreign_key } => write!(
                formatter,
                "the foreign key {foreign_key} of {table} leaves its root, so its delete action must be RESTRICT or NO ACTION"
            ),
            Self::DeleteActionWithinTable { table, foreign_key } => write!(
                formatter,
                "the foreign key {foreign_key} of {table} deletes rows with a row of its own table or of one referencing it, so its delete action must be RESTRICT or NO ACTION"
            ),
            Self::MovedTarget { table, foreign_key } => write!(
                formatter,
                "the foreign key {foreign_key} of {table} references a row whose key changes when publication moves the revision it names"
            ),
            Self::Cycle { tables } => write!(
                formatter,
                "immediate foreign keys between {} form a cycle",
                tables.join(", ")
            ),
            Self::UnnamedOwner { table } => write!(
                formatter,
                "the rows of {table} are deleted with an ownable no foreign key of theirs names"
            ),
            Self::AmbiguousOwner { table, owners } => write!(
                formatter,
                "the rows of {table} are deleted with several ownables, named by {}",
                owners.join(" and by ")
            ),
            Self::OwnedUnowned { table } => write!(
                formatter,
                "{table} is declared unowned, but its rows are copied with a root or extend an ownable"
            ),
            Self::UnusedUnowned { table } => write!(
                formatter,
                "{table} is declared unowned, but it is no table callers write whose rows are deleted with an ownable"
            ),
            Self::UnclaimableField { table, column } => write!(
                formatter,
                "the co-edited column {column} of {table} is in no table an edit claim covers"
            ),
            Self::UnnamedField { table, column } => write!(
                formatter,
                "the namespace_id and id of {table} do not find one row for its co-edited column {column}"
            ),
            Self::LongName { name } => {
                write!(formatter, "the generated name {name} exceeds 63 bytes")
            }
            Self::RepeatedConflictColumn { table, column } => write!(
                formatter,
                "the conflict table of {table} holds several columns named {column}"
            ),
        }
    }
}

/// Why no SQL was generated.
#[derive(Debug, thiserror::Error)]
#[non_exhaustive]
pub enum Error {
    /// The read does not resolve one of its own objects.
    #[error(transparent)]
    Lookup(#[from] LookupError),
    /// The schema or the declarations do not pass [`check()`].
    #[error("{}", .0.iter().map(ToString::to_string).collect::<Vec<_>>().join("\n"))]
    Findings(Vec<Finding>),
}

/// The SQL [`generate()`] writes, each document to apply as one slice.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Documents {
    /// The policies, triggers, views and conflict tables of the roots with the
    /// functions they call, which a server and a client replica both read.
    pub roots: String,
    /// The requests `connetto-server` calls and their helpers. The server
    /// applies them after [`roots`](Self::roots), and a replica, which cannot
    /// run them, never reads them.
    pub server_only: String,
}

/// The findings on the roots `declarations` names in `database`, none when
/// [`generate()`] can write their documents.
///
/// # Errors
///
/// Returns [`Error::Lookup`] when the read does not resolve one of its own
/// objects.
pub fn check(
    database: &PgDieselDatabase,
    declarations: &Declarations,
) -> Result<Vec<Finding>, Error> {
    Ok(read(database, declarations)?.1)
}

/// The roots `declarations` names, and every finding on them.
fn read(
    database: &PgDieselDatabase,
    declarations: &Declarations,
) -> Result<(model::Model, Vec<Finding>), Error> {
    let (model, mut findings) = model::read(database, declarations)?;
    findings.extend(sql::long_names(&model.roots));
    findings.extend(sql::repeated_conflict_columns(&model.roots));
    findings.extend(sql::claims::names(&model));
    let mut names: Vec<&str> = declarations
        .roots
        .iter()
        .map(|root| root.table.as_str())
        .collect();
    names.sort_unstable();
    for same in names.chunk_by(|left, right| left == right) {
        if same.len() > 1 {
            findings.push(Finding::SameName {
                name: same[0].to_owned(),
            });
        }
    }
    Ok((model, findings))
}

/// The documents versioning the roots `declarations` names in `database`, to
/// apply after the slices that create their tables.
///
/// For each root `r` [`Documents::roots`] holds `readable_r()` and
/// `writable_r()`, the keys the caller reads and writes. An application linting
/// the documents takes what they hold from [`LintFacts`].
///
/// [`Documents::server_only`] holds the requests, which `connetto-server` calls
/// through `connetto_fork`, `connetto_refresh`, `connetto_submit`,
/// `connetto_accept`, `connetto_dismiss`, `connetto_withdraw` and
/// `connetto_publish`. They take the root's table by its unqualified name.
/// `connetto_publication` lists what a publication would freeze.
///
/// [`Documents::roots`] also fills `claimable_tables` with every table callers
/// write whose rows belong to an ownable or a fork, under a root or not, and
/// with the conflict tables it creates. The tables of
/// [`Declarations::with_unowned`] stay out. Each of their columns of type
/// `authz.co_edited_text` goes to `co_edited_columns`, and a trigger on
/// `field_claims` refuses a claim on a field outside the claimed resource. A
/// trigger on each of those tables refuses with `55006` what callers write
/// under an ownable or a fork another editor holds, except in the columns of
/// that type.
///
/// # Errors
///
/// Returns [`Error::Findings`] with what [`check()`] reports, or
/// [`Error::Lookup`] when the read does not resolve one of its own objects.
pub fn generate(
    database: &PgDieselDatabase,
    declarations: &Declarations,
) -> Result<Documents, Error> {
    Ok(sql::write(&checked(database, declarations)?))
}

/// The roots `declarations` names, once they pass [`check()`].
fn checked(
    database: &PgDieselDatabase,
    declarations: &Declarations,
) -> Result<model::Model, Error> {
    let (model, findings) = read(database, declarations)?;
    if findings.is_empty() {
        Ok(model)
    } else {
        Err(Error::Findings(findings))
    }
}
