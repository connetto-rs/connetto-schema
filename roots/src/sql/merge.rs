//! Writes the three-way merge of each root, with acceptance and refresh.
//!
//! `ours` receives what `theirs` changed from `base`. Acceptance merges a
//! proposal into the live row and refresh merges the live row into a fork.

use std::fmt::Write as _;

use super::{
    has_conflicts, ident, list, literal, object, referenced, relation,
    requests::Request,
    states::{self, Merge},
};
use crate::model::{Follows, Member, ORGANIZATION, Role, RootModel};

mod unique;

/// The parameters naming the three sides, and the arguments passing them on.
const SIDES: &str = "ours_namespace_id UUID, ours_id UUID, theirs_namespace_id UUID, theirs_id UUID, base_namespace_id UUID, base_id UUID";

fn rows_of(member: &Member, side: &str) -> String {
    rows_under(
        member,
        side,
        &format!("{side}_namespace_id"),
        &format!("{side}_id"),
    )
}

/// The rows of `side` under the root `namespace` and `id` name.
fn rows_under(member: &Member, side: &str, namespace: &str, id: &str) -> String {
    format!(
        "{side}.{} = {namespace} AND {side}.{} = {id}",
        ident(&member.root_key[0]),
        ident(&member.root_key[1])
    )
}

/// Whether two sides hold the same row beside their root, in one organization.
fn matching(member: &Member, left: &str, right: &str) -> Vec<String> {
    let rest = member.rest.iter().map(String::as_str);
    same(member, rest.chain(ORGANIZATION), left, right)
}

/// Each of `columns` compared between two sides.
fn same<'column>(
    member: &Member,
    columns: impl IntoIterator<Item = &'column str>,
    left: &str,
    right: &str,
) -> Vec<String> {
    columns
        .into_iter()
        .map(|column| {
            let side = |side| member.comparable(column, of(side)(column));
            format!("{} = {}", side(left), side(right))
        })
        .collect()
}

/// The data columns a row decides itself, compared between two sides by
/// `operator`, for a table with any.
fn compare(
    root: &RootModel,
    member: &Member,
    left: &str,
    operator: &str,
    right: &str,
) -> Option<String> {
    let side = |side: &str| {
        root.own_data(member)
            .map(|column| member.comparable(&column.name, of(side)(&column.name)))
            .collect::<Vec<_>>()
            .join(", ")
    };
    let own = root.own_data(member).next().is_some();
    own.then(|| format!("({}) {operator} ({})", side(left), side(right)))
}

/// The columns that say whether a side changed `column`, as `left` and `right`
/// name them, compared by `operator`.
fn compare_taken(
    member: &Member,
    column: &str,
    left: &dyn Fn(&str) -> String,
    operator: &str,
    right: &dyn Fn(&str) -> String,
) -> String {
    compare_columns(member, &member.deciding(column), left, operator, right)
}

/// `columns` as `left` and `right` name them, compared by `operator`.
fn compare_columns(
    member: &Member,
    columns: &[&str],
    left: &dyn Fn(&str) -> String,
    operator: &str,
    right: &dyn Fn(&str) -> String,
) -> String {
    let side = |name: &dyn Fn(&str) -> String| {
        let named: Vec<String> = columns
            .iter()
            .map(|column| member.comparable(column, name(column)))
            .collect();
        if named.len() == 1 {
            named.concat()
        } else {
            format!("({})", named.join(", "))
        }
    };
    format!("{} {operator} {}", side(left), side(right))
}

/// Whether theirs changed `column` and ours did not.
///
/// A value that follows the row a reference names is also taken when it changed
/// alone, for a key that does not cascade.
fn changed_by_theirs(
    member: &Member,
    column: &str,
    ours: &dyn Fn(&str) -> String,
    theirs: &dyn Fn(&str) -> String,
    base: &dyn Fn(&str) -> String,
) -> String {
    let changed = |columns: &[&str]| {
        format!(
            "{} AND {}",
            compare_columns(member, columns, theirs, DIFFERS, base),
            compare_columns(member, columns, ours, EQUALS, base)
        )
    };
    let together = member.taken_with(column);
    let deciding = member.deciding(column);
    if deciding == together {
        changed(&together)
    } else {
        format!("(({}) OR ({}))", changed(&deciding), changed(&together))
    }
}

/// Whether two sides hold different values in `column` alone.
fn differs(
    member: &Member,
    column: &str,
    left: &dyn Fn(&str) -> String,
    right: &dyn Fn(&str) -> String,
) -> String {
    format!(
        "{} {DIFFERS} {}",
        member.comparable(column, left(column)),
        member.comparable(column, right(column))
    )
}

/// The name of a column of the side `alias`.
fn of(alias: &str) -> impl Fn(&str) -> String {
    move |column| format!("{alias}.{}", ident(column))
}

const DIFFERS: &str = "IS DISTINCT FROM";
const EQUALS: &str = "IS NOT DISTINCT FROM";

/// The rows of `side` a condition on another side asks for.
fn lookup(member: &Member, side: &str, matched: &str) -> String {
    let mut conditions = vec![rows_of(member, side)];
    conditions.extend(matching(member, side, matched));
    format!(
        "SELECT 1 FROM {} {side} WHERE {}",
        relation(&member.name),
        conditions.join(" AND ")
    )
}

/// The foreign keys onto `member` of the tables copied after it.
fn followers<'root>(
    root: &'root RootModel,
    member: &'root Member,
) -> impl Iterator<Item = (usize, &'root Member, &'root Follows)> {
    root.members
        .iter()
        .enumerate()
        .skip_while(|(_, other)| other.name != member.name)
        .skip(1)
        .flat_map(|(position, other)| {
            other
                .follows
                .iter()
                .map(move |follows| (position, other, follows))
        })
        .filter(|(_, _, follows)| follows.target == member.name)
}

/// The key `follows` of `row` onto `target_row`.
fn names(follows: &Follows, row: &str, target_row: &str) -> String {
    follows
        .pairs
        .iter()
        .map(|(host, target)| {
            referenced(
                &follows.own_equality,
                host,
                &of(row)(host),
                &of(target_row)(target),
            )
        })
        .collect::<Vec<_>>()
        .join(" AND ")
}

/// Whether the row `matched` is outside the rows of `side` that `seed` selects
/// and those a key within the table leads to from them, one after another.
/// `step` joins a row `reached` to the row `next` a key leads to, both of one
/// organization.
fn outside(
    member: &Member,
    side: &str,
    seed: &str,
    step: impl Fn(&Follows) -> String,
    matched: &str,
) -> String {
    let table = relation(&member.name);
    let key = |alias: &str| {
        member
            .rest
            .iter()
            .map(|column| of(alias)(column))
            .collect::<Vec<_>>()
            .join(", ")
    };
    let rest = || member.rest.iter().map(String::as_str);
    let rows_of_side = |alias: &str| {
        rows_under(
            member,
            alias,
            &format!("{side}_namespace_id"),
            &format!("{side}_id"),
        )
    };
    let steps = member
        .within
        .iter()
        .map(|follows| {
            let carried = |column: &str| {
                follows
                    .pairs
                    .iter()
                    .any(|(host, target)| host == column && target == column)
            };
            let organization = ORGANIZATION.into_iter().filter(|column| !carried(column));
            let mut conditions = vec![step(follows)];
            conditions.extend(same(member, organization, "reached", "next"));
            format!("({})", conditions.join(" AND "))
        })
        .collect::<Vec<_>>()
        .join(" OR ");
    format!(
        "NOT EXISTS (SELECT 1 FROM (WITH RECURSIVE reach ({}) AS (
      SELECT {} FROM {table} {side} WHERE {seed}
      UNION SELECT {} FROM reach, {table} next WHERE {} AND EXISTS (
        SELECT 1 FROM {table} reached WHERE {} AND {} AND ({steps}))
    ) SELECT * FROM reach) held WHERE {})",
        list(&member.rest),
        key(side),
        key("next"),
        rows_of_side("next"),
        rows_of_side("reached"),
        same(member, rest(), "reached", "reach").join(" AND "),
        same(member, rest(), "held", matched).join(" AND "),
    )
}

/// Whether a merge repeats its statements, since a row may wait for another to
/// give up a unique value.
fn orders_writes(root: &RootModel) -> bool {
    root.members
        .iter()
        .any(|member| !member.unique_keys.is_empty())
}

/// Writes one statement of the merge, run only when it has rows to write, since
/// a caller may lack the privilege it never needs. Row security that hides a
/// row from the write leaves the count short.
fn counted(out: &mut String, root: &RootModel, member: &Member, rows: &str, statement: &str) {
    push!(
        out,
        "  SELECT count(*) INTO expected {rows};
  IF expected > 0 THEN
    {statement};
    GET DIAGNOSTICS written = ROW_COUNT;
    IF written <> expected THEN
      RAISE EXCEPTION 'the caller may not write every merged row of %', {} USING ERRCODE = 'insufficient_privilege';
    END IF;{}
  END IF;",
        literal(&member.name.1),
        if orders_writes(root) {
            "\n    changed := TRUE;"
        } else {
            ""
        }
    );
}

/// Whether ours takes `column` from theirs, with the columns taken together
/// with it and onto rows ours holds.
fn taken(member: &Member, references: &[Reference<'_>], column: &str) -> String {
    let together = member.taken_with(column);
    let mut conditions = vec![changed_by_theirs(
        member,
        column,
        &of("ours"),
        &of("theirs"),
        &of("base"),
    )];
    conditions.extend(
        references
            .iter()
            .filter(|reference| {
                reference
                    .follows
                    .pairs
                    .iter()
                    .any(|(host, _)| together.contains(&host.as_str()))
            })
            .map(|reference| format!("({})", reference.found)),
    );
    format!("({})", conditions.join(" AND "))
}

/// The references of the rows of theirs that a merge can write, as ours takes
/// them. One onto a row ours deleted stays as ours holds it, and that row
/// diverges.
fn references_taken<'member>(root: &RootModel, member: &'member Member) -> Vec<Reference<'member>> {
    member
        .follows
        .iter()
        .filter_map(|follows| {
            let target = written_before(root, member, follows)?;
            Some(reference_taken(member, target, follows))
        })
        .chain(
            member
                .within
                .iter()
                .map(|follows| reference_taken(member, member, follows)),
        )
        .collect()
}

/// Refuses a merge that changes a column no caller updates.
fn refuse_fixed(
    out: &mut String,
    member: &Member,
    fixed: &[(&str, &str)],
    joined: &str,
    taken: &dyn Fn(&str) -> String,
) {
    if fixed.is_empty() {
        return;
    }
    let table = relation(&member.name);
    let changed: Vec<String> = fixed
        .iter()
        .map(|(column, decides)| {
            // A column taken with a changed one may itself be unchanged.
            if member.taken_with(decides) == [*column] {
                taken(decides)
            } else {
                format!(
                    "({} AND {})",
                    taken(decides),
                    differs(member, column, &of("theirs"), &of("ours"))
                )
            }
        })
        .collect();
    push!(
        out,
        "  IF EXISTS (SELECT 1 FROM {table} ours, {table} theirs, {table} base WHERE {joined}
    AND ({})) THEN
    RAISE EXCEPTION 'no caller changes a merged column of %', {} USING ERRCODE = 'insufficient_privilege';
  END IF;",
        changed.join("\n      OR "),
        literal(&member.name.1)
    );
}

fn update(
    out: &mut String,
    parking: &mut Vec<String>,
    root: &RootModel,
    member: &Member,
) -> Option<String> {
    if member.data.is_empty() {
        return None;
    }
    let table = relation(&member.name);
    let references = references_taken(root, member);
    let value = |column: &str| {
        references
            .iter()
            .flat_map(|reference| &reference.repeated)
            .find(|(host, _)| *host == column)
            .map_or_else(
                || format!("theirs.{}", ident(column)),
                |(_, held)| held.clone(),
            )
    };
    let free = |column: &str| taken(member, &references, column);
    let guarded = unique::guarded(member);
    let held = unique::held_back(member, ["ours_namespace_id", "ours_id"], &free, &value);
    let taken = |column: &str| match &held {
        Some(held) if guarded.contains(column) => format!("({} AND NOT {held})", free(column)),
        _ => free(column),
    };
    // Each written column beside the data column that decides whether it is taken.
    let (writable, fixed): (Vec<_>, Vec<_>) = member
        .data
        .iter()
        .map(|column| (column.name.as_str(), column.name.as_str()))
        .chain(
            member
                .referenced_archive
                .iter()
                .map(|(flag, column)| (flag.as_str(), column.as_str())),
        )
        .partition(|(column, _)| member.updatable.contains(*column));
    let mut joined = vec![
        rows_of(member, "ours"),
        rows_of(member, "theirs"),
        rows_of(member, "base"),
    ];
    joined.extend(matching(member, "theirs", "ours"));
    joined.extend(matching(member, "base", "ours"));
    let joined = joined.join(" AND ");
    refuse_fixed(out, member, &fixed, &joined, &free);
    if writable.is_empty() {
        return None;
    }
    let assignments: Vec<String> = writable
        .iter()
        .map(|(column, decides)| {
            let name = ident(column);
            format!(
                "{name} = CASE WHEN {} THEN {} ELSE ours.{name} END",
                taken(decides),
                value(column)
            )
        })
        .collect();
    let changed = any_distinct(writable.iter().map(|(_, decides)| taken(decides)));
    counted(
        out,
        root,
        member,
        &format!(
            "FROM {table} ours, {table} theirs, {table} base WHERE {joined}\n    AND ({changed})"
        ),
        &format!(
            "UPDATE {table} ours SET {}\n    FROM {table} theirs, {table} base WHERE {joined}\n    AND ({changed})",
            assignments.join(",\n      ")
        ),
    );
    parking.extend(
        unique::parkable(root, member)
            .into_iter()
            .filter_map(|column| unique::park(member, column, &joined, &free, &value)),
    );
    held.map(|_| {
        let left = any_distinct(guarded.iter().map(|column| free(column)));
        format!(
            "SELECT 1 FROM {table} ours, {table} theirs, {table} base WHERE {joined}\n    AND ({left})"
        )
    })
}

/// The table `follows` names, when a merge writes it before `member`.
fn written_before<'root>(
    root: &'root RootModel,
    member: &Member,
    follows: &Follows,
) -> Option<&'root Member> {
    root.members
        .iter()
        .take_while(|other| other.name != member.name)
        .find(|other| other.name == follows.target)
}

/// A reference of theirs as ours takes it.
struct Reference<'member> {
    follows: &'member Follows,
    /// Whether ours holds the referenced row.
    found: String,
    /// The columns repeating data of that row, with the values ours holds there.
    repeated: Vec<(&'member str, String)>,
}

/// The reference `follows` of a row of theirs onto `target`.
fn reference_taken<'member>(
    member: &Member,
    target: &Member,
    follows: &'member Follows,
) -> Reference<'member> {
    let is_data =
        |member: &Member, name: &str| member.data.iter().any(|column| column.name == name);
    let repeated: Vec<&(String, String)> = follows
        .pairs
        .iter()
        .filter(|(host, column)| is_data(member, host) && is_data(target, column))
        .collect();
    // Ours may hold another value in a column the key repeats, so the row is found as theirs names it.
    let (named, side) = if repeated.is_empty() {
        ("followed", "ours")
    } else {
        ("named", "theirs")
    };
    let mut nullable = Vec::new();
    let mut conditions = Vec::new();
    for (host, column) in &follows.pairs {
        let value = if *host == member.root_key[0] {
            format!("{side}_namespace_id")
        } else if *host == member.root_key[1] {
            format!("{side}_id")
        } else {
            let value = format!("theirs.{}", ident(host));
            if member
                .columns
                .iter()
                .any(|column| column.name == *host && column.nullable)
            {
                nullable.push(value.clone());
            }
            value
        };
        conditions.push(referenced(
            &follows.own_equality,
            host,
            &of(named)(column),
            &value,
        ));
    }
    // A key with a column holding nothing references no row.
    let absent = match nullable.as_slice() {
        [] => None,
        [column] => Some(format!("{column} IS NULL")),
        columns => Some(format!("num_nulls({}) > 0", columns.join(", "))),
    };
    let table = relation(&follows.target);
    let mut tables = format!("{table} {named}");
    if !repeated.is_empty() {
        write!(tables, ", {table} followed").expect("writing a string succeeds");
        conditions.push(rows_under(
            target,
            "followed",
            "ours_namespace_id",
            "ours_id",
        ));
        conditions.extend(matching(target, "followed", named));
    }
    let found = format!("FROM {tables} WHERE {}", conditions.join(" AND "));
    let repeated = repeated
        .into_iter()
        .map(|(host, column)| {
            let held = format!("(SELECT followed.{} {found})", ident(column));
            let value = match &absent {
                None => held,
                Some(absent) => format!(
                    "CASE WHEN {absent} THEN theirs.{} ELSE {held} END",
                    ident(host)
                ),
            };
            (host.as_str(), value)
        })
        .collect();
    let exists = format!("EXISTS (SELECT 1 {found})");
    Reference {
        follows,
        found: absent.map_or_else(|| exists.clone(), |absent| format!("{absent} OR {exists}")),
        repeated,
    }
}

fn insert(out: &mut String, root: &RootModel, member: &Member) -> Option<String> {
    if member.role == Role::Root {
        return None;
    }
    let table = relation(&member.name);
    let mut columns: Vec<(&str, String)> = member
        .columns
        .iter()
        .filter(|column| !column.generated && !member.own_archive.contains(&column.name))
        .map(|column| {
            let name = column.name.as_str();
            let value = if name == member.root_key[0] {
                "ours_namespace_id".to_owned()
            } else if name == member.root_key[1] {
                "ours_id".to_owned()
            } else if member.kind.as_deref() == Some(name) {
                "ours_kind".to_owned()
            } else {
                format!("theirs.{}", ident(name))
            };
            (name, value)
        })
        .collect();
    let absent = format!(
        "{}\n    AND NOT EXISTS ({})",
        rows_of(member, "theirs"),
        lookup(member, "ours", "theirs")
    );
    let known = format!("EXISTS ({})", lookup(member, "base", "theirs"));
    let mut added = format!("{absent}\n    AND NOT {known}");
    let mut stays_out = Vec::new();
    // A row whose referenced row ours deleted waits for that row, which diverges.
    for follows in &member.follows {
        let Some(target) = written_before(root, member, follows) else {
            continue;
        };
        let reference = reference_taken(member, target, follows);
        write!(added, "\n    AND ({})", reference.found).expect("writing a string succeeds");
        stays_out.push(format!("NOT ({})", reference.found));
        for (host, value) in reference.repeated {
            for (_, written) in columns.iter_mut().filter(|(name, _)| *name == host) {
                written.clone_from(&value);
            }
        }
    }
    let held = unique::held(
        member,
        ["ours_namespace_id", "ours_id"],
        "theirs",
        &|column| {
            columns
                .iter()
                .find(|(name, _)| *name == column)
                .map_or_else(|| of("theirs")(column), |(_, value)| value.clone())
        },
    );
    let takes_unique = held.is_some();
    if let Some(held) = held {
        write!(added, "\n    AND NOT {held}").expect("writing a string succeeds");
        stays_out.push(held);
    }
    // A row under one that stays out stays out with it.
    if !member.within.is_empty() {
        let out_of_ours = format!("{absent}\n    AND ({})", or(&known, stays_out));
        let under = |follows: &Follows| {
            format!(
                "{} AND NOT EXISTS ({})",
                names(follows, "next", "reached"),
                lookup(member, "ours", "next")
            )
        };
        let placed = outside(member, "theirs", &out_of_ours, under, "theirs");
        write!(added, "\n    AND {placed}").expect("writing a string succeeds");
    }
    let added = format!("FROM {table} theirs WHERE {added}");
    counted(
        out,
        root,
        member,
        &added,
        &format!(
            "INSERT INTO {table} ({})\n    SELECT {}\n    {added}",
            list(columns.iter().map(|(name, _)| name)),
            columns
                .iter()
                .map(|(_, value)| value.as_str())
                .collect::<Vec<_>>()
                .join(", ")
        ),
    );
    takes_unique
        .then(|| format!("SELECT 1 FROM {table} theirs WHERE {absent}\n    AND NOT {known}"))
}

fn delete(out: &mut String, root: &RootModel, member: &Member) {
    if member.role == Role::Root {
        return;
    }
    let table = relation(&member.name);
    let mut conditions = vec![rows_of(member, "ours"), rows_of(member, "base")];
    conditions.extend(matching(member, "base", "ours"));
    let mut conditions = conditions.join(" AND ");
    write!(
        conditions,
        "\n    AND NOT EXISTS ({})",
        lookup(member, "theirs", "ours")
    )
    .expect("writing a string succeeds");
    if let Some(unchanged) = compare(root, member, "ours", EQUALS, "base") {
        write!(conditions, "\n    AND {unchanged}").expect("writing a string succeeds");
    }
    for (_, follower, follows) in followers(root, member) {
        write!(
            conditions,
            "\n    AND NOT EXISTS (SELECT 1 FROM {} follower WHERE {})",
            relation(&follower.name),
            names(follows, "follower", "ours")
        )
        .expect("writing a string succeeds");
    }
    // A row under a kept one of its own table keeps the row it names.
    if !member.within.is_empty() {
        let kept = format!(
            "{} AND NOT EXISTS (SELECT 1 FROM {table} base WHERE {conditions})",
            rows_of(member, "ours")
        );
        let above = |follows: &Follows| names(follows, "reached", "next");
        let released = outside(member, "ours", &kept, above, "ours");
        write!(conditions, "\n    AND {released}").expect("writing a string succeeds");
    }
    counted(
        out,
        root,
        member,
        &format!("FROM {table} ours, {table} base WHERE {conditions}"),
        &format!("DELETE FROM {table} ours USING {table} base WHERE {conditions}"),
    );
}

fn merge(out: &mut String, request: &Request<'_>) {
    let function = request.function("merge_");
    let repeats = orders_writes(request.root);
    push!(
        out,
        "\n-- Writes into ours what theirs changed from the base and ours kept, as the caller. A row or cell both changed
-- stays as ours holds it, and so does a row theirs deleted while a new or changed row of ours stays under it. The
-- columns of one reference count as one cell. A value another row of ours holds in a unique key waits for that row.
CREATE FUNCTION {function}({SIDES}, ours_kind authz.resource_kind) RETURNS VOID
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
#variable_conflict use_variable
DECLARE
  expected BIGINT;
  written BIGINT;{}
BEGIN",
        if repeats { "\n  changed BOOLEAN;\n  highest BIGINT;" } else { "" }
    );
    if repeats {
        push!(out, "  LOOP\n  changed := FALSE;");
    }
    let mut left = Vec::new();
    let mut parking = Vec::new();
    for member in &request.root.members {
        left.extend(insert(out, request.root, member));
        left.extend(update(out, &mut parking, request.root, member));
    }
    for member in request.root.members.iter().rev() {
        delete(out, request.root, member);
    }
    if repeats {
        for parked in &parking {
            push!(out, "{parked}");
        }
        push!(
            out,
            "  EXIT WHEN NOT changed;
  END LOOP;
  IF ours_kind = 'ownable'::authz.resource_kind AND (EXISTS ({})) THEN
    RAISE EXCEPTION 'rows of % and its proposal take unique values from one another', ours_id USING ERRCODE = 'unique_violation';
  END IF;",
            left.join(")\n    OR EXISTS (")
        );
    }
    push!(out, "END\n$$;");
    grant(
        out,
        request,
        &format!("{function}(UUID, UUID, UUID, UUID, UUID, UUID, authz.resource_kind)"),
    );
}

/// Lets the callers of a root run a function that acts with their rights.
fn grant(out: &mut String, request: &Request<'_>, signature: &str) {
    push!(out, "REVOKE EXECUTE ON FUNCTION {signature} FROM PUBLIC;");
    push!(
        out,
        "GRANT EXECUTE ON FUNCTION {signature} TO {};",
        request.callers
    );
}

/// The rows of one table on the three sides, `b_`, `t_` and `o_` before each
/// column of the base, theirs and ours.
fn compared(root: &RootModel, position: usize) -> String {
    let member = &root.members[position];
    let table = relation(&member.name);
    let mut read: Vec<&str> = member
        .rest
        .iter()
        .chain(member.data.iter().map(|column| &column.name))
        .map(String::as_str)
        .collect();
    // A row and the rows under it are matched by columns that may be outside their keys.
    let followed = followers(root, member)
        .map(|(_, _, follows)| follows)
        .chain(&member.within)
        .flat_map(|follows| follows.pairs.iter().map(|(_, target)| target));
    let referencing = member
        .follows
        .iter()
        .chain(&member.within)
        .flat_map(|follows| follows.pairs.iter().map(|(host, _)| host));
    let unique = unique::columns(member);
    for column in followed.chain(referencing).chain(&unique) {
        if !read.contains(&column.as_str()) && !member.root_key.contains(column) {
            read.push(column);
        }
    }
    // A column of the table would hide a parameter of the same name.
    let side = |side: &str, prefix: &str, [namespace, id]: [&str; 2]| {
        let columns: Vec<String> = read
            .iter()
            .map(|column| {
                format!(
                    "{side}.{} AS {}",
                    ident(column),
                    ident(&format!("{prefix}_{column}"))
                )
            })
            .chain([format!("TRUE AS {side}_present")])
            .collect();
        format!(
            "(SELECT {} FROM {table} {side} WHERE {}) {side}",
            columns.join(", "),
            rows_under(member, side, namespace, id)
        )
    };
    let on = |left: &dyn Fn(&str) -> String, prefix: &str| {
        if member.rest.is_empty() {
            return "TRUE".to_owned();
        }
        member
            .rest
            .iter()
            .map(|column| {
                format!(
                    "{} = {}",
                    member.comparable(column, left(column)),
                    member.comparable(column, ident(&format!("{prefix}_{column}")))
                )
            })
            .collect::<Vec<_>>()
            .join(" AND ")
    };
    let of_base = |column: &str| ident(&format!("b_{column}"));
    let of_either = |column: &str| {
        format!(
            "coalesce({}, {})",
            ident(&format!("b_{column}")),
            ident(&format!("t_{column}"))
        )
    };
    format!(
        "compared_{position} AS (
    SELECT * FROM {}
    FULL JOIN {} ON {}
    FULL JOIN {} ON {}
  )",
        side("base", "b", ["$5", "$6"]),
        side("theirs", "t", ["$3", "$4"]),
        on(&of_base, "t"),
        side("ours", "o", ["$1", "$2"]),
        on(&of_either, "o"),
    )
}

/// Whether two sides of a compared row hold different values in a data column
/// the row decides itself.
fn cells(root: &RootModel, member: &Member, left: &str, right: &str) -> Option<String> {
    let side = |prefix: &str| {
        root.own_data(member)
            .map(|column| {
                member.comparable(&column.name, ident(&format!("{prefix}_{}", column.name)))
            })
            .collect::<Vec<_>>()
            .join(", ")
    };
    let own = root.own_data(member).next().is_some();
    own.then(|| format!("({}) {DIFFERS} ({})", side(left), side(right)))
}

/// All of `conditions`, after `first`.
fn all(first: &str, conditions: impl IntoIterator<Item = String>) -> String {
    let mut joined = first.to_owned();
    for condition in conditions {
        joined.push_str(" AND ");
        joined.push_str(&condition);
    }
    joined
}

/// Any of `conditions` on lines of their own, each written once. The columns
/// taken together share one condition.
fn any_distinct(conditions: impl IntoIterator<Item = String>) -> String {
    let mut distinct: Vec<String> = Vec::new();
    for condition in conditions {
        if !distinct.contains(&condition) {
            distinct.push(condition);
        }
    }
    distinct.join("\n      OR ")
}

/// Any of `conditions`, after `first`.
fn or(first: &str, conditions: impl IntoIterator<Item = String>) -> String {
    let mut joined = first.to_owned();
    for condition in conditions {
        joined.push_str(" OR ");
        joined.push_str(&condition);
    }
    joined
}

/// The value ours holds in a column once merged.
fn merged(member: &Member, column: &str) -> String {
    let held = |prefix: &'static str| {
        move |column: &str| format!("held.{}", ident(&format!("{prefix}_{column}")))
    };
    if member.data.iter().any(|data| data.name == column) {
        format!(
            "CASE WHEN held.base_present AND held.theirs_present AND {} THEN {} ELSE {} END",
            changed_by_theirs(member, column, &held("o"), &held("t"), &held("b")),
            held("t")(column),
            held("o")(column)
        )
    } else {
        held("o")(column)
    }
}

/// The columns of `follows` beside the root, compared as `host_value` and
/// `target_value` write them.
fn follows_beside_root(
    member: &Member,
    follows: &Follows,
    host_value: impl Fn(&str) -> String,
    target_value: impl Fn(&str) -> String,
) -> Vec<String> {
    follows
        .pairs
        .iter()
        .filter(|(host, _)| !member.root_key.contains(host))
        .map(|(host, target)| {
            referenced(
                &follows.own_equality,
                host,
                &host_value(host),
                &target_value(target),
            )
        })
        .collect()
}

/// The rows of one table with whether they stay in ours, and whether theirs
/// wants the ones ours deleted.
fn decided(root: &RootModel, position: usize) -> Vec<String> {
    let member = &root.members[position];
    let of_ours = |column: &str| of("compared")(&format!("o_{column}"));
    let followed = followers(root, member).map(|(other, follower, follows)| {
        format!(
            "EXISTS (SELECT 1 FROM decided_{other} held WHERE {})",
            all(
                "held.stays",
                follows_beside_root(follower, follows, |host| merged(follower, host), of_ours)
            )
        )
    });
    let stays = or(
        "base_present IS NULL OR theirs_present IS TRUE",
        cells(root, member, "o", "b").into_iter().chain(followed),
    );
    let under = followers(root, member).chain(
        member
            .within
            .iter()
            .map(|follows| (position, member, follows)),
    );
    let wanted: Vec<String> = cells(root, member, "t", "b")
        .into_iter()
        .chain(under.map(|(other, follower, follows)| {
            format!(
                "EXISTS (SELECT 1 FROM compared_{other} held WHERE {})",
                all(
                    &format!(
                        "held.theirs_present AND ({})",
                        or("held.base_present IS NULL", cells(root, follower, "t", "b"))
                    ),
                    follows_beside_root(
                        follower,
                        follows,
                        |host| of("held")(&format!("t_{host}")),
                        |target| of("compared")(&format!("t_{target}")),
                    )
                )
            )
        }))
        .collect();
    let wanted = if wanted.is_empty() {
        String::new()
    } else {
        format!(",\n      {} AS wanted", wanted.join(" OR "))
    };
    if member.within.is_empty() {
        return vec![format!(
            "decided_{position} AS (
    SELECT compared.*, ours_present IS TRUE AND ({stays}) AS stays{wanted}
    FROM compared_{position} compared
  )"
        )];
    }
    kept_within(member, position, &stays, &wanted)
}

/// The decided rows of a table with keys onto itself. A row that stays keeps
/// the row it names there, and that one the next.
fn kept_within(member: &Member, position: usize, stays: &str, wanted: &str) -> Vec<String> {
    let of_ours = |column: &str| of("compared")(&format!("o_{column}"));
    let key = |alias: &str| {
        member
            .rest
            .iter()
            .map(|column| of(alias)(&format!("o_{column}")))
            .collect::<Vec<_>>()
            .join(", ")
    };
    let matched = |left: &str, right: &str| {
        member
            .rest
            .iter()
            .map(|column| {
                let side = |side: &str| member.comparable(column, of(side)(&format!("o_{column}")));
                format!("{} = {}", side(left), side(right))
            })
            .collect::<Vec<_>>()
            .join(" AND ")
    };
    let steps = member
        .within
        .iter()
        .map(|follows| {
            let pairs = follows_beside_root(member, follows, |host| merged(member, host), of_ours);
            format!("({})", pairs.join(" AND "))
        })
        .collect::<Vec<_>>()
        .join(" OR ");
    vec![
        format!(
            "kept_{position} AS (
    SELECT {} FROM compared_{position} compared WHERE ours_present AND ({stays})
    UNION SELECT {} FROM kept_{position} kept, compared_{position} held, compared_{position} compared
    WHERE {} AND compared.ours_present AND ({steps})
  )",
            key("compared"),
            key("compared"),
            matched("held", "kept"),
        ),
        format!(
            "decided_{position} AS (
    SELECT compared.*, EXISTS (SELECT 1 FROM kept_{position} kept WHERE {}) AS stays{wanted}
    FROM compared_{position} compared
  )",
            matched("kept", "compared"),
        ),
    ]
}

fn divergences(out: &mut String, request: &Request<'_>) {
    let root = request.root;
    let function = request.function("divergences_");
    push!(
        out,
        "\n-- The rows and cells a merge leaves as ours holds them, a row without a column. A row diverges when one side deleted
-- it and the other changed it or a row under it. A value of a unique key also stays when another row keeps it.
CREATE FUNCTION {function}({SIDES}) RETURNS TABLE (table_name TEXT, row_key TEXT[], column_name TEXT)
LANGUAGE sql STABLE SET search_path = pg_catalog, pg_temp AS $$"
    );
    let mut items = Vec::new();
    // A follower comes after the table it follows, so in reverse each table finds its followers decided.
    for position in (0..root.members.len()).rev() {
        items.push(compared(root, position));
        items.extend(decided(root, position));
        items.extend(unique::stuck(root, position));
    }
    let answers: Vec<String> = root
        .members
        .iter()
        .enumerate()
        .filter(|(_, member)| member.role != Role::Root || has_conflicts(member))
        .map(|(position, member)| answer(root, position, member))
        .collect();
    push!(
        out,
        "  WITH RECURSIVE {}\n{}\n$$;",
        items.join(",\n  "),
        answers.join("\n  UNION ALL\n")
    );
    grant(
        out,
        request,
        &format!("{function}(UUID, UUID, UUID, UUID, UUID, UUID)"),
    );
}

/// The key an answer names a compared row by.
fn row_key(member: &Member) -> String {
    if member.rest.is_empty() {
        "'{}'::TEXT[]".to_owned()
    } else {
        format!(
            "ARRAY[{}]",
            member
                .rest
                .iter()
                .map(|column| {
                    let name = |prefix: &str| ident(&format!("{prefix}_{column}"));
                    format!(
                        "coalesce({}, {}, {})::TEXT",
                        name("o"),
                        name("t"),
                        name("b")
                    )
                })
                .collect::<Vec<_>>()
                .join(", ")
        )
    }
}

/// The diverging rows and cells of one table.
fn answer(root: &RootModel, position: usize, member: &Member) -> String {
    let key = row_key(member);
    let table = literal(&member.name.1);
    let mut answers = Vec::new();
    if member.role != Role::Root {
        let wanted = root.own_data(member).next().is_some()
            || followers(root, member).next().is_some()
            || !member.within.is_empty();
        let dropped = "theirs_present IS NULL AND stays";
        let diverges = if wanted {
            format!("(({dropped}) OR (ours_present IS NULL AND theirs_present AND wanted))")
        } else {
            dropped.to_owned()
        };
        answers.push(format!(
            "  SELECT {table}, {key}, NULL::TEXT FROM decided_{position}\n  WHERE base_present AND {diverges}"
        ));
    }
    let guarded = unique::guarded(member);
    if !member.unique_keys.is_empty() {
        answers.push(format!(
            "  SELECT {table}, {key}, NULL::TEXT FROM decided_{position}
  WHERE base_present IS NULL AND ours_present IS NULL AND {key} IN (SELECT row_key FROM stuck_{position})"
        ));
    }
    let values: Vec<String> = root
        .own_data(member)
        .map(|column| {
            let side =
                |prefix: &'static str| move |column: &str| ident(&format!("{prefix}_{column}"));
            let kept = compare_taken(member, &column.name, &side("o"), DIFFERS, &side("b"));
            let kept = if guarded.contains(column.name.as_str()) {
                format!("({kept} OR {key} IN (SELECT row_key FROM stuck_{position}))")
            } else {
                kept
            };
            format!(
                "({}, {} AND (base_present IS NULL OR ({} AND {})))",
                literal(&column.name),
                differs(member, &column.name, &side("t"), &side("o")),
                compare_taken(member, &column.name, &side("t"), DIFFERS, &side("b")),
                kept,
            )
        })
        .collect();
    if !values.is_empty() {
        answers.push(format!(
            "  SELECT {table}, {key}, cell.column_name FROM decided_{position}
  CROSS JOIN LATERAL (VALUES {}) cell (column_name, diverges)
  WHERE theirs_present AND ours_present AND cell.diverges",
            values.join(",\n    ")
        ));
    }
    answers.join("\n  UNION ALL\n")
}

/// Locks the rows of ours a caller may change, the root first so that merges
/// into one row run one after another.
fn lock(request: &Request<'_>, namespace: &str, id: &str) -> String {
    let root = request.root;
    std::iter::once(root.root())
        .chain(
            root.members
                .iter()
                .filter(|member| member.role != Role::Root),
        )
        .filter(|member| !member.callers.update.is_empty())
        .map(|member| {
            format!(
                "  PERFORM 1 FROM {} ours WHERE ours.{} = {namespace} AND ours.{} = {id} FOR UPDATE;",
                relation(&member.name),
                ident(&member.root_key[0]),
                ident(&member.root_key[1])
            )
        })
        .collect::<Vec<_>>()
        .join("\n")
}

/// One column of the live key of the row `copy` holds.
fn live_of(request: &Request<'_>, part: usize, copy: &str) -> String {
    format!(
        "(SELECT root.{} FROM {} root WHERE root.{} = {copy}.namespace_id AND root.{} = {copy}.id)",
        ident(&request.root.live[part]),
        request.table,
        request.key[0],
        request.key[1],
    )
}

fn accept(out: &mut String, request: &Request<'_>) {
    let name = &request.root.name.1;
    let live = request.root.live.each_ref().map(|column| ident(column));
    let open = request.function("open_acceptance_");
    push!(
        out,
        "\n-- Locks the newest proposal of {name} the caller received, and answers the live row and the base it is merged with.
CREATE FUNCTION {open}(proposal_namespace_id UUID, proposal_id UUID)
RETURNS TABLE (live_namespace_id UUID, live_id UUID, base_namespace_id UUID, base_id UUID)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  proposal public.proposals := authz_private.lock_proposal(proposal_namespace_id, proposal_id, FALSE);
BEGIN
{scopes}
{row}{states}
  RETURN QUERY SELECT root.{}, root.{}, proposal.savepoint_namespace_id, proposal.savepoint_id
  FROM {} root WHERE root.{} = proposal.namespace_id AND root.{} = proposal.id;
END
$$;",
        live[0],
        live[1],
        request.table,
        request.key[0],
        request.key[1],
        scopes = request.require_scopes(&["read"]),
        row = request.require_row("proposal.namespace_id", "proposal.id", "proposal"),
        states = states::lock(
            request.root,
            &live_of(request, 0, "proposal"),
            &live_of(request, 1, "proposal")
        ),
    );
    request.own(out, &open, "UUID, UUID");

    let close = request.function("close_acceptance_");
    push!(
        out,
        "\n-- Closes the submission of a proposal of {name} its recipient merged, once the states of the texts it took are live.
CREATE FUNCTION {close}(proposal_namespace_id UUID, proposal_id UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  proposal public.proposals := authz_private.lock_proposal(proposal_namespace_id, proposal_id, FALSE);
BEGIN
{row}
{states}  PERFORM authz_private.close_submission(proposal, 'accepted'::authz.submission_outcome);
END
$$;",
        row = request.require_row("proposal.namespace_id", "proposal.id", "proposal"),
        states = {
            let [namespace, id] = [0, 1].map(|part| live_of(request, part, "proposal"));
            let live = [namespace.as_str(), id.as_str()];
            states::carried(
                request.root,
                Merge::Accept,
                live,
                live,
                ["proposal.namespace_id", "proposal.id"],
                ["proposal.savepoint_namespace_id", "proposal.savepoint_id"],
            )
        },
    );
    request.own(out, &close, "UUID, UUID");

    let function = request.function("accept_");
    push!(
        out,
        "\n-- Merges a proposal of {name} into its live row as the caller and closes its submission. When both changed a cell
-- or a row it writes nothing and answers what diverges.
CREATE FUNCTION {function}(proposal_namespace_id UUID, proposal_id UUID) RETURNS TABLE (table_name TEXT, row_key TEXT[], column_name TEXT)
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  review RECORD;
BEGIN
  PERFORM authz.refuse_repeatable_read();
  SELECT * INTO STRICT review FROM {open}(proposal_namespace_id, proposal_id);
  IF NOT EXISTS (SELECT 1 FROM {writable}() written
    WHERE written.namespace_id = review.live_namespace_id AND written.id = review.live_id) THEN
    RAISE EXCEPTION 'accepting a proposal asks for the role writer on %', review.live_id USING ERRCODE = 'insufficient_privilege';
  END IF;
{lock}
  RETURN QUERY SELECT * FROM {divergences}(review.live_namespace_id, review.live_id, proposal_namespace_id, proposal_id,
    review.base_namespace_id, review.base_id);
  IF FOUND THEN
    RETURN;
  END IF;
  PERFORM {merge}(review.live_namespace_id, review.live_id, proposal_namespace_id, proposal_id,
    review.base_namespace_id, review.base_id, 'ownable'::authz.resource_kind);
  PERFORM {close}(proposal_namespace_id, proposal_id);
END
$$;",
        writable = request.function("writable_"),
        lock = lock(request, "review.live_namespace_id", "review.live_id"),
        divergences = request.function("divergences_"),
        merge = request.function("merge_"),
    );
    grant(out, request, &format!("{function}(UUID, UUID)"));
}

/// Whether the newest savepoint added or changed a row of `follower` under the
/// row `theirs` holds.
fn added_under(root: &RootModel, follower: &Member, follows: &Follows) -> String {
    let table = relation(&follower.name);
    let key = follower.root_key.each_ref().map(|column| ident(column));
    let within = |side: &str, savepoint: &str| {
        format!(
            "{side}.{} = {savepoint}.namespace_id AND {side}.{} = {savepoint}.id",
            key[0], key[1]
        )
    };
    let pairs = follows
        .pairs
        .iter()
        .map(|(host, target)| {
            let pair = referenced(
                &follows.own_equality,
                host,
                &of("added")(host),
                &of("theirs")(target),
            );
            format!(" AND {pair}")
        })
        .collect::<Vec<_>>()
        .concat();
    let mut same = vec![within("kept", "earlier")];
    same.extend(matching(follower, "kept", "added"));
    same.extend(compare(root, follower, "kept", EQUALS, "added"));
    format!(
        "EXISTS (SELECT 1 FROM {table} added WHERE {}{pairs}
        AND NOT EXISTS (SELECT 1 FROM {table} kept WHERE {}))",
        within("added", "base_now"),
        same.join(" AND ")
    )
}

/// The rows of one table in the savepoint before the newest, the newest one and
/// the fork, joined as `base`, `theirs` and `ours`.
fn joined_sides(member: &Member) -> String {
    let table = relation(&member.name);
    let on = |left: &str, right: &str| {
        let pairs = matching(member, left, right);
        if pairs.is_empty() {
            "TRUE".to_owned()
        } else {
            pairs.join(" AND ")
        }
    };
    let side = |side: &str, parameter: &str| {
        format!(
            "(SELECT * FROM {table} held WHERE held.{} = {parameter}.namespace_id AND held.{} = {parameter}.id) {side}",
            ident(&member.root_key[0]),
            ident(&member.root_key[1])
        )
    };
    let either = |column: &str| {
        let column = ident(column);
        format!("coalesce(base.{column}, theirs.{column})")
    };
    let last = if member.rest.is_empty() {
        "TRUE".to_owned()
    } else {
        member
            .rest
            .iter()
            .map(|column| {
                format!(
                    "{} = {}",
                    member.comparable(column, either(column)),
                    member.comparable(column, of("ours")(column))
                )
            })
            .collect::<Vec<_>>()
            .join(" AND ")
    };
    format!(
        "FROM {}\n  FULL JOIN {} ON {}\n  FULL JOIN {} ON {last}",
        side("base", "earlier"),
        side("theirs", "base_now"),
        on("base", "theirs"),
        side("ours", "fork"),
    )
}

/// The cells that diverge in a row both sides hold, once merged into the root
/// `ours` names.
fn disputed(root: &RootModel, member: &Member, ours: [&str; 2]) -> Vec<String> {
    let differ =
        |side: &str, column: &str| compare_taken(member, column, &of(side), DIFFERS, &of("base"));
    let guarded = unique::guarded(member);
    // A unique value another row of ours holds stays where theirs alone moved it.
    let taken = |column: &str| {
        format!(
            "({})",
            changed_by_theirs(member, column, &of("ours"), &of("theirs"), &of("base"))
        )
    };
    let held = unique::held_back(member, ours, &taken, &of("theirs"));
    root.own_data(member)
        .map(|column| {
            let name = column.name.as_str();
            let kept = differ("ours", name);
            let kept = match &held {
                Some(held) if guarded.contains(name) => format!("({kept} OR {held})"),
                _ => kept,
            };
            format!(
                "({} AND (base.{} IS NULL OR ({} AND {kept})))",
                differs(member, name, &of("theirs"), &of("ours")),
                ORGANIZATION[0],
                differ("theirs", name),
            )
        })
        .collect()
}

/// Records the rows of one table a refresh left diverging.
fn record(root: &RootModel, member: &Member) -> String {
    // A row absent from a side holds NULL in its organization, which no present row does.
    let present = |side: &str| format!("{side}.{} IS NOT NULL", ORGANIZATION[0]);
    let absent = |side: &str| format!("{side}.{} IS NULL", ORGANIZATION[0]);
    let of_any = |column: &str| {
        let column = ident(column);
        format!("coalesce(ours.{column}, theirs.{column}, base.{column})")
    };
    let sides = [("base", "base"), ("live", "theirs"), ("fork", "ours")];
    let mut columns: Vec<String> = member
        .root_key
        .iter()
        .chain(&member.rest)
        .cloned()
        .chain(ORGANIZATION.map(str::to_owned))
        .collect();
    let mut values = vec!["fork.namespace_id".to_owned(), "fork.id".to_owned()];
    values.extend(member.rest.iter().map(|column| of_any(column)));
    values.extend(ORGANIZATION.map(of_any));
    for (side, alias) in sides {
        columns.push(format!("{side}_present"));
        values.push(present(alias));
    }
    for (side, alias) in sides {
        for column in &member.data {
            columns.push(format!("{side}_{}", column.name));
            values.push(format!("{alias}.{}", ident(&column.name)));
        }
    }
    let fork = ["fork.namespace_id", "fork.id"];
    let cells = disputed(root, member, fork);
    let sources = joined_sides(member);
    let mut rows = format!(
        "({} AND {} AND {})",
        present("base"),
        absent("theirs"),
        present("ours")
    );
    let wanted: Vec<String> = compare(root, member, "theirs", DIFFERS, "base")
        .into_iter()
        .chain(
            followers(root, member)
                .map(|(_, follower, follows)| added_under(root, follower, follows)),
        )
        .chain(
            member
                .within
                .iter()
                .map(|follows| added_under(root, member, follows)),
        )
        .collect();
    if !wanted.is_empty() {
        write!(
            rows,
            "\n    OR ({} AND {} AND {} AND ({}))",
            present("base"),
            present("theirs"),
            absent("ours"),
            wanted.join("\n      OR ")
        )
        .expect("writing a string succeeds");
    }
    if let Some(held) = unique::held(member, fork, "theirs", &of("theirs")) {
        write!(
            rows,
            "\n    OR ({} AND {} AND {} AND {held})",
            absent("base"),
            present("theirs"),
            absent("ours")
        )
        .expect("writing a string succeeds");
    }
    if !cells.is_empty() {
        write!(
            rows,
            "\n    OR ({} AND {} AND ({}))",
            present("theirs"),
            present("ours"),
            cells.join("\n      OR ")
        )
        .expect("writing a string succeeds");
    }
    if has_conflicts(member) {
        format!(
            "  INSERT INTO {} ({})
  SELECT {}
  {sources}
  WHERE {rows};",
            object(&member.name, "", "_conflicts"),
            list(&columns),
            values.join(", ")
        )
    } else {
        format!(
            "  IF EXISTS (SELECT 1 {sources}
  WHERE {rows}) THEN
    RAISE EXCEPTION 'fork % and its live row disagree on a row of %, which holds no conflict', fork.id, {} USING ERRCODE = 'object_not_in_prerequisite_state';
  END IF;",
            literal(&member.name.1)
        )
    }
}

/// Writes the function that finishes the refresh of a fork.
fn close_refresh(out: &mut String, request: &Request<'_>) {
    let name = &request.root.name.1;
    let close = request.function("close_refresh_");
    let row = request.require_row("fork.namespace_id", "fork.id", "fork");
    let recorded: Vec<String> = request
        .root
        .members
        .iter()
        .filter(|member| member.role != Role::Root || has_conflicts(member))
        .map(|member| record(request.root, member))
        .collect();
    push!(
        out,
        "\n-- Records what diverges between a fork of {name} and its newest savepoint since the one before it, and deletes the
-- savepoints no proposal names.
CREATE FUNCTION {close}(fork_namespace_id UUID, fork_id UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  fork public.resources := authz_private.lock_resource(fork_namespace_id, fork_id, 'fork'::authz.resource_kind, 'writer'::authz.role, FALSE);
  base_now public.savepoints;
  earlier public.savepoints;
BEGIN
{row}
  SELECT * INTO STRICT base_now FROM public.savepoints held
  WHERE held.fork_namespace_id = fork.namespace_id AND held.fork_id = fork.id ORDER BY held.number DESC LIMIT 1;
  SELECT * INTO STRICT earlier FROM public.savepoints held
  WHERE held.fork_namespace_id = fork.namespace_id AND held.fork_id = fork.id AND held.number < base_now.number
  ORDER BY held.number DESC LIMIT 1;
{}
{states}  PERFORM authz_private.delete_unused_savepoints(fork.namespace_id, fork.id);
END
$$;",
        recorded.join("\n"),
        states = {
            let [namespace, id] = [0, 1].map(|part| live_of(request, part, "fork"));
            let live = [namespace.as_str(), id.as_str()];
            states::carried(
                request.root,
                Merge::Refresh,
                live,
                ["fork.namespace_id", "fork.id"],
                live,
                ["earlier.namespace_id", "earlier.id"],
            )
        },
    );
    request.own(out, &close, "UUID, UUID");
}

fn refresh(out: &mut String, request: &Request<'_>) {
    let name = &request.root.name.1;
    let live = request.root.live.each_ref().map(|column| ident(column));
    let copy = request.function("copy_");
    let open = request.function("open_refresh_");
    let scopes = request.require_scopes(&["read", "propose"]);
    let row = request.require_row("fork.namespace_id", "fork.id", "fork");
    push!(
        out,
        "\n-- Locks a fork of {name} the caller writes, freezes its live row into a new savepoint, and answers that savepoint
-- and the one before it.
CREATE FUNCTION {open}(fork_namespace_id UUID, fork_id UUID)
RETURNS TABLE (theirs_namespace_id UUID, theirs_id UUID, base_namespace_id UUID, base_id UUID)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  fork public.resources := authz_private.lock_resource(fork_namespace_id, fork_id, 'fork'::authz.resource_kind, 'writer'::authz.role, FALSE);
  live RECORD;
  created public.resources;
BEGIN
{scopes}
{row}{conflicts}{states}
  SELECT root.{} AS namespace_id, root.{} AS id INTO STRICT live
  FROM {} root WHERE root.{} = fork.namespace_id AND root.{} = fork.id;
  created := authz_private.create_savepoint(fork);
  PERFORM {copy}(live.namespace_id, live.id, created.namespace_id, created.id, created.kind, FALSE);
  RETURN QUERY SELECT created.namespace_id, created.id, earlier.namespace_id, earlier.id FROM public.savepoints earlier
  WHERE earlier.fork_namespace_id = fork.namespace_id AND earlier.fork_id = fork.id
    AND (earlier.namespace_id, earlier.id) <> (created.namespace_id, created.id)
  ORDER BY earlier.number DESC LIMIT 1;
END
$$;",
        live[0],
        live[1],
        request.table,
        request.key[0],
        request.key[1],
        conflicts = request.refuse_conflicts(),
        states = states::lock(request.root, "fork.namespace_id", "fork.id"),
    );
    request.own(out, &open, "UUID, UUID");

    close_refresh(out, request);

    let close = request.function("close_refresh_");
    let function = request.function("refresh_");
    push!(
        out,
        "\n-- Merges the live row of a fork of {name} into the fork as the caller, and answers the savepoint it is now based on.
-- What both changed stays as the fork holds it and becomes a conflict.
CREATE FUNCTION {function}(fork_namespace_id UUID, fork_id UUID) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
#variable_conflict use_variable
DECLARE
  opened RECORD;
BEGIN
  PERFORM authz.refuse_repeatable_read();
  SELECT * INTO STRICT opened FROM {open}(fork_namespace_id, fork_id);
{lock}
  PERFORM {merge}(fork_namespace_id, fork_id, opened.theirs_namespace_id, opened.theirs_id,
    opened.base_namespace_id, opened.base_id, 'fork'::authz.resource_kind);
  PERFORM {close}(fork_namespace_id, fork_id);
  RETURN QUERY SELECT opened.theirs_namespace_id, opened.theirs_id;
END
$$;",
        lock = lock(request, "fork_namespace_id", "fork_id"),
        merge = request.function("merge_"),
    );
    grant(out, request, &format!("{function}(UUID, UUID)"));
}

pub(super) fn write(out: &mut String, request: &Request<'_>) {
    merge(out, request);
    divergences(out, request);
    accept(out, request);
    refresh(out, request);
}
