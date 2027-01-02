//! The roots of a schema and the tables copied with them, read from its keys.

use std::{
    collections::{BTreeMap, BTreeSet, HashMap, HashSet},
    ops::ControlFlow,
};

use pg_diesel::PgDieselDatabase;
use sql_traits::{
    errors::LookupError, prelude::*, structs::ConstraintDeferral, traits::TableIndexLike,
    utils::scalar_family::ScalarFamily,
};
use sqlparser::ast::{Expr, Ident, ReferentialAction, visit_expressions_mut};

use crate::{Declarations, Finding};

mod claimable;
mod keyed_checks;

pub(crate) use claimable::{CO_EDITED_TEXT, Changed, Claimable, ROW, Writes};

/// The roles requests reach application tables as.
pub(crate) const CALLERS: [&str; 4] = ["authenticated", "anon", "bot_installation", "delegated"];

/// The columns naming a row's organization, which the core's audit functions
/// read by these names.
pub(crate) const ORGANIZATION: [&str; 2] = ["organization_namespace_id", "organization_id"];

/// A schema and a table name.
pub(crate) type Name = (String, String);

/// How the `=` of a type compares its values.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Equality {
    /// By an operator outside `pg_catalog`.
    Own,
    /// To the last bit of a `real` or `double precision`.
    Float,
    Exact,
}

#[derive(Debug, Clone)]
pub(crate) struct Column {
    pub(crate) name: String,
    pub(crate) data_type: String,
    pub(crate) collation: Option<String>,
    pub(crate) nullable: bool,
    pub(crate) generated: bool,
    /// Whether its values hold fields of their own.
    pub(crate) composite: bool,
    equality: Equality,
    /// What follows a value to compare it as it is written, where its `=`
    /// holds two spellings for one value or is outside `pg_catalog`.
    as_written: String,
    /// The literal a constant generated column holds.
    constant: Option<String>,
    /// The checks reading this column alone that every stored value passes,
    /// its own and those a foreign key holds it to.
    checks: Vec<Expr>,
}

impl Column {
    /// Whether the column holds `real` or `double precision` values.
    pub(crate) fn is_float(&self) -> bool {
        self.equality == Equality::Float
    }

    /// The column's checks on a copy of its value named `name`.
    pub(crate) fn checks_on(&self, name: &str) -> impl Iterator<Item = Expr> {
        self.checks
            .iter()
            .map(move |check| renamed(check, &|_| name.to_owned()))
    }
}

/// A unique constraint or index that rows of different primary keys can
/// violate.
#[derive(Debug, Clone)]
pub(crate) struct UniqueKey {
    pub(crate) parts: Vec<Expr>,
    pub(crate) predicate: Option<Expr>,
    pub(crate) nulls_distinct: bool,
}

impl UniqueKey {
    /// The key of `index`, unless it holds every column of `primary_key`.
    fn read<I: TableIndexLike<DB = PgDieselDatabase>>(
        index: &I,
        primary_key: &[String],
        database: &PgDieselDatabase,
    ) -> Result<Option<Self>, LookupError> {
        let parts: Vec<Expr> = index
            .keys(database)?
            .map(|key| key.expression().clone())
            .collect();
        let held = |column: &String| {
            parts
                .iter()
                .any(|part| matches!(part, Expr::Identifier(name) if name.value == *column))
        };
        Ok((!primary_key.iter().all(held)).then(|| Self {
            predicate: index.predicate().cloned(),
            nulls_distinct: index.nulls_distinct(),
            parts,
        }))
    }
}

/// `expression` with each column it reads replaced by what `name` writes.
pub(crate) fn renamed(expression: &Expr, name: &dyn Fn(&str) -> String) -> Expr {
    // The name is already quoted where it needs to be.
    with_columns(expression, &|column| Ident::new(name(column)))
}

/// `expression` with each column it reads replaced by the one `column` gives.
fn with_columns(expression: &Expr, column: &dyn Fn(&str) -> Ident) -> Expr {
    let mut expression = expression.clone();
    let _: ControlFlow<()> = visit_expressions_mut(&mut expression, |expression| {
        if let Expr::Identifier(read) = expression {
            *read = column(&read.value);
        }
        ControlFlow::Continue(())
    });
    expression
}

#[derive(Debug, Clone)]
pub(crate) struct ForeignKey {
    pub(crate) name: String,
    pub(crate) target: Name,
    /// The host columns beside the columns they reference.
    pub(crate) pairs: Vec<(String, String)>,
    /// The host columns sharing with the column they reference a type whose
    /// `=` is outside `pg_catalog`.
    own_equality: BTreeSet<String>,
    immediate: bool,
    /// Whether a deleted target deletes or changes the referencing row.
    changes_on_delete: bool,
    /// Whether a deleted target deletes the referencing row.
    cascades: bool,
}

impl ForeignKey {
    /// The host column referencing `target`.
    pub(crate) fn host_of(&self, target: &str) -> Option<&str> {
        self.pairs
            .iter()
            .find(|(_, referenced)| referenced == target)
            .map(|(host, _)| host.as_str())
    }

    /// The host columns referencing each of `targets`, when all are referenced.
    fn hosts_of(&self, targets: &[String]) -> Option<Vec<String>> {
        targets
            .iter()
            .map(|target| self.host_of(target).map(str::to_owned))
            .collect()
    }

    /// Whether the referenced row belongs to the root of the referencing one,
    /// whose root key is `root_key`, given the root key of the target.
    fn stays_in_root(&self, root_key: &[String; 2], target_root_key: &[String; 2]) -> bool {
        target_root_key
            .iter()
            .zip(root_key)
            .all(|(referenced, host)| self.host_of(referenced) == Some(host))
    }

    fn has_host(&self, column: &str) -> bool {
        self.pairs.iter().any(|(host, _)| host == column)
    }
}

/// The callers holding each privilege on a table.
#[derive(Debug, Clone, Default)]
pub(crate) struct Callers {
    pub(crate) select: Vec<&'static str>,
    pub(crate) insert: Vec<&'static str>,
    pub(crate) update: Vec<&'static str>,
    pub(crate) delete: Vec<&'static str>,
}

#[derive(Debug, Clone)]
struct Table {
    name: Name,
    columns: Vec<Column>,
    /// The columns holding a `UUID`, as itself or through a domain.
    uuids: BTreeSet<String>,
    primary_key: Vec<String>,
    foreign_keys: Vec<ForeignKey>,
    unique_keys: Vec<UniqueKey>,
    /// The columns of each check constraint reading several.
    shared_checks: Vec<Vec<String>>,
    callers: Callers,
    /// Tables a caller agent can name through a column it inserts or updates.
    insert_targets: BTreeSet<String>,
    update_targets: BTreeSet<String>,
    /// The columns a caller updates.
    updatable: BTreeSet<String>,
}

impl Table {
    fn column(&self, name: &str) -> Option<&Column> {
        self.columns.iter().find(|column| column.name == name)
    }

    /// The literal `column` holds in every row, without its cast.
    fn constant(&self, column: &str) -> Option<&str> {
        let constant = self.column(column)?.constant.as_deref()?;
        constant.strip_prefix('\'')?.split('\'').next()
    }
}

/// How a copied table relates to its root.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) enum Role {
    /// The root itself.
    Root,
    /// Its primary key starts with the root key, and it holds the root's kind.
    Owned,
    /// Its whole primary key is the root key, and it holds no kind.
    Extension,
    /// Its rows belong to the root and to other owners.
    Shared,
}

/// The logical key of a row that callers mint.
#[derive(Debug, Clone)]
pub(crate) struct LogicalKey {
    pub(crate) namespace: String,
    pub(crate) id: String,
}

/// A read-carrying reference held by a copied table.
#[derive(Debug, Clone)]
pub(crate) struct Carried {
    pub(crate) root: Name,
    pub(crate) columns: [String; 2],
    pub(crate) nullable: bool,
}

/// A foreign key onto a revision of a declared root, which publication moves
/// to the newest one.
#[derive(Debug, Clone)]
pub(crate) struct Pinned {
    pub(crate) root: Name,
    pub(crate) columns: [String; 2],
}

/// A foreign key onto a row inside a revision, which has to be there in the
/// newest revision for publication to move the reference.
#[derive(Debug, Clone)]
pub(crate) struct Inside {
    pub(crate) target: Name,
    /// The host columns naming the revision, which publication changes.
    pub(crate) revision: [String; 2],
    /// The host columns beside the columns they reference.
    pub(crate) pairs: Vec<(String, String)>,
    /// The host columns [`ForeignKey::own_equality`] holds.
    pub(crate) own_equality: BTreeSet<String>,
}

/// A foreign key whose row keeps the row it references from being merged away.
#[derive(Debug, Clone)]
pub(crate) struct Follows {
    pub(crate) target: Name,
    /// The host columns beside the columns they reference.
    pub(crate) pairs: Vec<(String, String)>,
    /// The host columns [`ForeignKey::own_equality`] holds.
    pub(crate) own_equality: BTreeSet<String>,
}

/// A table copied with its root, the root included.
#[derive(Debug, Clone)]
pub(crate) struct Member {
    pub(crate) name: Name,
    pub(crate) role: Role,
    pub(crate) columns: Vec<Column>,
    /// The columns holding the root key.
    pub(crate) root_key: [String; 2],
    /// The column holding the root's kind, absent on extensions.
    pub(crate) kind: Option<String>,
    /// The primary key columns after the root key.
    pub(crate) rest: Vec<String>,
    pub(crate) logical: Option<LogicalKey>,
    /// The columns following the archive state of the root's own resource.
    pub(crate) own_archive: BTreeSet<String>,
    /// Every column following an archive state.
    pub(crate) archive: BTreeSet<String>,
    /// The columns a review compares.
    pub(crate) data: Vec<Column>,
    /// The data columns of each reference or check holding several, those
    /// sharing a column together.
    together: Vec<Vec<String>>,
    /// The data columns that repeat a value of the row a reference beside them
    /// names, which change with that row.
    following: BTreeSet<String>,
    /// The columns following the archive state of another row, each beside a
    /// data column of the reference to that row.
    pub(crate) referenced_archive: Vec<(String, String)>,
    pub(crate) carried: Vec<Carried>,
    pub(crate) pinned: Vec<Pinned>,
    pub(crate) inside: Vec<Inside>,
    pub(crate) callers: Callers,
    pub(crate) insert_targets: BTreeSet<String>,
    pub(crate) update_targets: BTreeSet<String>,
    /// The columns a caller updates.
    pub(crate) updatable: BTreeSet<String>,
    /// The foreign keys onto rows of the same root in other copied tables, the
    /// root aside.
    pub(crate) follows: Vec<Follows>,
    /// The foreign keys onto rows of the same root in the table itself.
    pub(crate) within: Vec<Follows>,
    /// The keys two rows of one root can hold one value of.
    pub(crate) unique_keys: Vec<UniqueKey>,
}

impl Member {
    /// Whether the `=` of the column's type is outside `pg_catalog`.
    pub(crate) fn own_equality(&self, column: &str) -> bool {
        self.columns
            .iter()
            .any(|held| held.name == column && held.equality == Equality::Own)
    }

    /// `value` of `column` as the generated comparisons take it, in an array
    /// when only the array's own `=` finds the one of its type.
    pub(crate) fn comparable(&self, column: &str, value: String) -> String {
        if self.own_equality(column) {
            format!("ARRAY[{value}]")
        } else {
            value
        }
    }

    /// The data columns a merge takes from the same side as `column`, itself
    /// among them.
    pub(crate) fn taken_with<'member>(&'member self, column: &'member str) -> Vec<&'member str> {
        self.together
            .iter()
            .find(|columns| columns.iter().any(|held| held == column))
            .map_or_else(
                || vec![column],
                |columns| columns.iter().map(String::as_str).collect(),
            )
    }

    /// The columns among [`Member::taken_with`] whose values say whether a side
    /// changed them.
    pub(crate) fn deciding<'member>(&'member self, column: &'member str) -> Vec<&'member str> {
        let together = self.taken_with(column);
        let deciding: Vec<&str> = together
            .iter()
            .copied()
            .filter(|column| !self.following.contains(*column))
            .collect();
        if deciding.is_empty() {
            together
        } else {
            deciding
        }
    }

    /// Whether callers move the references by updating them, rather than by
    /// writing the row again under another key.
    pub(crate) fn moves_by_update(&self) -> bool {
        self.pinned
            .iter()
            .flat_map(|pinned| &pinned.columns)
            .all(|column| self.updatable.contains(column) && !self.rest.contains(column))
    }
}

/// A root with the tables copied with it, in an order that satisfies their
/// foreign keys, the root among them.
#[derive(Debug, Clone)]
pub(crate) struct RootModel {
    pub(crate) name: Name,
    pub(crate) kind: String,
    pub(crate) live: [String; 2],
    pub(crate) freeze_check: Option<Name>,
    pub(crate) members: Vec<Member>,
}

impl RootModel {
    pub(crate) fn root(&self) -> &Member {
        self.members
            .iter()
            .find(|member| member.role == Role::Root)
            .expect("a root is copied with itself")
    }

    /// The data columns of `member` its own row decides.
    pub(crate) fn own_data<'root>(
        &'root self,
        member: &'root Member,
    ) -> impl Iterator<Item = &'root Column> {
        member
            .data
            .iter()
            .filter(|column| !self.repeats(member, &column.name))
    }

    /// Whether `column` of `member` repeats a data column of the row a foreign
    /// key names by its whole primary key, so that this row decides its value.
    fn repeats(&self, member: &Member, column: &str) -> bool {
        member.follows.iter().any(|follows| {
            let names = |column: &String| follows.pairs.iter().any(|(_, target)| target == column);
            self.members
                .iter()
                .filter(|other| other.name == follows.target && other.rest.iter().all(names))
                .any(|target| {
                    follows.pairs.iter().any(|(host, named)| {
                        host == column && target.data.iter().any(|held| held.name == *named)
                    })
                })
        })
    }
}

fn shown((schema, table): &Name) -> String {
    format!("{schema}.{table}")
}

/// Whether the `=` of a type is outside `pg_catalog`, where a function whose
/// `search_path` is `pg_catalog` compares a cast of its values instead.
/// `pg_catalog` compares arrays by the `=` of their elements.
fn own_equality<Type: DataTypeLike>(data_type: &Type, database: &Type::DB) -> bool {
    let compared = data_type.base_type(database).unwrap_or(data_type);
    compared.array_element(database).is_none() && compared.hashes_equality(database).is_none()
}

/// How a type compares, a domain as the type it is over.
fn equality<Type: DataTypeLike>(data_type: &Type, database: &Type::DB) -> Equality {
    let stored = data_type.base_type(database).unwrap_or(data_type);
    if own_equality(data_type, database) {
        Equality::Own
    } else if stored.scalar_family(database) == Some(ScalarFamily::Float) {
        Equality::Float
    } else {
        Equality::Exact
    }
}

/// Whether a collation holds two different texts for one.
fn equates_texts(collation: &ColumnCollation<'_>) -> bool {
    matches!(collation, ColumnCollation::Named(named) if named.postgres_deterministic() != Some(true))
}

/// Whether the `=` of a type under `collation` may hold two spellings for one
/// value, that of an element or a field included.
fn equates_spellings<Type: DataTypeLike>(
    data_type: &Type,
    collation: &ColumnCollation<'_>,
    database: &Type::DB,
) -> bool {
    let stored = data_type.base_type(database).unwrap_or(data_type);
    if let Some(element) = stored.array_element(database) {
        return equates_spellings(element, collation, database);
    }
    if let Some(mut fields) = stored.structured_fields(database) {
        return fields
            .any(|field| equates_spellings(field.data_type(), field.collation(), database));
    }
    own_equality(stored, database) || stored.is_textual(database) && equates_texts(collation)
}

/// See [`Column::as_written`].
fn as_written<Type: DataTypeLike>(
    data_type: &Type,
    collation: &ColumnCollation<'_>,
    database: &Type::DB,
) -> String {
    if !equates_spellings(data_type, collation, database) {
        return String::new();
    }
    let stored = data_type.base_type(database).unwrap_or(data_type);
    let cast = if stored.array_element(database).is_some() {
        "::TEXT[]"
    } else if own_equality(stored, database) || stored.structure_kind(database).is_some() {
        "::TEXT"
    } else {
        ""
    };
    // A cast to text keeps the collation of its column.
    let collate = if equates_texts(collation) {
        " COLLATE \"C\""
    } else {
        ""
    };
    format!("{cast}{collate}")
}

/// Whether a type is `UUID` or a domain over it.
fn is_uuid<Type: DataTypeLike>(data_type: &Type, database: &Type::DB) -> bool {
    let held = data_type.base_type(database).unwrap_or(data_type);
    held.normalized_name(database) == "UUID"
}

/// The foreign keys `table` holds.
/// The keys of a table that two of its rows can hold one value of.
fn unique_keys(
    table: &<PgDieselDatabase as DatabaseLike>::Table,
    primary_key: &[String],
    database: &PgDieselDatabase,
) -> Result<Vec<UniqueKey>, LookupError> {
    let mut keys = Vec::new();
    for index in table.unique_indices(database)? {
        keys.extend(UniqueKey::read(index, primary_key, database)?);
    }
    for index in table.indices(database)?.filter(|index| index.is_unique()) {
        keys.extend(UniqueKey::read(index, primary_key, database)?);
    }
    Ok(keys)
}

fn foreign_keys(
    table: &<PgDieselDatabase as DatabaseLike>::Table,
    database: &PgDieselDatabase,
) -> Result<Vec<ForeignKey>, LookupError> {
    let mut foreign_keys = Vec::new();
    for key in table.foreign_keys(database)? {
        let target = key.referenced_table(database)?;
        let own_equality = key
            .host_columns(database)?
            .zip(key.referenced_columns(database)?)
            .filter(|(host, referenced)| {
                let host = host.data_type(database);
                own_equality(host, database)
                    && host.name(database) == referenced.data_type(database).name(database)
            })
            .map(|(host, _)| host.stored_column_name().into_owned())
            .collect();
        foreign_keys.push(ForeignKey {
            own_equality,
            name: key
                .constraint_name(database)?
                .map_or_else(String::new, std::borrow::Cow::into_owned),
            target: (
                target
                    .stored_table_schema()
                    .map_or_else(|| "public".to_owned(), std::borrow::Cow::into_owned),
                target.stored_table_name().into_owned(),
            ),
            pairs: key
                .host_columns(database)?
                .zip(key.referenced_columns(database)?)
                .map(|(host, referenced)| {
                    (
                        host.stored_column_name().into_owned(),
                        referenced.stored_column_name().into_owned(),
                    )
                })
                .collect(),
            immediate: key.deferral(database) == ConstraintDeferral::NotDeferrable,
            changes_on_delete: !matches!(
                key.on_delete(database),
                ReferentialAction::Restrict | ReferentialAction::NoAction
            ),
            cascades: matches!(key.on_delete(database), ReferentialAction::Cascade),
        });
    }
    Ok(foreign_keys)
}

/// The columns of each check constraint of `table` reading several.
fn shared_checks(
    table: &<PgDieselDatabase as DatabaseLike>::Table,
    database: &PgDieselDatabase,
) -> Result<Vec<Vec<String>>, LookupError> {
    let mut shared = Vec::new();
    for check in table.check_constraints(database)? {
        let read: Vec<String> = check
            .columns(database)?
            .map(|column| column.stored_column_name().into_owned())
            .collect();
        if read.len() > 1 {
            shared.push(read);
        }
    }
    Ok(shared)
}

/// Reads `column` of `table`.
fn read_column(
    table: &<PgDieselDatabase as DatabaseLike>::Table,
    column: &<PgDieselDatabase as DatabaseLike>::Column,
    database: &PgDieselDatabase,
) -> Result<Column, LookupError> {
    let data_type = column.data_type(database);
    let stored = data_type.base_type(database).unwrap_or(data_type);
    let collation = column.collation(database)?;
    let mut checks = keyed_checks::own_checks(column, database)?;
    keyed_checks::add_keyed_checks(table, column, &mut checks, database)?;
    Ok(Column {
        name: column.stored_column_name().into_owned(),
        data_type: data_type.spelled(database).to_string(),
        as_written: as_written(data_type, &collation, database),
        collation: match collation {
            ColumnCollation::Named(named) if named.name().name() != "default" => {
                Some(named.name().to_string())
            }
            _ => None,
        },
        composite: stored.structure_kind(database).is_some(),
        equality: equality(data_type, database),
        nullable: column.is_nullable(database)?,
        generated: column.generation_expression().is_some(),
        constant: column.generated_constant().map(ToString::to_string),
        checks,
    })
}

/// Reads every table of `database`.
fn tables(database: &PgDieselDatabase) -> Result<BTreeMap<Name, Table>, LookupError> {
    let mut tables = BTreeMap::new();
    for table in database.tables() {
        let name = (
            table
                .stored_table_schema()
                .map_or_else(|| "public".to_owned(), std::borrow::Cow::into_owned),
            table.stored_table_name().into_owned(),
        );
        let mut columns = Vec::new();
        let mut uuids = BTreeSet::new();
        for column in table.columns(database)? {
            if is_uuid(column.data_type(database), database) {
                uuids.insert(column.stored_column_name().into_owned());
            }
            columns.push(read_column(table, column, database)?);
        }
        let foreign_keys = foreign_keys(table, database)?;
        let mut callers = Callers::default();
        let mut insert_targets = BTreeSet::new();
        let mut update_targets = BTreeSet::new();
        let mut updatable = BTreeSet::new();
        for caller in CALLERS {
            let Some(role) = database.role(caller) else {
                continue;
            };
            let held = table.privileges(role, database)?;
            if held.select.on_any_column() {
                callers.select.push(caller);
            }
            if held.insert.on_any_column() {
                callers.insert.push(caller);
            }
            if held.update.on_any_column() {
                callers.update.push(caller);
            }
            if held.delete {
                callers.delete.push(caller);
            }
            for column in table.columns(database)? {
                if held.update.on_column(column) {
                    updatable.insert(column.stored_column_name().into_owned());
                }
            }
            if !matches!(caller, "bot_installation" | "delegated") {
                continue;
            }
            for (key, read) in table.foreign_keys(database)?.zip(&foreign_keys) {
                if read.target == name {
                    continue;
                }
                for column in key.host_columns(database)? {
                    if held.insert.on_column(column) {
                        insert_targets.insert(read.target.1.clone());
                    }
                    if held.update.on_column(column) {
                        update_targets.insert(read.target.1.clone());
                    }
                }
            }
        }
        let primary_key: Vec<String> = table
            .primary_key_columns(database)?
            .map(|column| column.stored_column_name().into_owned())
            .collect();
        let unique_keys = unique_keys(table, &primary_key, database)?;
        let shared_checks = shared_checks(table, database)?;
        tables.insert(
            name.clone(),
            Table {
                name,
                columns,
                uuids,
                primary_key,
                foreign_keys,
                unique_keys,
                shared_checks,
                callers,
                insert_targets,
                update_targets,
                updatable,
            },
        );
    }
    Ok(tables)
}

fn resources() -> Name {
    ("public".to_owned(), "resources".to_owned())
}

/// Every column that follows `resources.archived` through a chain of foreign
/// keys.
fn archive_columns(tables: &BTreeMap<Name, Table>) -> HashSet<(Name, String)> {
    let mut found = HashSet::from([(resources(), "archived".to_owned())]);
    loop {
        let before = found.len();
        for table in tables.values() {
            for key in &table.foreign_keys {
                for (host, referenced) in &key.pairs {
                    if found.contains(&(key.target.clone(), referenced.clone())) {
                        found.insert((table.name.clone(), host.clone()));
                    }
                }
            }
        }
        if found.len() == before {
            return found;
        }
    }
}

/// The keys of a root table every member is read against.
struct RootKeys {
    name: Name,
    key: [String; 2],
    kind: String,
    live: [String; 2],
    freeze_check: Option<Name>,
}

/// The two columns of `columns` when there are exactly two.
fn pair(columns: &[String]) -> Option<[String; 2]> {
    <[String; 2]>::try_from(columns.to_vec()).ok()
}

/// The foreign key of `table` onto the key and kind of a resource.
fn resource_key(table: &Table) -> Option<&ForeignKey> {
    table.foreign_keys.iter().find(|key| {
        key.target == resources()
            && ["namespace_id", "id", "kind", "organization_id"]
                .iter()
                .all(|column| key.host_of(column).is_some())
    })
}

fn root_keys(
    database: &PgDieselDatabase,
    tables: &BTreeMap<Name, Table>,
    declarations: &Declarations,
    findings: &mut Vec<Finding>,
) -> Result<Vec<RootKeys>, LookupError> {
    let mut roots = Vec::new();
    for declared in &declarations.roots {
        let name = (declared.schema.clone(), declared.table.clone());
        let Some(table) = tables.get(&name) else {
            findings.push(Finding::MissingRoot { root: shown(&name) });
            continue;
        };
        if let Some((schema, function)) = &declared.freeze_check
            && database
                .function_by_stored_identity(Some(schema), function)?
                .is_none()
        {
            findings.push(Finding::MissingFreezeCheck {
                root: shown(&name),
                function: format!("{schema}.{function}"),
            });
        }
        let mut lacks = |missing| {
            findings.push(Finding::IncompleteRoot {
                root: shown(&name),
                missing,
            });
        };
        let Some(key) = pair(&table.primary_key) else {
            lacks("a primary key of one namespace and one id");
            continue;
        };
        let Some(resource) = resource_key(table).filter(|resource| {
            resource.host_of("namespace_id") == Some(&key[0])
                && resource.host_of("id") == Some(&key[1])
        }) else {
            lacks("a foreign key onto the organization, key and kind of its resource");
            continue;
        };
        let kind = resource.host_of("kind").expect("checked above").to_owned();
        let live = table.foreign_keys.iter().find_map(|candidate| {
            let constant = candidate.host_of(&kind)?;
            if candidate.target != name
                || table.constant(constant) != Some("ownable")
                || candidate.pairs.len() != 5
                || ORGANIZATION
                    .iter()
                    .any(|column| candidate.host_of(column) != Some(column))
            {
                return None;
            }
            pair(&candidate.hosts_of(&key)?)
        });
        let Some(live) = live else {
            lacks(
                "a foreign key onto the key, kind and organization of its live row through a constant `ownable` kind",
            );
            continue;
        };
        roots.push(RootKeys {
            name,
            key,
            kind,
            live,
            freeze_check: declared.freeze_check.clone(),
        });
    }
    Ok(roots)
}

/// How `table` belongs to `root`, with its root key and kind columns.
fn membership(
    table: &Table,
    root: &RootKeys,
    findings: &mut Vec<Finding>,
) -> Option<(Role, [String; 2], Option<String>)> {
    if table.name == root.name {
        return Some((Role::Root, root.key.clone(), Some(root.kind.clone())));
    }
    let mut owners = Vec::new();
    let mut prefix = None;
    for key in &table.foreign_keys {
        if key.target != root.name {
            continue;
        }
        let Some(hosts) = key.hosts_of(&root.key) else {
            continue;
        };
        let starts = table.primary_key.starts_with(&hosts);
        if starts {
            prefix = pair(&hosts);
        }
        if let Some(kind) = key.host_of(&root.kind) {
            if table.column(kind).is_some_and(|column| column.generated) {
                if starts {
                    // Rows under one fixed kind, such as a fork's conflicts, are never copied.
                    return None;
                }
            } else if starts {
                owners.push((key.name.clone(), kind.to_owned()));
            } else {
                findings.push(Finding::KeyWithoutRoot {
                    table: shown(&table.name),
                    foreign_key: key.name.clone(),
                });
            }
        }
    }
    let root_key = prefix?;
    if owners.len() > 1 {
        findings.push(Finding::SeveralOwners {
            table: shown(&table.name),
            foreign_keys: owners.into_iter().map(|(name, _)| name).collect(),
        });
        return None;
    }
    match owners.pop() {
        Some((_, kind)) => Some((Role::Owned, root_key, Some(kind))),
        None if table.primary_key.len() == 2 => Some((Role::Extension, root_key, None)),
        None => {
            findings.push(Finding::OwnershipWithoutKind {
                table: shown(&table.name),
                root: shown(&root.name),
            });
            None
        }
    }
}

/// The table whose whole primary key is the target of `table`'s.
fn supertypes<'tables>(
    table: &'tables Table,
    tables: &'tables BTreeMap<Name, Table>,
) -> impl Iterator<Item = &'tables Table> {
    table.foreign_keys.iter().filter_map(|key| {
        let target = tables.get(&key.target)?;
        (target.name != table.name
            && key.hosts_of(&target.primary_key).as_ref() == Some(&table.primary_key))
        .then_some(target)
    })
}

/// The owner key and kind columns of a table holding rows of several owners.
fn shared_key(table: &Table) -> Option<([String; 2], String)> {
    let resource = resource_key(table)?;
    let owner = resource.hosts_of(&["namespace_id".to_owned(), "id".to_owned()])?;
    if !table.primary_key.starts_with(&owner) {
        return None;
    }
    Some((pair(&owner)?, resource.host_of("kind")?.to_owned()))
}

/// The primary key columns naming the owner of a row.
fn owner_key(table: &Table) -> &[String] {
    &table.primary_key[..table.primary_key.len().min(2)]
}

/// Whether the resource `owner` names has one fixed kind, so that no copy
/// holds rows of `table`.
fn of_fixed_kind(table: &Table, owner: &[String]) -> bool {
    resource_keys_of(table, owner).any(|key| {
        key.host_of("kind")
            .and_then(|kind| table.column(kind))
            .is_some_and(|kind| kind.generated)
    })
}

/// The foreign keys of `table` onto the resource its columns `owner` name.
fn resource_keys_of<'table>(
    table: &'table Table,
    owner: &'table [String],
) -> impl Iterator<Item = &'table ForeignKey> {
    table.foreign_keys.iter().filter(move |key| {
        key.target == resources()
            && key
                .hosts_of(&["namespace_id".to_owned(), "id".to_owned()])
                .is_some_and(|hosts| hosts == owner)
    })
}

/// The tables whose rows belong to a row of a shared table of `kept`, directly
/// or through one another, with a finding for each that follows its owner
/// without starting its primary key with the owner key.
fn under_shared<'tables>(
    kept: &BTreeMap<Name, (Role, [String; 2], Option<String>)>,
    tables: &'tables BTreeMap<Name, Table>,
    findings: &mut Vec<Finding>,
) -> BTreeSet<&'tables Name> {
    let mut found: BTreeSet<&Name> = BTreeSet::new();
    // The columns holding the owner key of a shared row or of a row under one.
    let owner_hosts = |key: &ForeignKey, found: &BTreeSet<&Name>| {
        let shared = found.contains(&key.target)
            || kept
                .get(&key.target)
                .is_some_and(|(role, ..)| *role == Role::Shared);
        shared
            .then(|| key.hosts_of(owner_key(&tables[&key.target])))
            .flatten()
    };
    loop {
        let before = found.len();
        for (name, table) in tables {
            let owner = owner_key(table);
            if !kept.contains_key(name)
                && !of_fixed_kind(table, owner)
                && table
                    .foreign_keys
                    .iter()
                    .any(|key| owner_hosts(key, &found).is_some_and(|hosts| hosts == owner))
            {
                found.insert(name);
            }
        }
        if found.len() == before {
            break;
        }
    }
    // A key holding the owner key onto any other table names the table's own owner.
    loop {
        let owned_elsewhere: Vec<&Name> = found
            .iter()
            .copied()
            .filter(|name| {
                let table = &tables[*name];
                table.foreign_keys.iter().any(|key| {
                    owner_key(table).iter().all(|column| key.has_host(column))
                        && key.target != resources()
                        && !found.contains(&key.target)
                        && kept
                            .get(&key.target)
                            .is_none_or(|(role, ..)| *role == Role::Root)
                })
            })
            .collect();
        if owned_elsewhere.is_empty() {
            break;
        }
        for name in owned_elsewhere {
            found.remove(name);
        }
    }
    for (name, table) in tables {
        if kept.contains_key(name) || found.contains(name) {
            continue;
        }
        for key in &table.foreign_keys {
            if let Some(owner) = owner_hosts(key, &found)
                && owner != owner_key(table)
                && resource_keys_of(table, &owner).next().is_some()
                && !of_fixed_kind(table, &owner)
            {
                findings.push(Finding::SharedWithoutOwnerKey {
                    table: shown(name),
                    foreign_key: key.name.clone(),
                });
            }
        }
    }
    found
}

/// What the generator writes.
pub(crate) struct Model {
    pub(crate) roots: Vec<RootModel>,
    pub(crate) claimable: Vec<Claimable>,
}

/// Reads the roots `declarations` names and the tables edit claims cover, with
/// what keeps the generator from writing them.
pub(crate) fn read(
    database: &PgDieselDatabase,
    declarations: &Declarations,
) -> Result<(Model, Vec<Finding>), LookupError> {
    let tables = tables(database)?;
    let archive = archive_columns(&tables);
    let mut findings = Vec::new();
    let roots = root_keys(database, &tables, declarations, &mut findings)?;
    let carried = carried_references(&tables, &roots, declarations, &mut findings);

    let mut shared_by: HashMap<Name, Name> = HashMap::new();
    let mut models = Vec::new();
    for root in &roots {
        let mut kept: BTreeMap<Name, (Role, [String; 2], Option<String>)> = BTreeMap::new();
        for table in tables.values() {
            if let Some(found) = membership(table, root, &mut findings) {
                kept.insert(table.name.clone(), found);
            }
        }
        let owned: Vec<Name> = kept
            .iter()
            .filter(|(_, (role, ..))| *role == Role::Owned)
            .map(|(name, _)| name.clone())
            .collect();
        let mut share = |table: &Table, kept: &mut BTreeMap<_, _>, findings: &mut Vec<Finding>| {
            let Some((root_key, kind)) = shared_key(table) else {
                findings.push(Finding::SharedWithoutKind {
                    table: shown(&table.name),
                });
                return;
            };
            if shared_by
                .insert(table.name.clone(), root.name.clone())
                .is_some_and(|other| other != root.name)
            {
                findings.push(Finding::SharedBetweenRoots {
                    table: shown(&table.name),
                });
            }
            kept.insert(table.name.clone(), (Role::Shared, root_key, Some(kind)));
        };
        for name in owned {
            for supertype in supertypes(&tables[&name], &tables) {
                if !kept.contains_key(&supertype.name) {
                    share(supertype, &mut kept, &mut findings);
                }
            }
        }
        for name in under_shared(&kept, &tables, &mut findings) {
            share(&tables[name], &mut kept, &mut findings);
        }
        for name in kept.keys() {
            if ORGANIZATION
                .iter()
                .any(|column| tables[name].column(column).is_none())
            {
                findings.push(Finding::WithoutOrganization { table: shown(name) });
            }
        }
        findings.extend(delete_actions(&kept, &tables));
        let order = copy_order(&kept, &tables, &mut findings);
        findings.extend(unordered_delete_actions(&order, &tables));
        let members = order
            .into_iter()
            .map(|name| {
                let (role, root_key, kind) = kept[&name].clone();
                member(
                    &tables[&name],
                    role,
                    root_key,
                    kind,
                    root,
                    &kept,
                    &archive,
                    &carried,
                    pinned(&tables[&name], &roots),
                )
            })
            .collect::<Vec<_>>();
        findings.extend(moved_targets(&members, &tables));
        let mut model = RootModel {
            name: root.name.clone(),
            kind: root.kind.clone(),
            live: root.live.clone(),
            freeze_check: root.freeze_check.clone(),
            members,
        };
        take_checked_together(&mut model, &tables);
        models.push(model);
    }
    name_rows_inside(&mut models, &tables);
    findings.extend(unowned_references(&models, &carried));
    let copied = models
        .iter()
        .flat_map(|root| &root.members)
        .map(|member| &member.name)
        .collect();
    let claimable = claimable::read(&tables, &declarations.unowned, &copied, &mut findings);
    Ok((
        Model {
            roots: models,
            claimable,
        },
        findings,
    ))
}

/// A finding for each foreign key that deletes or changes a row with a row of
/// the same table or of one copied later, which a merge deleting in reverse
/// order would not see coming.
fn unordered_delete_actions(order: &[Name], tables: &BTreeMap<Name, Table>) -> Vec<Finding> {
    let mut findings = Vec::new();
    for (position, name) in order.iter().enumerate() {
        for key in &tables[name].foreign_keys {
            if key.changes_on_delete && order[position..].contains(&key.target) {
                findings.push(Finding::DeleteActionWithinTable {
                    table: shown(name),
                    foreign_key: key.name.clone(),
                });
            }
        }
    }
    findings
}

/// A finding for each foreign key that leaves the rows copied with a root and
/// deletes or changes the referencing row with its target. A key stays among
/// them when it holds the row's root key as the root key of its target.
fn delete_actions(
    kept: &BTreeMap<Name, (Role, [String; 2], Option<String>)>,
    tables: &BTreeMap<Name, Table>,
) -> Vec<Finding> {
    let resource = resources();
    let resource_root_key = ["namespace_id".to_owned(), "id".to_owned()];
    let mut findings = Vec::new();
    for (name, (role, root_key, _)) in kept {
        if *role == Role::Root {
            continue;
        }
        for key in &tables[name].foreign_keys {
            let target_root_key = if key.target == resource {
                Some(&resource_root_key)
            } else {
                kept.get(&key.target).map(|(_, root_key, _)| root_key)
            };
            let stays = target_root_key.is_some_and(|target| key.stays_in_root(root_key, target));
            if key.changes_on_delete && !stays {
                findings.push(Finding::DeleteActionLeavingRoot {
                    table: shown(name),
                    foreign_key: key.name.clone(),
                });
            }
        }
    }
    findings
}

/// The foreign keys of `table` onto a revision of one of `roots`.
fn pinned(table: &Table, roots: &[RootKeys]) -> Vec<Pinned> {
    table
        .foreign_keys
        .iter()
        .filter_map(|key| {
            let root = roots.iter().find(|root| root.name == key.target)?;
            let kind = key.host_of(&root.kind)?;
            if table.constant(kind) != Some("revision") {
                return None;
            }
            Some(Pinned {
                root: root.name.clone(),
                columns: pair(&key.hosts_of(&root.key)?)?,
            })
        })
        .collect()
}

/// The columns of each member naming a revision publication moves, its own
/// references and those a foreign key within the root repeats from another
/// member.
fn moved_columns<'root>(
    root: &'root RootModel,
    tables: &'root BTreeMap<Name, Table>,
) -> Vec<(&'root Member, [String; 2])> {
    let mut found: Vec<(&Member, [String; 2])> = root
        .members
        .iter()
        .flat_map(|member| {
            member
                .pinned
                .iter()
                .map(move |pinned| (member, pinned.columns.clone()))
        })
        .collect();
    let mut position = 0;
    while let Some((named, columns)) = found.get(position).cloned() {
        for member in &root.members {
            for key in tables[&member.name].foreign_keys.iter().filter(|key| {
                key.target == named.name && key.stays_in_root(&member.root_key, &named.root_key)
            }) {
                if let Some(repeated) = key.hosts_of(&columns).as_deref().and_then(pair)
                    && !found
                        .iter()
                        .any(|(other, known)| other.name == member.name && *known == repeated)
                {
                    found.push((member, repeated));
                }
            }
        }
        position += 1;
    }
    found
}

/// Records the foreign keys of every member onto a row inside a revision
/// publication moves.
fn name_rows_inside(models: &mut [RootModel], tables: &BTreeMap<Name, Table>) {
    let root_keys: HashMap<Name, [String; 2]> = models
        .iter()
        .flat_map(|root| &root.members)
        .filter(|member| member.role != Role::Root)
        .map(|member| (member.name.clone(), member.root_key.clone()))
        .collect();
    for root in models {
        let mut inside: HashMap<Name, Vec<Inside>> = HashMap::new();
        for (member, revision) in moved_columns(root, tables) {
            for key in &tables[&member.name].foreign_keys {
                if root_keys
                    .get(&key.target)
                    .is_some_and(|target| key.stays_in_root(&revision, target))
                {
                    inside.entry(member.name.clone()).or_default().push(Inside {
                        target: key.target.clone(),
                        revision: revision.clone(),
                        pairs: key.pairs.clone(),
                        own_equality: key.own_equality.clone(),
                    });
                }
            }
        }
        for member in &mut root.members {
            member.inside = inside.remove(&member.name).unwrap_or_default();
        }
    }
}

/// A finding for each foreign key onto a row publication writes again under
/// another key.
fn moved_targets(members: &[Member], tables: &BTreeMap<Name, Table>) -> Vec<Finding> {
    let mut findings = Vec::new();
    for moved in members
        .iter()
        .filter(|member| !member.pinned.is_empty() && !member.moves_by_update())
    {
        for table in tables.values() {
            for key in table
                .foreign_keys
                .iter()
                .filter(|key| key.target == moved.name)
            {
                findings.push(Finding::MovedTarget {
                    table: shown(&table.name),
                    foreign_key: key.name.clone(),
                });
            }
        }
    }
    findings
}

/// A finding for each declared reference on a table no root owns.
fn unowned_references(
    models: &[RootModel],
    carried: &BTreeMap<Name, Vec<(String, Carried)>>,
) -> Vec<Finding> {
    let mut findings = Vec::new();
    for (table, references) in carried {
        if !models.iter().any(|model| {
            model
                .members
                .iter()
                .any(|member| member.name == *table && member.role != Role::Shared)
        }) {
            for (foreign_key, _) in references {
                findings.push(Finding::MissingReference {
                    table: shown(table),
                    foreign_key: foreign_key.clone(),
                });
            }
        }
    }
    findings
}

/// The declared read-carrying references, by the table that holds them.
fn carried_references(
    tables: &BTreeMap<Name, Table>,
    roots: &[RootKeys],
    declarations: &Declarations,
    findings: &mut Vec<Finding>,
) -> BTreeMap<Name, Vec<(String, Carried)>> {
    let mut carried: BTreeMap<Name, Vec<(String, Carried)>> = BTreeMap::new();
    for declared in &declarations.read_carrying {
        let name = (declared.schema.clone(), declared.table.clone());
        let found = tables.get(&name).and_then(|table| {
            let key = table
                .foreign_keys
                .iter()
                .find(|key| key.name == declared.foreign_key)?;
            let root = roots.iter().find(|root| root.name == key.target)?;
            let columns = pair(&key.hosts_of(&root.key)?)?;
            Some((table, key, root, columns))
        });
        let Some((table, key, root, columns)) = found else {
            findings.push(Finding::MissingReference {
                table: shown(&name),
                foreign_key: declared.foreign_key.clone(),
            });
            continue;
        };
        if key
            .host_of(&root.kind)
            .and_then(|kind| table.constant(kind))
            != Some("revision")
        {
            findings.push(Finding::ReferenceNotFrozen {
                table: shown(&name),
                foreign_key: declared.foreign_key.clone(),
            });
            continue;
        }
        let nullable = columns
            .iter()
            .any(|column| table.column(column).is_some_and(|column| column.nullable));
        carried.entry(name).or_default().push((
            declared.foreign_key.clone(),
            Carried {
                root: root.name.clone(),
                columns,
                nullable,
            },
        ));
    }
    carried
}

/// `kept` ordered so that every table follows the tables its immediate foreign
/// keys within the root reference, the lowest name first among those ready.
fn copy_order(
    kept: &BTreeMap<Name, (Role, [String; 2], Option<String>)>,
    tables: &BTreeMap<Name, Table>,
    findings: &mut Vec<Finding>,
) -> Vec<Name> {
    let mut waiting: Vec<&Name> = kept.keys().collect();
    let mut ordered: Vec<Name> = Vec::with_capacity(waiting.len());
    while !waiting.is_empty() {
        let follows_copied = |name: &Name, required_only: bool| {
            tables[name].foreign_keys.iter().all(|key| {
                key.target == *name
                    || !waiting.contains(&&key.target)
                    || (required_only
                        && !(key.immediate
                            && key.stays_in_root(&kept[name].1, &kept[&key.target].1)))
            })
        };
        // A merge deletes in reverse, so a deferred key and one onto another root's row are followed too
        // unless a cycle forbids it.
        let ready = waiting
            .iter()
            .position(|name| follows_copied(name, false))
            .or_else(|| waiting.iter().position(|name| follows_copied(name, true)));
        let Some(ready) = ready else {
            findings.push(Finding::Cycle {
                tables: waiting.iter().map(|name| shown(name)).collect(),
            });
            ordered.extend(waiting.into_iter().cloned());
            break;
        };
        ordered.push(waiting.remove(ready).clone());
    }
    ordered
}

/// The columns of `data` each foreign key of `table` holds, for those holding
/// several, with the keys sharing a column joined.
fn references(table: &Table, data: &[Column]) -> Vec<Vec<String>> {
    let mut references: Vec<Vec<String>> = Vec::new();
    for key in &table.foreign_keys {
        let held = data
            .iter()
            .filter(|column| key.has_host(&column.name))
            .map(|column| column.name.clone())
            .collect();
        join(&mut references, held);
    }
    references
}

/// Adds `held` to `groups` when it holds several columns, with the groups
/// sharing one of them.
fn join(groups: &mut Vec<Vec<String>>, mut held: Vec<String>) {
    if held.len() < 2 {
        return;
    }
    groups.retain_mut(|other| {
        let shares = other.iter().any(|column| held.contains(column));
        if shares {
            other.retain(|column| !held.contains(column));
            held.append(other);
        }
        !shares
    });
    groups.push(held);
}

/// Has a merge take the data columns one check reads from the same side, since
/// values of both sides can break it together.
///
/// A column repeating a value of another row stays out, as that row decides it.
fn take_checked_together(model: &mut RootModel, tables: &BTreeMap<Name, Table>) {
    for position in 0..model.members.len() {
        let member = &model.members[position];
        let (following, own): (Vec<&Column>, Vec<&Column>) = member
            .data
            .iter()
            .partition(|column| model.repeats(member, &column.name));
        let following = following.iter().map(|column| column.name.clone()).collect();
        let mut together = member.together.clone();
        for check in &tables[&member.name].shared_checks {
            let held = own
                .iter()
                .filter(|column| check.contains(&column.name))
                .map(|column| column.name.clone())
                .collect();
            join(&mut together, held);
        }
        let member = &mut model.members[position];
        member.following = following;
        member.together = together;
    }
}

/// Each of `flags` beside a column of `data` one of its foreign keys holds,
/// for those with one.
fn referenced_archive<'flag>(
    table: &Table,
    flags: impl Iterator<Item = &'flag String>,
    data: &[Column],
) -> Vec<(String, String)> {
    flags
        .filter_map(|flag| {
            let decides = table
                .foreign_keys
                .iter()
                .filter(|key| key.has_host(flag))
                .find_map(|key| data.iter().find(|column| key.has_host(&column.name)))?;
            Some((flag.clone(), decides.name.clone()))
        })
        .collect()
}

/// The foreign keys of a table onto rows of its own root, those onto the table
/// itself first and those onto other copied tables second.
fn references_in_root(
    table: &Table,
    kept: &BTreeMap<Name, (Role, [String; 2], Option<String>)>,
    root_key: &[String; 2],
    rest: &[String],
) -> (Vec<Follows>, Vec<Follows>) {
    table
        .foreign_keys
        .iter()
        .filter(|key| {
            (key.target != table.name || !rest.is_empty())
                && kept
                    .get(&key.target)
                    .is_some_and(|(role, target_root_key, _)| {
                        *role != Role::Root && key.stays_in_root(root_key, target_root_key)
                    })
        })
        .map(|key| Follows {
            target: key.target.clone(),
            pairs: key.pairs.clone(),
            own_equality: key.own_equality.clone(),
        })
        .partition(|follows| follows.target == table.name)
}

#[expect(
    clippy::too_many_arguments,
    reason = "one call site assembling a member from the facts read for it"
)]
fn member(
    table: &Table,
    role: Role,
    root_key: [String; 2],
    kind: Option<String>,
    root: &RootKeys,
    kept: &BTreeMap<Name, (Role, [String; 2], Option<String>)>,
    archive: &HashSet<(Name, String)>,
    carried: &BTreeMap<Name, Vec<(String, Carried)>>,
    pinned: Vec<Pinned>,
) -> Member {
    let rest = table.primary_key[2..].to_vec();
    let archive: BTreeSet<String> = table
        .columns
        .iter()
        .filter(|column| archive.contains(&(table.name.clone(), column.name.clone())))
        .map(|column| column.name.clone())
        .collect();
    let own_archive: BTreeSet<String> = table
        .foreign_keys
        .iter()
        .filter(|key| root_key.iter().all(|column| key.has_host(column)))
        .flat_map(|key| &key.pairs)
        .filter(|(host, _)| archive.contains(host))
        .map(|(host, _)| host.clone())
        .collect();
    // The pair names another row when a foreign key holds it, unless that row is the shared one of its root it extends.
    let logical = match rest.as_slice() {
        [namespace, id]
            if table.uuids.contains(namespace)
                && table.uuids.contains(id)
                && !table.foreign_keys.iter().any(|key| {
                    key.has_host(namespace)
                        && key.has_host(id)
                        && kept
                            .get(&key.target)
                            .is_none_or(|(role, target_root_key, _)| {
                                *role != Role::Shared
                                    || !key.stays_in_root(&root_key, target_root_key)
                            })
                }) =>
        {
            Some(LogicalKey {
                namespace: namespace.clone(),
                id: id.clone(),
            })
        }
        _ => None,
    };
    // Columns that place a row rather than describe it.
    let mut placing: BTreeSet<&str> = table.primary_key.iter().map(String::as_str).collect();
    placing.extend(kind.as_deref());
    placing.extend(ORGANIZATION);
    placing.extend(archive.iter().map(String::as_str));
    if role == Role::Root {
        placing.extend(root.live.iter().map(String::as_str));
        for key in &table.foreign_keys {
            if key.target == resources() && key.host_of("parent_id").is_some() {
                placing.extend(key.pairs.iter().map(|(host, _)| host.as_str()));
            }
        }
    }
    let data: Vec<Column> = table
        .columns
        .iter()
        .filter(|column| !column.generated && !placing.contains(column.name.as_str()))
        .cloned()
        .collect();
    let together = references(table, &data);
    let referenced_archive = referenced_archive(table, archive.difference(&own_archive), &data);
    let (within, follows) = references_in_root(table, kept, &root_key, &rest);
    let unique_keys = if rest.is_empty() {
        Vec::new()
    } else {
        table.unique_keys.clone()
    };
    Member {
        name: table.name.clone(),
        role,
        columns: table.columns.clone(),
        root_key,
        kind,
        rest,
        logical,
        own_archive,
        archive,
        data,
        together,
        following: BTreeSet::new(),
        referenced_archive,
        carried: carried.get(&table.name).map_or_else(Vec::new, |found| {
            found.iter().map(|(_, carried)| carried.clone()).collect()
        }),
        pinned,
        inside: Vec::new(),
        callers: table.callers.clone(),
        insert_targets: table.insert_targets.clone(),
        update_targets: table.update_targets.clone(),
        updatable: table.updatable.clone(),
        follows,
        within,
        unique_keys,
    }
}
