//! The tables callers write under an ownable or a fork, read from the keys
//! that delete a row with its owner.

use std::collections::{BTreeMap, BTreeSet};

use super::{Equality, ForeignKey, Name, Table, pair, resources, shown};
use crate::Finding;

/// Core tables naming an ownable or a fork whose writes change none of its rows.
const BESIDE: [&str; 5] = [
    "co_edited_states",
    "edit_claims",
    "field_claims",
    "grants",
    "user_grants",
];

/// The type of a column several editors change at once.
pub(crate) const CO_EDITED_TEXT: &str = "authz.co_edited_text";

/// The columns a field claim names a row by.
pub(crate) const ROW: [&str; 2] = ["namespace_id", "id"];

/// A column whose change an edit claim refuses.
#[derive(Debug, Clone)]
pub(crate) struct Changed {
    pub(crate) name: String,
    /// Whether its values are compared as text, for a type `pg_catalog` has no
    /// `=` for.
    pub(crate) as_text: bool,
}

/// What callers write of a table.
#[derive(Debug, Clone, Default)]
pub(crate) struct Writes {
    pub(crate) inserted: bool,
    /// The columns they update, without those several editors change at once.
    pub(crate) updated: Vec<Changed>,
    pub(crate) deleted: bool,
}

impl Writes {
    fn read(table: &Table) -> Self {
        Self {
            inserted: !table.callers.insert.is_empty(),
            updated: table
                .columns
                .iter()
                .filter(|column| {
                    table.updatable.contains(&column.name)
                        && !column.generated
                        && column.data_type != CO_EDITED_TEXT
                })
                .map(|column| Changed {
                    name: column.name.clone(),
                    as_text: column.equality == Equality::Own,
                })
                .collect(),
            deleted: !table.callers.delete.is_empty(),
        }
    }

    pub(crate) fn any(&self) -> bool {
        self.inserted || self.deleted || !self.updated.is_empty()
    }
}

/// A table whose rows belong to an ownable or a fork.
#[derive(Debug, Clone)]
pub(crate) struct Claimable {
    pub(crate) name: Name,
    /// The columns naming the ownable of a row, or the copy holding it.
    pub(crate) owner: [String; 2],
    /// The columns several editors change at once.
    pub(crate) co_edited: Vec<String>,
    pub(crate) writes: Writes,
}

/// Whether the table gets no row.
fn skipped((schema, table): &Name) -> bool {
    schema == "public" && (table == "resources" || BESIDE.contains(&table.as_str()))
}

/// Whether `key` pins its target to a resource kind callers do not edit.
fn of_other_kind(table: &Table, key: &ForeignKey) -> bool {
    key.pairs.iter().any(|(host, _)| {
        table
            .column(host)
            .is_some_and(|column| column.data_type == "authz.resource_kind")
            && table
                .constant(host)
                .is_some_and(|kind| kind != "ownable" && kind != "fork")
    })
}

/// The columns of `key` holding the pair `target` of the table it references.
fn hosts(key: &ForeignKey, target: &[String]) -> Option<[String; 2]> {
    pair(&key.hosts_of(target)?)
}

/// The columns of `table` several editors change at once.
fn co_edited(table: &Table) -> impl Iterator<Item = String> {
    table
        .columns
        .iter()
        .filter(|column| column.data_type == CO_EDITED_TEXT)
        .map(|column| column.name.clone())
}

/// Whether the owner and the `namespace_id` and `id` of a row find it alone.
fn names_its_rows(table: &Table, owner: &[String; 2]) -> bool {
    ROW.iter().all(|column| table.column(column).is_some())
        && table
            .primary_key
            .iter()
            .all(|column| owner.contains(column) || ROW.contains(&column.as_str()))
}

/// The tables with one row per ownable, whose whole primary key is its key.
fn own<'tables>(
    tables: &'tables BTreeMap<Name, Table>,
    resource: &Table,
) -> BTreeSet<&'tables Name> {
    let mut found = BTreeSet::new();
    loop {
        let before = found.len();
        for (name, table) in tables {
            let whole = |key: &ForeignKey| {
                let target = if key.target == resource.name {
                    resource
                } else if found.contains(&key.target) {
                    &tables[&key.target]
                } else {
                    return false;
                };
                hosts(key, &target.primary_key).is_some_and(|hosts| hosts[..] == table.primary_key)
            };
            let mut keys = table
                .foreign_keys
                .iter()
                .filter(|key| whole(key))
                .peekable();
            if !skipped(name) && keys.peek().is_some() && !keys.any(|key| of_other_kind(table, key))
            {
                found.insert(name);
            }
        }
        if found.len() == before {
            return found;
        }
    }
}

/// Whether callers insert, update or delete rows of `table`.
fn written(table: &Table) -> bool {
    let callers = &table.callers;
    !(callers.insert.is_empty() && callers.update.is_empty() && callers.delete.is_empty())
}

/// The columns naming each owner of a row, for the tables whose rows are
/// deleted with an ownable or a fork, and those of `unowned` among such tables.
fn owners<'tables>(
    tables: &'tables BTreeMap<Name, Table>,
    resource: &Table,
    own: &BTreeSet<&'tables Name>,
    unowned: &BTreeSet<&Name>,
) -> (
    BTreeMap<&'tables Name, BTreeSet<[String; 2]>>,
    BTreeSet<&'tables Name>,
) {
    let mut left_out = BTreeSet::new();
    let mut owners: BTreeMap<&Name, BTreeSet<[String; 2]>> = own
        .iter()
        .filter_map(|name| Some((*name, BTreeSet::from([pair(&tables[*name].primary_key)?]))))
        .collect();
    loop {
        let mut changed = false;
        for (name, table) in tables {
            if skipped(name) || own.contains(name) {
                continue;
            }
            let mut found = BTreeSet::new();
            let mut elsewhere = BTreeSet::new();
            let mut under = false;
            for key in table.foreign_keys.iter().filter(|key| key.cascades) {
                let named: Vec<[String; 2]> = if key.target == resource.name {
                    hosts(key, &resource.primary_key).into_iter().collect()
                } else if let Some(targets) = owners.get(&key.target) {
                    under |= !of_other_kind(table, key);
                    targets
                        .iter()
                        .filter_map(|target| hosts(key, target))
                        .collect()
                } else {
                    continue;
                };
                if of_other_kind(table, key) {
                    elsewhere.extend(named);
                } else {
                    found.extend(named);
                }
            }
            found.retain(|owner| !elsewhere.contains(owner));
            if !under && found.is_empty() {
                continue;
            }
            if unowned.contains(name) {
                left_out.insert(name);
            } else if owners.get(name) != Some(&found) {
                owners.insert(name, found);
                changed = true;
            }
        }
        if !changed {
            return (owners, left_out);
        }
    }
}

/// The tables a caller writes under an ownable or a fork, with a finding for
/// each whose rows do not name one owner and is not among `unowned`, and for
/// each of `unowned` that is among `copied` or needs no declaration.
pub(super) fn read(
    tables: &BTreeMap<Name, Table>,
    unowned: &BTreeSet<Name>,
    copied: &BTreeSet<&Name>,
    findings: &mut Vec<Finding>,
) -> Vec<Claimable> {
    let Some(resource) = tables.get(&resources()) else {
        return Vec::new();
    };
    let own = own(tables, resource);
    let (refused, unowned): (BTreeSet<&Name>, BTreeSet<&Name>) = unowned
        .iter()
        .partition(|name| own.contains(name) || copied.contains(name));
    let (owners, left_out) = owners(tables, resource, &own, &unowned);
    findings.extend(
        refused
            .into_iter()
            .map(|name| Finding::OwnedUnowned { table: shown(name) }),
    );
    findings.extend(
        unowned
            .into_iter()
            .filter(|name| !(left_out.contains(name) && written(&tables[*name])))
            .map(|name| Finding::UnusedUnowned { table: shown(name) }),
    );
    let mut claimable = Vec::new();
    for (name, owners) in owners {
        if !written(&tables[name]) {
            continue;
        }
        let mut owners = owners.into_iter();
        match (owners.next(), owners.next()) {
            (Some(owner), None) => {
                let table = &tables[name];
                let (co_edited, unnamed) =
                    co_edited(table).partition(|_| names_its_rows(table, &owner));
                findings.extend(Vec::into_iter(unnamed).map(|column| Finding::UnnamedField {
                    table: shown(name),
                    column,
                }));
                claimable.push(Claimable {
                    name: name.clone(),
                    owner,
                    co_edited,
                    writes: Writes::read(table),
                });
            }
            (None, _) => findings.push(Finding::UnnamedOwner { table: shown(name) }),
            (Some(first), Some(second)) => findings.push(Finding::AmbiguousOwner {
                table: shown(name),
                owners: [first, second]
                    .into_iter()
                    .chain(owners)
                    .map(|owner| owner.join(", "))
                    .collect(),
            }),
        }
    }
    for (name, table) in tables {
        if !claimable.iter().any(|claimable| claimable.name == *name) {
            findings.extend(co_edited(table).map(|column| Finding::UnclaimableField {
                table: shown(name),
                column,
            }));
        }
    }
    claimable
}
