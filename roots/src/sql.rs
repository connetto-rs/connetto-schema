//! Writes the documents of the roots.

use std::{
    collections::{BTreeMap, BTreeSet},
    fmt::Write as _,
};

use crate::{
    Documents, Finding,
    model::{
        CO_EDITED_TEXT, Carried, Claimable, Column, Member, Model, Name, ORGANIZATION, ROW, Role,
        RootModel,
    },
};

/// The length `PostgreSQL` truncates an identifier to.
const LONGEST_NAME: usize = 63;

/// The words `PostgreSQL` refuses as a bare column name.
const RESERVED: &[&str] = &[
    "all",
    "analyse",
    "analyze",
    "and",
    "any",
    "array",
    "as",
    "asc",
    "asymmetric",
    "authorization",
    "binary",
    "both",
    "case",
    "cast",
    "check",
    "collate",
    "collation",
    "column",
    "concurrently",
    "constraint",
    "create",
    "cross",
    "current_catalog",
    "current_date",
    "current_role",
    "current_schema",
    "current_time",
    "current_timestamp",
    "current_user",
    "default",
    "deferrable",
    "desc",
    "distinct",
    "do",
    "else",
    "end",
    "except",
    "false",
    "fetch",
    "for",
    "foreign",
    "freeze",
    "from",
    "full",
    "grant",
    "group",
    "having",
    "ilike",
    "in",
    "initially",
    "inner",
    "intersect",
    "into",
    "is",
    "isnull",
    "join",
    "lateral",
    "leading",
    "left",
    "like",
    "limit",
    "localtime",
    "localtimestamp",
    "natural",
    "not",
    "notnull",
    "null",
    "offset",
    "on",
    "only",
    "or",
    "order",
    "outer",
    "overlaps",
    "placing",
    "primary",
    "references",
    "returning",
    "right",
    "select",
    "session_user",
    "similar",
    "some",
    "symmetric",
    "system_user",
    "table",
    "tablesample",
    "then",
    "to",
    "trailing",
    "true",
    "union",
    "unique",
    "user",
    "using",
    "variadic",
    "verbose",
    "when",
    "where",
    "window",
    "with",
];

/// The kinds whose rows clients write.
const EDITABLE: &str = "('ownable'::authz.resource_kind, 'fork'::authz.resource_kind)";

/// `name` as an identifier.
fn ident(name: &str) -> String {
    let bare = name
        .bytes()
        .all(|byte| byte == b'_' || byte.is_ascii_lowercase() || byte.is_ascii_digit())
        && !name.starts_with(|first: char| first.is_ascii_digit());
    if bare && !RESERVED.contains(&name) {
        name.to_owned()
    } else {
        format!("\"{}\"", name.replace('"', "\"\""))
    }
}

/// `value` as a string literal.
fn literal(value: &str) -> String {
    format!("'{}'", value.replace('\'', "''"))
}

/// `schema.name`, the name wrapped in `prefix` and `suffix`.
pub(crate) fn object((schema, name): &Name, prefix: &str, suffix: &str) -> String {
    format!(
        "{}.{}",
        ident(schema),
        ident(&format!("{prefix}{name}{suffix}"))
    )
}

fn relation(name: &Name) -> String {
    object(name, "", "")
}

/// A name of an object that lives inside its table, shortened to fit.
fn inner(table: &str, suffix: &str) -> String {
    let mut length = table.len().min(LONGEST_NAME - suffix.len() - 1);
    while !table.is_char_boundary(length) {
        length -= 1;
    }
    ident(&format!("{}_{suffix}", &table[..length]))
}

fn list(columns: impl IntoIterator<Item = impl AsRef<str>>) -> String {
    columns
        .into_iter()
        .map(|column| ident(column.as_ref()))
        .collect::<Vec<_>>()
        .join(", ")
}

/// The callers of `held` that act for an installation's agent.
fn agents(held: &[&'static str]) -> Vec<&'static str> {
    held.iter()
        .copied()
        .filter(|caller| matches!(*caller, "bot_installation" | "delegated"))
        .collect()
}

fn scope(table: &str, verb: &str) -> String {
    format!(
        "(SELECT authz.scope_allows({}, '{verb}'::authz.list_verb))",
        literal(table)
    )
}

/// Whether `left` and `right`, of the foreign key column `host` and the column
/// it references, are one value and not null. `own_equality` are the columns
/// whose `=` only an array finds.
fn referenced(own_equality: &BTreeSet<String>, host: &str, left: &str, right: &str) -> String {
    if own_equality.contains(host) {
        format!("ARRAY[{left}] = ARRAY[{right}] AND {left} IS NOT NULL")
    } else {
        format!("{left} = {right}")
    }
}

fn has_conflicts(member: &Member) -> bool {
    !member.data.is_empty()
}

pub(crate) fn has_extensions(root: &RootModel) -> bool {
    root.members
        .iter()
        .any(|member| member.role == Role::Extension)
}

/// The kind column of a member's conflict table.
fn conflict_kind(member: &Member) -> &str {
    member.kind.as_deref().unwrap_or("root_kind")
}

/// The columns a conflict table adds to its source's key.
fn conflict_columns(member: &Member) -> impl Iterator<Item = (&'static str, &Column)> {
    ["base", "live", "fork"]
        .into_iter()
        .flat_map(|side| member.data.iter().map(move |column| (side, column)))
}

/// A finding for each generated name `PostgreSQL` would truncate.
pub(crate) fn long_names(roots: &[RootModel]) -> Vec<Finding> {
    let mut names = BTreeSet::new();
    for root in roots {
        let table = &root.name.1;
        names.extend(
            [
                "readable",
                "writable",
                "copy",
                "fork",
                "propose",
                "submit",
                "dismiss",
                "merge",
                "divergences",
                "accept",
                "refresh",
                "open_acceptance",
                "close_acceptance",
                "open_refresh",
                "close_refresh",
                "withdraw",
                "changed",
                "move",
                "freeze",
            ]
            .map(|prefix| format!("{prefix}_{table}")),
        );
        if has_extensions(root) {
            names.insert(format!("record_{table}_extension_audit_event"));
            names.insert(format!("record_{table}_extension_deletes"));
            names.insert(format!("writable_{table}_forks"));
        }
        for member in &root.members {
            let table = &member.name.1;
            names.insert(format!("live_{table}"));
            if member.logical.is_some() {
                names.insert(format!("known_{table}"));
            }
            if has_conflicts(member) {
                names.insert(format!("{table}_conflicts"));
                names.extend(
                    conflict_columns(member)
                        .map(|(side, column)| format!("{side}_{}", column.name)),
                );
            }
        }
    }
    names
        .into_iter()
        .filter(|name| name.len() > LONGEST_NAME)
        .map(|name| Finding::LongName { name })
        .collect()
}

/// A finding for each column a conflict table would hold twice.
pub(crate) fn repeated_conflict_columns(roots: &[RootModel]) -> Vec<Finding> {
    let mut findings = Vec::new();
    for member in roots.iter().flat_map(|root| &root.members) {
        if !has_conflicts(member) {
            continue;
        }
        let mut names: Vec<String> = member
            .root_key
            .iter()
            .chain(&member.rest)
            .cloned()
            .chain([conflict_kind(member).to_owned()])
            .chain(ORGANIZATION.map(str::to_owned))
            .chain(["base", "live", "fork"].map(|side| format!("{side}_present")))
            .chain(conflict_columns(member).map(|(side, column)| format!("{side}_{}", column.name)))
            .collect();
        names.sort_unstable();
        findings.extend(
            names
                .chunk_by(|left, right| left == right)
                .filter(|same| same.len() > 1)
                .map(|same| Finding::RepeatedConflictColumn {
                    table: format!("{}.{}", member.name.0, member.name.1),
                    column: same[0].clone(),
                }),
        );
    }
    findings
}

/// Appends formatted text, which a `String` never refuses.
macro_rules! push {
    ($out:expr, $($argument:tt)*) => {
        writeln!($out, $($argument)*).expect("writing a string succeeds")
    };
}

pub(crate) mod claims;
mod merge;
mod publish;
mod requests;
mod states;

pub(crate) use states::has_states;

const HEADER: &str = "-- Generated by connetto-schema-roots from the applied schema. Rerun the generator instead of editing.\n";

/// The documents of `model`.
pub(crate) fn write(model: &Model) -> Documents {
    let roots = &model.roots;
    let mut out = HEADER.to_owned();
    let mut server_only = HEADER.to_owned();
    let schemas: BTreeSet<&str> = roots
        .iter()
        .flat_map(|root| &root.members)
        .map(|member| member.name.0.as_str())
        .filter(|schema| *schema != "public")
        .collect();
    push!(out, "GRANT USAGE ON SCHEMA authz TO authz_freezer;");
    for schema in schemas {
        push!(
            out,
            "GRANT USAGE ON SCHEMA {} TO authz_owner, authz_writer, authz_freezer;",
            ident(schema)
        );
    }
    let by_name: BTreeMap<&Name, &RootModel> =
        roots.iter().map(|root| (&root.name, root)).collect();
    // A root's readers follow references of other roots, so every table is granted before a function reads it.
    for root in roots {
        privileges(&mut out, root);
    }
    for root in roots {
        readable(&mut out, root, roots, &by_name);
        writable(&mut out, root);
    }
    for root in roots {
        if has_extensions(root) {
            extension_audit(&mut out, root);
        }
        for member in &root.members {
            policies(&mut out, root, member);
            scopes(&mut out, root, member);
            audit(&mut out, root, member);
            live_view(&mut out, root, member);
            if has_conflicts(member) {
                conflicts(&mut out, root, member);
            }
        }
        if has_extensions(root) {
            extension_deletes(&mut out, root);
        }
        copy(&mut server_only, root);
        requests::write(&mut server_only, root);
    }
    states::gate(&mut server_only, roots);
    requests::forward(&mut server_only, roots);
    claimable(&mut out, model);
    Documents {
        roots: out,
        server_only,
    }
}

fn claimable(out: &mut String, model: &Model) {
    let row = |schema: &str, table: &str, [namespace, id]: &[String; 2]| {
        let values = [schema, table, namespace, id];
        format!("  ({})", values.map(literal).join(", "))
    };
    let conflicts = model
        .roots
        .iter()
        .flat_map(|root| &root.members)
        .filter(|member| has_conflicts(member))
        .map(|member| {
            let (schema, table) = &member.name;
            row(schema, &format!("{table}_conflicts"), &member.root_key)
        });
    // A schema holding the slice already has the conflict tables among those read.
    let rows: BTreeSet<String> = model
        .claimable
        .iter()
        .map(|table| row(&table.name.0, &table.name.1, &table.owner))
        .chain(conflicts)
        .collect();
    if rows.is_empty() {
        return;
    }
    push!(
        out,
        "\nINSERT INTO public.claimable_tables (table_schema, table_name, namespace_column, id_column) VALUES\n{};",
        rows.into_iter().collect::<Vec<_>>().join(",\n")
    );
    co_edited(out, model);
    claims::write(out, model);
}

/// The list of co-edited columns and the check of the fields claims name.
fn co_edited(out: &mut String, model: &Model) {
    let tables: Vec<&Claimable> = model
        .claimable
        .iter()
        .filter(|table| !table.co_edited.is_empty())
        .collect();
    if tables.is_empty() {
        return;
    }
    let columns: Vec<String> = tables
        .iter()
        .flat_map(|table| {
            table.co_edited.iter().map(|column| {
                let values = [&table.name.0, &table.name.1, column];
                format!("  ({})", values.map(|value| literal(value)).join(", "))
            })
        })
        .collect();
    let found = tables
        .iter()
        .map(|table| {
            let (schema, name) = &table.name;
            let [namespace, id] = &table.owner;
            let [row_namespace, row_id] = ROW;
            let columns = table
                .co_edited
                .iter()
                .map(|column| literal(column))
                .collect::<Vec<_>>()
                .join(", ");
            format!(
                "(NEW.table_schema = {} AND NEW.table_name = {} AND NEW.column_name IN ({}) AND EXISTS (SELECT 1 FROM {} field
      WHERE field.{} = NEW.resource_namespace_id AND field.{} = NEW.resource_id
        AND field.{row_namespace} = NEW.row_namespace_id AND field.{row_id} = NEW.row_id))",
                literal(schema),
                literal(name),
                columns,
                relation(&table.name),
                ident(namespace),
                ident(id),
            )
        })
        .collect::<Vec<_>>()
        .join("\n    OR ");
    push!(
        out,
        "
INSERT INTO public.co_edited_columns (table_schema, table_name, column_name) VALUES
{};

-- Refuses a claim on a field of a row outside the claimed resource, or of one its editor cannot read.
CREATE FUNCTION authz_write.check_claimed_field() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF NOT (
    {}) THEN
    RAISE EXCEPTION 'the claimed resource holds no such field' USING ERRCODE = 'foreign_key_violation';
  END IF;
  RETURN NEW;
END
$$;
REVOKE EXECUTE ON FUNCTION authz_write.check_claimed_field() FROM PUBLIC, authenticated;
CREATE TRIGGER field_claims_check_field BEFORE INSERT ON public.field_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_claimed_field();",
        columns.join(",\n"),
        found,
    );
    states::write(out, &tables, &found);
}

fn privileges(out: &mut String, root: &RootModel) {
    let tables: Vec<String> = root
        .members
        .iter()
        .map(|member| relation(&member.name))
        .collect();
    push!(
        out,
        "\nGRANT SELECT, INSERT, DELETE ON {} TO authz_freezer;",
        tables.join(", ")
    );
    let read: Vec<String> = root
        .members
        .iter()
        .filter(|member| member.role == Role::Root || !member.carried.is_empty())
        .map(|member| relation(&member.name))
        .collect();
    push!(out, "GRANT SELECT ON {} TO authz_owner;", read.join(", "));
    if has_extensions(root) {
        let read: Vec<String> = root
            .members
            .iter()
            .filter(|member| matches!(member.role, Role::Root | Role::Extension))
            .map(|member| relation(&member.name))
            .collect();
        push!(out, "GRANT SELECT ON {} TO authz_writer;", read.join(", "));
    }
    if let Some((schema, function)) = &root.freeze_check {
        push!(
            out,
            "GRANT EXECUTE ON FUNCTION {}.{}(UUID, UUID) TO authz_freezer;",
            ident(schema),
            ident(function)
        );
    }
}

/// The condition admitting the rows of a root table the caller holds `role`
/// on through grants, its columns qualified by `alias`.
fn granted(root: &RootModel, role: &str, alias: &str) -> String {
    let key = &root.root().root_key;
    let columns = |columns: &[&str]| {
        columns
            .iter()
            .map(|column| format!("{alias}{}", ident(column)))
            .collect::<Vec<_>>()
            .join(", ")
    };
    // The view has the key columns too, so the row's own always name their table.
    let row = if alias.is_empty() {
        format!("{}.", ident(&root.name.1))
    } else {
        alias.to_owned()
    };
    format!(
        "(({}) IN (SELECT * FROM authz.organization_kinds_with('{role}'))
    OR EXISTS (SELECT 1 FROM authz.residual_{role}_resources reached
      WHERE reached.namespace_id = {row}{} AND reached.id = {row}{}))",
        columns(&[ORGANIZATION[0], ORGANIZATION[1], &root.kind]),
        ident(&key[0]),
        ident(&key[1]),
    )
}

/// The condition keeping out the rows of organizations blocking the caller,
/// their columns qualified by `alias`.
fn unblocked(alias: &str) -> String {
    format!(
        "NOT (({alias}{}, {alias}{}) IN (SELECT * FROM authz.blocking_organizations()))",
        ORGANIZATION[0], ORGANIZATION[1]
    )
}

/// Whether `caller` holds a privilege on a table of `root`.
fn reaches(root: &RootModel, caller: &str) -> bool {
    root.members.iter().any(|member| {
        let held = &member.callers;
        [&held.select, &held.insert, &held.update, &held.delete]
            .iter()
            .any(|held| held.contains(&caller))
    })
}

/// Every caller that reaches a table of one of `roots`.
fn reaching(roots: &[RootModel]) -> String {
    crate::model::CALLERS
        .into_iter()
        .filter(|caller| roots.iter().any(|root| reaches(root, caller)))
        .collect::<Vec<_>>()
        .join(", ")
}

/// Every caller that reaches a table of `root`.
pub(crate) fn reached_by(root: &RootModel) -> String {
    reaching(std::slice::from_ref(root))
}

/// Closes a function owned by `owner` that only `callers` execute.
fn owned_function(out: &mut String, signature: &str, owner: &str, callers: &str) {
    push!(out, "ALTER FUNCTION {signature} OWNER TO {owner};");
    push!(out, "REVOKE EXECUTE ON FUNCTION {signature} FROM PUBLIC;");
    if !callers.is_empty() {
        push!(out, "GRANT EXECUTE ON FUNCTION {signature} TO {callers};");
    }
}

/// The roots reached from `root` through read-carrying references that reach
/// `root` again or admit it, `root` first.
fn carriers<'roots>(root: &'roots RootModel, roots: &'roots [RootModel]) -> Vec<&'roots RootModel> {
    let mut found = vec![root];
    let mut next = 0;
    while next < found.len() {
        let target = &found[next].name;
        for candidate in roots {
            if candidate
                .members
                .iter()
                .flat_map(|member| &member.carried)
                .any(|carried| carried.root == *target)
                && !found.iter().any(|kept| kept.name == candidate.name)
            {
                found.push(candidate);
            }
        }
        next += 1;
    }
    found
}

/// The references carrying read between the roots of `carriers`, each with the
/// root and the table holding it.
fn references<'roots>(
    carriers: &[&'roots RootModel],
) -> Vec<(&'roots RootModel, &'roots Member, &'roots Carried)> {
    carriers
        .iter()
        .flat_map(|carrier| {
            carrier.members.iter().flat_map(move |member| {
                member
                    .carried
                    .iter()
                    .map(move |carried| (*carrier, member, carried))
            })
        })
        .filter(|(_, _, carried)| carriers.iter().any(|kept| kept.name == carried.root))
        .collect()
}

/// Whether a reference carries read to the rows of `root`.
pub(crate) fn admits_readers(root: &RootModel, roots: &[RootModel]) -> bool {
    !references(&carriers(root, roots)).is_empty()
}

fn readable(
    out: &mut String,
    root: &RootModel,
    roots: &[RootModel],
    by_name: &BTreeMap<&Name, &RootModel>,
) {
    let function = object(&root.name, "readable_", "");
    let table = relation(&root.name);
    let [namespace, id] = root.root().root_key.each_ref().map(|column| ident(column));
    let carriers = carriers(root, roots);
    let references = references(&carriers);
    push!(
        out,
        "\n-- The rows of {} the caller reads through grants on them or through a reference that carries read.
CREATE FUNCTION {function}() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$",
        root.name.1
    );
    if references.is_empty() {
        push!(
            out,
            "  SELECT root.{namespace}, root.{id} FROM {table} root
  WHERE {}
    AND {}
    AND {}",
            granted(root, "reader", "root."),
            unblocked("root."),
            scope(&root.name.1, "read")
        );
    } else {
        // One recursion walks the references of every root on the way, so each row names its table.
        let base: Vec<String> = carriers
            .iter()
            .map(|carrier| {
                let [namespace, id] = carrier
                    .root()
                    .root_key
                    .each_ref()
                    .map(|column| ident(column));
                format!(
                    "    SELECT {}::TEXT, root.{namespace}, root.{id} FROM {} root
    WHERE {}
      AND {}
      AND {}",
                    literal(&relation(&carrier.name)),
                    relation(&carrier.name),
                    granted(carrier, "reader", "root."),
                    unblocked("root."),
                    scope(&carrier.name.1, "read")
                )
            })
            .collect();
        let steps: Vec<String> = references
            .iter()
            .map(|(carrier, member, carried)| {
                let target = by_name[&carried.root].root();
                format!(
                    "      SELECT {}::TEXT AS root_table, {}::TEXT AS carrier_table, target.{} AS namespace_id, target.{} AS id,
        reference.{} AS carrier_namespace_id, reference.{} AS carrier_id
      FROM {} reference JOIN {} target
        ON target.{} = reference.{} AND target.{} = reference.{}
      WHERE {}",
                    literal(&relation(&carried.root)),
                    literal(&relation(&carrier.name)),
                    ident(&target.root_key[0]),
                    ident(&target.root_key[1]),
                    ident(&member.root_key[0]),
                    ident(&member.root_key[1]),
                    relation(&member.name),
                    relation(&carried.root),
                    ident(&target.root_key[0]),
                    ident(&carried.columns[0]),
                    ident(&target.root_key[1]),
                    ident(&carried.columns[1]),
                    unblocked("target."),
                )
            })
            .collect();
        push!(
            out,
            "  WITH RECURSIVE readable (root_table, namespace_id, id) AS (
    (
{}
    )
    UNION
    SELECT carried.root_table, carried.namespace_id, carried.id
    FROM readable JOIN (
{}
    ) carried ON carried.carrier_table = readable.root_table
      AND carried.carrier_namespace_id = readable.namespace_id AND carried.carrier_id = readable.id
  )
  SELECT readable.namespace_id, readable.id FROM readable WHERE readable.root_table = {}",
            base.join("\n    UNION ALL\n"),
            steps.join("\n      UNION ALL\n"),
            literal(&table)
        );
    }
    push!(out, "$$;");
    owned_function(
        out,
        &format!("{function}()"),
        "authz_owner",
        &reached_by(root),
    );
}

fn writable(out: &mut String, root: &RootModel) {
    let function = object(&root.name, "writable_", "");
    let [namespace, id] = root.root().root_key.each_ref().map(|column| ident(column));
    push!(
        out,
        "\n-- The live rows and forks of {} whose content the caller writes.
CREATE FUNCTION {function}() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT root.{namespace}, root.{id} FROM {} root
  WHERE root.{} IN {EDITABLE}
    AND {}
    AND {}
    AND {}
$$;",
        root.name.1,
        relation(&root.name),
        ident(&root.kind),
        granted(root, "writer", "root."),
        unblocked("root."),
        scope(&root.name.1, "read")
    );
    owned_function(
        out,
        &format!("{function}()"),
        "authz_owner",
        &reached_by(root),
    );
    if has_extensions(root) {
        let forks = object(&root.name, "writable_", "_forks");
        push!(
            out,
            "\n-- The forks of {} whose content the caller writes.
CREATE FUNCTION {forks}() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT root.{namespace}, root.{id} FROM {} root
  WHERE root.{} = 'fork'::authz.resource_kind
    AND (root.{namespace}, root.{id}) IN (SELECT * FROM {function}())
$$;",
            root.name.1,
            relation(&root.name),
            ident(&root.kind),
        );
        owned_function(out, &format!("{forks}()"), "authz_owner", &reached_by(root));
    }
}

/// Whether the root key of a row of `member` is in `set`.
fn within(member: &Member, set: &str) -> String {
    format!("({}) IN ({set})", list(&member.root_key))
}

/// Whether the root of a row of `member` is of `kind`. A row without a kind column is looked up in `set`.
fn of_kind(member: &Member, kind: &str, set: impl FnOnce() -> String) -> String {
    match &member.kind {
        Some(column) => format!("{} = '{kind}'::authz.resource_kind", ident(column)),
        None => within(member, &set()),
    }
}

/// The condition that a written row's read-carrying references name rows the
/// caller reads, to follow another condition.
fn carried_condition(member: &Member) -> String {
    member
        .carried
        .iter()
        .map(|carried| {
            let readable = format!(
                "({}) IN (SELECT * FROM {}())",
                list(&carried.columns),
                object(&carried.root, "readable_", "")
            );
            if carried.nullable {
                format!(
                    "\n    AND ({} IS NULL OR {readable})",
                    ident(&carried.columns[1])
                )
            } else {
                format!("\n    AND {readable}")
            }
        })
        .collect()
}

fn policies(out: &mut String, root: &RootModel, member: &Member) {
    let table = relation(&member.name);
    let name = &member.name.1;
    let key = list(&member.root_key);
    let held = &member.callers;
    let is_root = member.role == Role::Root;
    let within = |function: &str| {
        within(
            member,
            &format!("SELECT * FROM {}()", object(&root.name, function, "")),
        )
    };
    if let Some(logical) = &member.logical {
        known(out, root, member, logical);
    }
    out.push('\n');
    if !held.select.is_empty() {
        let condition = if is_root {
            // The function does not see the row an `INSERT` returns, so its own grants are read first.
            format!(
                "{}\n    OR {}",
                granted(root, "reader", ""),
                within("readable_")
            )
        } else {
            within("readable_")
        };
        push!(
            out,
            "CREATE POLICY {} ON {table} FOR SELECT TO {}\n  USING ({condition});",
            inner(name, "select"),
            held.select.join(", ")
        );
    }
    let carried = carried_condition(member);
    if !held.insert.is_empty() {
        let condition = if is_root {
            format!(
                "{} = 'ownable'::authz.resource_kind
    AND {} = (SELECT authz.caller_namespace())
    AND {}",
                ident(&root.kind),
                ident(&member.root_key[0]),
                granted(root, "writer", "")
            )
        } else if let Some(logical) = &member.logical {
            format!(
                "{}
    AND ({} = (SELECT authz.caller_namespace())
      OR {}({key}, {}, {}))",
                within("writable_"),
                ident(&logical.namespace),
                object(&member.name, "known_", ""),
                ident(&logical.namespace),
                ident(&logical.id)
            )
        } else {
            within("writable_")
        };
        push!(
            out,
            "CREATE POLICY {} ON {table} FOR INSERT TO {}\n  WITH CHECK ({condition}{carried});",
            inner(name, "insert"),
            held.insert.join(", ")
        );
    }
    if !held.update.is_empty() {
        push!(
            out,
            "CREATE POLICY {} ON {table} FOR UPDATE TO {}\n  USING ({})\n  WITH CHECK ({}{carried});",
            inner(name, "update"),
            held.update.join(", "),
            within("writable_"),
            within("writable_")
        );
    }
    if !held.delete.is_empty() && !is_root {
        push!(
            out,
            "CREATE POLICY {} ON {table} FOR DELETE TO {}\n  USING ({});",
            inner(name, "delete"),
            held.delete.join(", "),
            within("writable_")
        );
    }
    frozen(out, root, member);
}

/// Refuses writes of frozen copies whatever other policies admit.
fn frozen(out: &mut String, root: &RootModel, member: &Member) {
    let table = relation(&member.name);
    let name = &member.name.1;
    let held = &member.callers;
    // The rows a caller writes are live rows and forks, so an extension needs no kind of its own.
    let editable = member.kind.as_ref().map_or_else(
        || {
            within(
                member,
                &format!("SELECT * FROM {}()", object(&root.name, "writable_", "")),
            )
        },
        |kind| format!("{} IN {EDITABLE}", ident(kind)),
    );
    for (verb, callers, clauses) in [
        ("insert", &held.insert, format!("WITH CHECK ({editable})")),
        (
            "update",
            &held.update,
            format!("USING ({editable})\n  WITH CHECK ({editable})"),
        ),
        ("delete", &held.delete, format!("USING ({editable})")),
    ] {
        if !callers.is_empty() {
            push!(
                out,
                "CREATE POLICY {} ON {table} AS RESTRICTIVE FOR {} TO {}\n  {clauses};",
                inner(name, &format!("frozen_{verb}")),
                verb.to_uppercase(),
                callers.join(", ")
            );
        }
    }
}

/// Whether a proposal or revision the caller reads already holds a row's
/// logical key, so a merge writes back a row another namespace minted.
fn known(out: &mut String, root: &RootModel, member: &Member, logical: &crate::model::LogicalKey) {
    let function = object(&member.name, "known_", "");
    let key = root.root().root_key.each_ref().map(|column| ident(column));
    let live = root.live.each_ref().map(|column| ident(column));
    push!(
        out,
        "\n-- Whether a copy the caller reads holds the logical key, a proposal or revision of the same live row or a savepoint of the row itself.
CREATE FUNCTION {function}(root_namespace_id UUID, root_id UUID, row_namespace_id UUID, row_id UUID) RETURNS BOOLEAN
LANGUAGE sql STABLE SET search_path = pg_catalog, pg_temp AS $$
  SELECT EXISTS (
    SELECT 1 FROM {table} written
    JOIN {table} frozen ON frozen.{live_namespace} = written.{live_namespace} AND frozen.{live_id} = written.{live_id}
      AND frozen.{organization_namespace} = written.{organization_namespace} AND frozen.{organization} = written.{organization}
    JOIN {member} kept ON kept.{} = frozen.{namespace} AND kept.{} = frozen.{id}
      AND kept.{organization_namespace} = written.{organization_namespace} AND kept.{organization} = written.{organization}
      AND kept.{organization_namespace} = frozen.{organization_namespace} AND kept.{organization} = frozen.{organization}
    WHERE written.{namespace} = $1 AND written.{id} = $2
      AND (frozen.{kind} IN ('proposal'::authz.resource_kind, 'revision'::authz.resource_kind)
        OR (frozen.{kind} = 'savepoint'::authz.resource_kind AND EXISTS (
          SELECT 1 FROM public.resources base
          WHERE base.namespace_id = frozen.{namespace} AND base.id = frozen.{id} AND base.parent_namespace_id = $1 AND base.parent_id = $2
        )))
      AND kept.{} = $3 AND kept.{} = $4
  )
$$;",
        ident(&member.root_key[0]),
        ident(&member.root_key[1]),
        ident(&logical.namespace),
        ident(&logical.id),
        table = relation(&root.name),
        member = relation(&member.name),
        namespace = key[0],
        id = key[1],
        live_namespace = live[0],
        live_id = live[1],
        organization_namespace = ORGANIZATION[0],
        organization = ORGANIZATION[1],
        kind = ident(&root.kind),
    );
    let signature = format!("{function}(UUID, UUID, UUID, UUID)");
    push!(out, "REVOKE EXECUTE ON FUNCTION {signature} FROM PUBLIC;");
    if !member.callers.insert.is_empty() {
        push!(
            out,
            "GRANT EXECUTE ON FUNCTION {signature} TO {};",
            member.callers.insert.join(", ")
        );
    }
}

fn scopes(out: &mut String, root: &RootModel, member: &Member) {
    let table = relation(&member.name);
    let name = &member.name.1;
    let fork = of_kind(member, "fork", || {
        format!(
            "SELECT * FROM {}()",
            object(&root.name, "writable_", "_forks")
        )
    });
    let read = scope(name, "read");
    let write = |verb: &str| {
        format!(
            "CASE WHEN {fork} THEN {} ELSE {} END\n    AND {read}",
            scope(name, "propose"),
            scope(name, verb)
        )
    };
    let targets = |targets: &BTreeSet<String>| -> String {
        targets
            .iter()
            .map(|target| format!("\n    AND {}", scope(target, "read")))
            .collect::<Vec<_>>()
            .concat()
    };
    let held = &member.callers;
    for (verb, callers, clauses) in [
        ("read", &held.select, format!("USING ({read})")),
        (
            "insert",
            &held.insert,
            format!(
                "WITH CHECK ({}{})",
                write("insert"),
                targets(&member.insert_targets)
            ),
        ),
        (
            "update",
            &held.update,
            format!(
                "USING ({})\n  WITH CHECK ({}{})",
                write("update"),
                write("update"),
                targets(&member.update_targets)
            ),
        ),
        (
            "delete",
            &held.delete,
            format!("USING ({})", write("delete")),
        ),
    ] {
        let callers = agents(callers);
        if !callers.is_empty() {
            push!(
                out,
                "CREATE POLICY {} ON {table} AS RESTRICTIVE FOR {} TO {}\n  {clauses};",
                inner(name, &format!("scope_{verb}")),
                if verb == "read" {
                    "SELECT".to_owned()
                } else {
                    verb.to_uppercase()
                },
                callers.join(", ")
            );
        }
    }
}

fn audit(out: &mut String, root: &RootModel, member: &Member) {
    let mut arguments: Vec<&str> = vec![&member.root_key[0], &member.root_key[1]];
    let function = if let Some(kind) = &member.kind {
        arguments.push(kind);
        "authz_write.record_owned_audit_event".to_owned()
    } else {
        extension_audit_function(root)
    };
    let arguments = arguments
        .into_iter()
        .map(literal)
        .collect::<Vec<_>>()
        .join(", ");
    let changed = if member.archive.is_empty() {
        "OLD IS DISTINCT FROM NEW".to_owned()
    } else {
        let flags = member
            .archive
            .iter()
            .map(|column| format!(" - {}", literal(column)))
            .collect::<Vec<_>>()
            .concat();
        format!("to_jsonb(OLD){flags} IS DISTINCT FROM to_jsonb(NEW){flags}")
    };
    let table = relation(&member.name);
    push!(
        out,
        "\n-- After insertions and deletions, records an audit event of the row's root.
CREATE TRIGGER {} AFTER INSERT OR DELETE ON {table}
  FOR EACH ROW EXECUTE FUNCTION {function}({arguments});
-- After updates beyond archive propagation, records an audit event of the row's root.
CREATE TRIGGER {} AFTER UPDATE ON {table}
  FOR EACH ROW WHEN ({changed})
  EXECUTE FUNCTION {function}({arguments});",
        inner(&member.name.1, "audit"),
        inner(&member.name.1, "update_audit"),
    );
}

fn extension_audit_function(root: &RootModel) -> String {
    format!(
        "authz_write.{}",
        ident(&format!("record_{}_extension_audit_event", root.name.1))
    )
}

/// Records the changes of extension rows, which hold no kind, under the kind of
/// their resource, or of their root once the resource row is gone.
fn extension_audit(out: &mut String, root: &RootModel) {
    let function = extension_audit_function(root);
    let key = root.root().root_key.each_ref().map(|column| ident(column));
    push!(
        out,
        "\n-- Records an audit event of a typed row's root. Takes the names of the row's two key columns.
CREATE FUNCTION {function}() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
#variable_conflict use_variable
DECLARE
  changed JSONB;
  root_namespace_id UUID;
  root_id UUID;
  root_kind authz.resource_kind;
BEGIN
  IF TG_OP = 'DELETE' THEN
    changed := to_jsonb(OLD);
  ELSE
    changed := to_jsonb(NEW);
  END IF;
  IF (changed ->> '{0}') IS NULL THEN
    RETURN NULL;
  END IF;
  root_namespace_id := (changed ->> TG_ARGV[0])::UUID;
  root_id := (changed ->> TG_ARGV[1])::UUID;
  SELECT resource.kind INTO root_kind FROM public.resources resource
  WHERE resource.namespace_id = root_namespace_id AND resource.id = root_id;
  IF root_kind IS NULL THEN
    SELECT root.{1} INTO root_kind FROM {2} root
    WHERE root.{3} = root_namespace_id AND root.{4} = root_id;
  END IF;
  IF root_kind IS NULL THEN
    RETURN NULL;
  END IF;
  INSERT INTO public.audit_events
    (at, organization_namespace_id, organization_id, actor_id,
      installation_namespace_id, installation_id, resource_namespace_id, resource_id, resource_kind,
      table_name, operation, old_row, new_row)
  VALUES (
    now(), (changed ->> '{5}')::UUID, (changed ->> '{0}')::UUID,
    authz.caller_id(),
    authz.acting_installation_namespace_id(), authz.acting_installation_id(),
    root_namespace_id, root_id, root_kind,
    TG_TABLE_NAME::TEXT, TG_OP::authz.audit_operation,
    CASE WHEN TG_OP = 'INSERT' THEN NULL ELSE to_jsonb(OLD) END,
    CASE WHEN TG_OP = 'DELETE' THEN NULL ELSE to_jsonb(NEW) END
  );
  RETURN NULL;
END
$$;",
        ORGANIZATION[1],
        ident(&root.kind),
        relation(&root.name),
        key[0],
        key[1],
        ORGANIZATION[0],
    );
    owned_function(out, &format!("{function}()"), "authz_writer", "");
}

/// Records the extension rows a deleted root takes with it, which hold no kind
/// and lose both rows naming it before their own trigger runs.
fn extension_deletes(out: &mut String, root: &RootModel) {
    let function = format!(
        "authz_write.{}",
        ident(&format!("record_{}_extension_deletes", root.name.1))
    );
    let key = root.root().root_key.each_ref().map(|column| ident(column));
    push!(
        out,
        "\n-- Records the typed rows a deleted resource takes with its row, while that row still names their kind.
CREATE FUNCTION {function}() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.resources resource
    WHERE resource.namespace_id = OLD.{} AND resource.id = OLD.{}
  ) THEN
    RETURN OLD;
  END IF;",
        key[0],
        key[1]
    );
    for member in &root.members {
        if member.role != Role::Extension {
            continue;
        }
        push!(
            out,
            "  INSERT INTO public.audit_events
    (at, organization_namespace_id, organization_id, actor_id,
      installation_namespace_id, installation_id, resource_namespace_id, resource_id, resource_kind,
      table_name, operation, old_row, new_row)
  SELECT now(), OLD.{}, OLD.{}, authz.caller_id(),
    authz.acting_installation_namespace_id(), authz.acting_installation_id(), OLD.{}, OLD.{}, OLD.{},
    {}, 'DELETE'::authz.audit_operation, to_jsonb(extension.*), NULL
  FROM {} extension
  WHERE extension.{} = OLD.{} AND extension.{} = OLD.{};",
            ORGANIZATION[0],
            ORGANIZATION[1],
            key[0],
            key[1],
            ident(&root.kind),
            literal(&member.name.1),
            relation(&member.name),
            ident(&member.root_key[0]),
            key[0],
            ident(&member.root_key[1]),
            key[1],
        );
    }
    push!(
        out,
        "  RETURN OLD;
END
$$;"
    );
    owned_function(out, &format!("{function}()"), "authz_writer", "");
    push!(
        out,
        "-- Before a root row is deleted, records its typed rows.
CREATE TRIGGER {} BEFORE DELETE ON {}
  FOR EACH ROW EXECUTE FUNCTION {function}();",
        inner(&root.name.1, "extension_deletes"),
        relation(&root.name)
    );
}

fn live_view(out: &mut String, root: &RootModel, member: &Member) {
    let view = object(&member.name, "live_", "");
    let columns = member
        .columns
        .iter()
        .map(|column| ident(&column.name))
        .collect::<Vec<_>>()
        .join(", ");
    push!(
        out,
        "\n-- The rows of {} outside every copy.
CREATE VIEW {view} WITH (security_invoker = true) AS
SELECT {columns}
FROM {}
WHERE {};",
        member.name.1,
        relation(&member.name),
        of_kind(member, "ownable", || {
            let [namespace, id] = root.root().root_key.each_ref().map(|column| ident(column));
            format!(
                "SELECT root.{namespace}, root.{id} FROM {} root WHERE root.{} = 'ownable'::authz.resource_kind",
                relation(&root.name),
                ident(&root.kind)
            )
        })
    );
    if !member.callers.select.is_empty() {
        push!(
            out,
            "GRANT SELECT ON {view} TO {};",
            member.callers.select.join(", ")
        );
    }
}

fn conflicts(out: &mut String, root: &RootModel, member: &Member) {
    let source = &member.name.1;
    let table = object(&member.name, "", "_conflicts");
    let kind = conflict_kind(member);
    let key = list(&member.root_key);
    let root_key = &root.root().root_key;
    // A copy of `column` named `name`, with its type, collation and checks.
    let declared = |column: &Column, name: &str, null: &str| {
        let collation = column
            .collation
            .as_ref()
            .map_or_else(String::new, |collation| format!(" COLLATE {collation}"));
        let checks: String = column
            .checks_on(name)
            .map(|check| format!(" CHECK ({check})"))
            .collect::<Vec<_>>()
            .concat();
        // Nobody edits a conflict, so its columns take the base type.
        let data_type = if column.data_type == CO_EDITED_TEXT {
            "TEXT"
        } else {
            &column.data_type
        };
        format!("{name} {data_type}{collation}{null}{checks}")
    };
    push!(
        out,
        "\n-- The rows of {source} a refresh left in conflict, with what the base, the live row and the fork hold.
CREATE TABLE {table} ("
    );
    for name in member.root_key.iter().chain(&member.rest) {
        let column = member
            .columns
            .iter()
            .find(|column| column.name == *name)
            .expect("a key column is a column");
        push!(out, "  {},", declared(column, &ident(name), " NOT NULL"));
    }
    push!(
        out,
        "  {} authz.resource_kind NOT NULL GENERATED ALWAYS AS ('fork'::authz.resource_kind) STORED,",
        ident(kind)
    );
    for column in ORGANIZATION {
        push!(out, "  {column} UUID NOT NULL,");
    }
    for side in ["base", "live", "fork"] {
        push!(out, "  {side}_present BOOLEAN NOT NULL,");
    }
    for (side, column) in conflict_columns(member) {
        let name = ident(&format!("{side}_{}", column.name));
        push!(out, "  {},", declared(column, &name, ""));
    }
    push!(
        out,
        "  PRIMARY KEY ({}),",
        list(member.root_key.iter().chain(&member.rest))
    );
    push!(
        out,
        "  CHECK (live_present OR (base_present AND fork_present)),"
    );
    for side in ["base", "live", "fork"] {
        let absent = member
            .data
            .iter()
            .map(|column| format!("{} IS NULL", ident(&format!("{side}_{}", column.name))))
            .collect::<Vec<_>>()
            .join(" AND ");
        push!(out, "  CHECK ({side}_present OR ({absent})),");
    }
    push!(
        out,
        "  FOREIGN KEY ({key}, {}, {}) REFERENCES {} ({}, {}, {}) ON DELETE CASCADE
);
ALTER TABLE {table} ENABLE ROW LEVEL SECURITY;
ALTER TABLE {table} FORCE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, DELETE ON {table} TO authz_freezer;",
        ident(kind),
        ORGANIZATION.join(", "),
        relation(&root.name),
        list(root_key),
        ident(&root.kind),
        ORGANIZATION.join(", "),
    );
    conflict_policies(out, root, member);
}

/// Shows the conflicts of a fork to its readers and lets its writers delete
/// the ones they resolved.
fn conflict_policies(out: &mut String, root: &RootModel, member: &Member) {
    let source = &member.name.1;
    let bare = format!("{source}_conflicts");
    let table = object(&member.name, "", "_conflicts");
    let key = list(&member.root_key);
    let read = scope(source, "read");
    if !member.callers.select.is_empty() {
        push!(
            out,
            "GRANT SELECT ON {table} TO {callers};
CREATE POLICY {} ON {table} FOR SELECT TO {callers}
  USING (({key}) IN (SELECT * FROM {}()));",
            inner(&bare, "select"),
            object(&root.name, "readable_", ""),
            callers = member.callers.select.join(", "),
        );
        let agents = agents(&member.callers.select);
        if !agents.is_empty() {
            push!(
                out,
                "CREATE POLICY {} ON {table} AS RESTRICTIVE FOR SELECT TO {}\n  USING ({read});",
                inner(&bare, "scope_read"),
                agents.join(", ")
            );
        }
    }
    if !member.callers.update.is_empty() {
        push!(
            out,
            "GRANT DELETE ON {table} TO {callers};
CREATE POLICY {} ON {table} FOR DELETE TO {callers}
  USING (({key}) IN (SELECT * FROM {}()));",
            inner(&bare, "delete"),
            object(&root.name, "writable_", ""),
            callers = member.callers.update.join(", "),
        );
        let agents = agents(&member.callers.update);
        if !agents.is_empty() {
            push!(
                out,
                "CREATE POLICY {} ON {table} AS RESTRICTIVE FOR DELETE TO {}\n  USING ({}\n    AND {read});",
                inner(&bare, "scope_delete"),
                agents.join(", "),
                scope(source, "propose")
            );
        }
    }
}

fn copy(out: &mut String, root: &RootModel) {
    let function = object(&root.name, "copy_", "");
    let signature = format!("{function}(UUID, UUID, UUID, UUID, authz.resource_kind, BOOLEAN)");
    push!(
        out,
        "\n-- Copies a row of {} and every row it owns under the key and kind of an existing resource.
CREATE FUNCTION {function}(
  source_namespace_id UUID, source_id UUID, target_namespace_id UUID, target_id UUID, target_kind authz.resource_kind, target_archived BOOLEAN
) RETURNS VOID
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
#variable_conflict use_variable
BEGIN",
        root.name.1
    );
    // One statement reads every table from one snapshot, so no concurrent edit shows in only some of them.
    let last = root.members.len() - 1;
    let states = states::copied(root);
    if let Some(states) = &states {
        let separator = if last == 0 { "" } else { "," };
        push!(out, "  WITH copied_states AS (\n  {states}\n  ){separator}");
    }
    for (position, member) in root.members.iter().enumerate() {
        let written: Vec<&Column> = member
            .columns
            .iter()
            .filter(|column| !column.generated)
            .collect();
        let values: Vec<String> = written
            .iter()
            .map(|column| {
                let name = &column.name;
                if *name == member.root_key[0] {
                    "target_namespace_id".to_owned()
                } else if *name == member.root_key[1] {
                    "target_id".to_owned()
                } else if member.kind.as_ref() == Some(name) {
                    "target_kind".to_owned()
                } else if member.own_archive.contains(name) {
                    "target_archived".to_owned()
                } else {
                    format!("source.{}", ident(name))
                }
            })
            .collect();
        let (opening, closing) = if position == last {
            ("  ".to_owned(), ";")
        } else {
            let with = if position == 0 && states.is_none() {
                "WITH "
            } else {
                ""
            };
            let separator = if position + 1 == last {
                "\n  )"
            } else {
                "\n  ),"
            };
            (format!("  {with}copied_{position} AS (\n  "), separator)
        };
        push!(
            out,
            "{opening}INSERT INTO {} ({})
  SELECT {}
  FROM {} source WHERE source.{} = source_namespace_id AND source.{} = source_id{closing}",
            relation(&member.name),
            list(written.iter().map(|column| &column.name)),
            values.join(", "),
            relation(&member.name),
            ident(&member.root_key[0]),
            ident(&member.root_key[1])
        );
    }
    if let Some((schema, check)) = &root.freeze_check {
        push!(
            out,
            "  IF target_kind IN ('proposal'::authz.resource_kind, 'revision'::authz.resource_kind) THEN
    PERFORM {}.{}(target_namespace_id, target_id);
  END IF;",
            ident(schema),
            ident(check)
        );
    }
    push!(out, "END\n$$;");
    owned_function(out, &signature, "authz_freezer", "");
}
