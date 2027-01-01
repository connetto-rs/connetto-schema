//! Keeps the rows a merge writes apart in the unique keys of their table.
//!
//! A row that takes a value another row of ours holds waits until that row
//! gives it up. Rows that exchange integers are parked above every value of the
//! column first. A row that still finds no place diverges, as when both sides
//! add one value or two rows swap their names.

use std::{collections::BTreeSet, ops::ControlFlow};

use sqlparser::ast::{Expr, visit_expressions};
use sqlparser_expr_eval::{predicate::conjuncts, syntax::unnest};

use super::{DIFFERS, EQUALS, compare_taken, merged, or, row_key, rows_of, rows_under, same};
use crate::{
    model::{Column, Member, ORGANIZATION, RootModel, UniqueKey, renamed},
    sql::{ident, relation},
};

/// Writes the value a row holds in a column.
type Value<'value> = &'value dyn Fn(&str) -> String;

/// The columns an expression reads.
fn read_by(expression: &Expr) -> BTreeSet<String> {
    let mut columns = BTreeSet::new();
    let _: ControlFlow<()> = visit_expressions(expression, |expression| {
        if let Expr::Identifier(column) = expression {
            columns.insert(column.value.clone());
        }
        ControlFlow::Continue(())
    });
    columns
}

/// The parts of `key` two rows of one root can differ in.
fn parts<'key>(member: &'key Member, key: &'key UniqueKey) -> impl Iterator<Item = &'key Expr> {
    key.parts.iter().filter(|part| {
        !matches!(part, Expr::Identifier(column) if member.root_key.contains(&column.value)
            || ORGANIZATION.contains(&column.value.as_str())
            || member.kind.as_ref() == Some(&column.value))
    })
}

/// The columns outside the root key that decide the unique keys of a table.
pub(super) fn columns(member: &Member) -> BTreeSet<String> {
    member
        .unique_keys
        .iter()
        .flat_map(|key| parts(member, key).chain(&key.predicate))
        .flat_map(read_by)
        .filter(|column| !member.root_key.contains(column))
        .collect()
}

/// The data columns a merge takes only while no other row holds their value,
/// each with the columns it is taken with.
pub(super) fn guarded(member: &Member) -> BTreeSet<&str> {
    let columns = columns(member);
    member
        .data
        .iter()
        .filter(|column| columns.contains(&column.name))
        .flat_map(|column| member.taken_with(&column.name))
        .collect()
}

/// Whether comparing the parts of `key` by `=` already refuses the rows
/// `conjunct` refuses. A composite value with an empty field equals itself, yet
/// `IS NOT NULL` is false on it.
fn implied(member: &Member, key: &UniqueKey, conjunct: &Expr) -> bool {
    let Expr::IsNotNull { expr: value, .. } = conjunct else {
        return false;
    };
    let value = unnest(value);
    key.nulls_distinct
        && matches!(value, Expr::Identifier(name)
            if member.columns.iter().any(|column| column.name == name.value && !column.composite))
        && parts(member, key).any(|part| part == value)
}

/// Whether two rows hold one value of `key`.
fn share(member: &Member, key: &UniqueKey, left: Value<'_>, right: Value<'_>) -> Vec<String> {
    let mut conditions: Vec<String> = parts(member, key)
        .map(|part| {
            let plain =
                matches!(part, Expr::Identifier(column) if !member.own_equality(&column.value));
            let [left, right] = [left, right].map(|side| renamed(part, side).to_string());
            match (plain, key.nulls_distinct) {
                (true, true) => format!("{left} = {right}"),
                (true, false) => format!("{left} IS NOT DISTINCT FROM {right}"),
                // The operator of another schema is off the path, and an array finds it.
                (false, true) => format!("ARRAY[{left}] = ARRAY[{right}] AND {left} IS NOT NULL"),
                (false, false) => format!("ARRAY[{left}] = ARRAY[{right}]"),
            }
        })
        .collect();
    let open: Vec<&Expr> = key
        .predicate
        .iter()
        .flat_map(conjuncts)
        .filter(|conjunct| !implied(member, key, conjunct))
        .collect();
    for side in [left, right] {
        conditions.extend(
            open.iter()
                .map(|conjunct| format!("({})", renamed(conjunct, side))),
        );
    }
    conditions
}

/// Whether a row of the root `namespace` and `id` name other than `row` holds
/// what `value` gives `row` in a unique key.
pub(super) fn held(
    member: &Member,
    [namespace, id]: [&str; 2],
    row: &str,
    value: Value<'_>,
) -> Option<String> {
    let rest = || member.rest.iter().map(String::as_str);
    let holders: Vec<String> = member
        .unique_keys
        .iter()
        .map(|key| {
            let mut conditions = vec![
                rows_under(member, "holder", namespace, id),
                format!(
                    "NOT ({})",
                    same(member, rest(), "holder", row).join(" AND ")
                ),
            ];
            conditions.extend(share(member, key, value, &super::of("holder")));
            format!(
                "EXISTS (SELECT 1 FROM {} holder WHERE {})",
                relation(&member.name),
                conditions.join(" AND ")
            )
        })
        .collect();
    let (first, others) = holders.split_first()?;
    Some(format!("({})", or(first, others.iter().cloned())))
}

/// The integer columns of unique keys that callers update alone, in which rows
/// are parked.
pub(super) fn parkable<'member>(
    root: &'member RootModel,
    member: &'member Member,
) -> Vec<&'member Column> {
    root.own_data(member)
        .filter(|column| {
            let integer = ["SMALLINT", "INTEGER", "BIGINT"]
                .iter()
                .any(|integer| column.data_type.eq_ignore_ascii_case(integer));
            integer
                && member.updatable.contains(&column.name)
                && member.taken_with(&column.name) == [column.name.as_str()]
                && member
                    .unique_keys
                    .iter()
                    .any(|key| holds(key, &column.name))
        })
        .collect()
}

/// Whether `column` itself is a part of `key`.
fn holds(key: &UniqueKey, column: &str) -> bool {
    key.parts
        .iter()
        .any(|part| matches!(part, Expr::Identifier(name) if name.value == column))
}

/// Writes the rows of ours that exchange values of `column`, once no other row
/// can be written.
///
/// Every row waiting for a value is parked above all values of the column. One
/// that waits for a row that stays goes back, and so does one waiting for it.
/// The rest then find their values free.
pub(super) fn park(
    member: &Member,
    column: &Column,
    joined: &str,
    taken: Value<'_>,
    value: Value<'_>,
) -> Option<String> {
    let data_type = &column.data_type;
    let column = column.name.as_str();
    let ours = ["ours_namespace_id", "ours_id"];
    let guarded = guarded(member);
    let waiting = held_back(member, ours, taken, value)?;
    let blocked = held(member, ours, "ours", &|other| {
        let kept = super::of("ours")(other);
        if other == column {
            super::of("theirs")(other)
        } else if guarded.contains(other) {
            format!(
                "CASE WHEN {} THEN {} ELSE {kept} END",
                taken(other),
                value(other)
            )
        } else {
            kept
        }
    })?;
    let table = relation(&member.name);
    let name = ident(column);
    let (parked, held) = if data_type.eq_ignore_ascii_case("BIGINT") {
        ("highest + parked.place".to_owned(), format!("ours.{name}"))
    } else {
        (
            format!("(highest + parked.place)::{data_type}"),
            format!("ours.{name}::BIGINT"),
        )
    };
    let rest: Vec<String> = member
        .rest
        .iter()
        .map(|key| super::of("ours")(key))
        .collect();
    let others: Vec<String> = guarded
        .iter()
        .filter(|other| **other != column && member.updatable.contains(**other))
        .map(|other| {
            let other_name = ident(other);
            format!(
                ", {other_name} = CASE WHEN {} THEN {} ELSE ours.{other_name} END",
                taken(other),
                value(other)
            )
        })
        .collect();
    Some(format!(
        "  IF NOT changed THEN
    SELECT greatest((SELECT max(ours.{name}) FROM {table} ours WHERE {}), (SELECT max(theirs.{name}) FROM {table} theirs WHERE {})) INTO highest;
    UPDATE {table} ours SET {name} = {parked}
    FROM (SELECT {rest}, row_number() OVER (ORDER BY {rest}) AS place FROM {table} ours, {table} theirs, {table} base WHERE {joined}
      AND {} AND {waiting}) parked
    WHERE {} AND {};
    IF FOUND THEN
      LOOP
        UPDATE {table} ours SET {name} = base.{name} FROM {table} theirs, {table} base WHERE {joined}
          AND {held} > highest AND {blocked};
        EXIT WHEN NOT FOUND;
      END LOOP;
      UPDATE {table} ours SET {name} = theirs.{name}{} FROM {table} theirs, {table} base WHERE {joined}
        AND {held} > highest;
      changed := FOUND;
    END IF;
  END IF;",
        rows_of(member, "ours"),
        rows_of(member, "theirs"),
        taken(column),
        rows_of(member, "ours"),
        same(member, member.rest.iter().map(String::as_str), "ours", "parked").join(" AND "),
        others.concat(),
        rest = rest.join(", "),
    ))
}

/// Whether another row of the root `ours` names holds what a row of ours comes
/// to hold in a unique key, where `value` replaces each column that `taken`
/// decides.
pub(super) fn held_back(
    member: &Member,
    ours: [&str; 2],
    taken: Value<'_>,
    value: Value<'_>,
) -> Option<String> {
    let guarded = guarded(member);
    if guarded.is_empty() {
        return None;
    }
    held(member, ours, "ours", &|column| {
        let kept = super::of("ours")(column);
        if guarded.contains(column) {
            format!(
                "CASE WHEN {} THEN {} ELSE {kept} END",
                taken(column),
                value(column)
            )
        } else {
            kept
        }
    })
}

/// What a row holds, takes and may be parked in, by the prefixes `o`, `t`, `f`
/// and `p`.
fn claimed(member: &Member, parkable: &[&Column]) -> Vec<String> {
    let columns: Vec<String> = columns(member)
        .iter()
        .flat_map(|column| {
            let [ours, theirs, taken] =
                ["o", "t", "f"].map(|prefix| ident(&format!("{prefix}_{column}")));
            [
                ours.clone(),
                format!(
                    "CASE WHEN held.ours_present THEN {} ELSE held.{theirs} END AS {taken}",
                    merged(member, column)
                ),
            ]
        })
        .collect();
    let side = |prefix: &'static str| {
        move |column: &str| format!("held.{}", ident(&format!("{prefix}_{column}")))
    };
    let parks = parkable.iter().map(|column| {
        let column = column.name.as_str();
        format!(
            "held.base_present AND held.theirs_present AND {} AND {} AS {}",
            compare_taken(member, column, &side("t"), DIFFERS, &side("b")),
            compare_taken(member, column, &side("o"), EQUALS, &side("b")),
            ident(&format!("p_{column}"))
        )
    });
    columns.into_iter().chain(parks).collect()
}

/// The rows that can never take the value theirs gives them, under the key an
/// answer names them by.
///
/// Each row leads to the rows holding what it takes. It is stuck when that
/// leads to a row that keeps its value or back to a row it passed, unless every
/// row of that circle is parked.
pub(super) fn stuck(root: &RootModel, position: usize) -> Vec<String> {
    let member = &root.members[position];
    if member.unique_keys.is_empty() {
        return Vec::new();
    }
    let is_root = |column: &str| member.root_key.iter().position(|held| held == column);
    let of = |alias: &'static str, prefix: &'static str| {
        move |column: &str| match is_root(column) {
            Some(place) => format!("${}", place + 1),
            None => format!("{alias}.{}", ident(&format!("{prefix}_{column}"))),
        }
    };
    let parkable = parkable(root, member);
    let columns = claimed(member, &parkable);
    let waits: Vec<String> = member
        .unique_keys
        .iter()
        .map(|key| {
            let all = |conditions: Vec<String>| {
                conditions
                    .iter()
                    .map(|condition| format!(" AND {condition}"))
                    .collect::<Vec<_>>()
                    .concat()
            };
            let taking = of("taking", "f");
            let parks: Vec<String> = parkable
                .iter()
                .map(|column| column.name.as_str())
                .filter(|column| holds(key, column))
                .map(|column| format!("holding.{}", ident(&format!("p_{column}"))))
                .collect();
            let parks = if parks.is_empty() {
                "FALSE".to_owned()
            } else {
                parks.join(" OR ")
            };
            format!(
                "SELECT taking.row_key, holding.row_key AS holder, holding.row_key = keeping.row_key AS kept, {parks} AS parks
    FROM claims_{position} taking JOIN claims_{position} holding ON holding.ours_present AND holding.row_key <> taking.row_key{}
    LEFT JOIN claims_{position} keeping ON keeping.row_key = holding.row_key{}",
                all(share(member, key, &taking, &of("holding", "o"))),
                all(share(member, key, &taking, &of("keeping", "f"))),
            )
        })
        .collect();
    vec![
        format!(
            "claims_{position} AS (
    SELECT {} AS row_key, ours_present{}
    FROM decided_{position} held WHERE stays OR (base_present IS NULL AND ours_present IS NULL)
  )",
            row_key(member),
            columns
                .iter()
                .map(|column| format!(", {column}"))
                .collect::<Vec<_>>()
                .concat()
        ),
        format!(
            "waits_{position} AS (
    {}
  )",
            waits.join("\n    UNION ")
        ),
        format!(
            "leads_{position} AS (
    SELECT row_key, holder, kept, parks FROM waits_{position}
    UNION SELECT leads.row_key, waits.holder, waits.kept, leads.parks AND waits.parks
    FROM leads_{position} leads JOIN waits_{position} waits ON waits.row_key = leads.holder
  )"
        ),
        format!(
            "stuck_{position} AS (
    SELECT leads.row_key FROM leads_{position} leads
    WHERE leads.kept OR leads.holder IN (SELECT passed.row_key FROM leads_{position} passed WHERE passed.holder = passed.row_key AND NOT passed.parks)
  )"
        ),
    ]
}
