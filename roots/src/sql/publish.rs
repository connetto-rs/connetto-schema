//! Writes publication, which freezes a live root together with the changed
//! roots its references name.

use std::fmt::Write as _;

use super::{
    ident, list, literal, object, owned_function, reaching, referenced, relation,
    requests::{Request, granted_to},
    scope,
};
use crate::model::{Inside, Member, Pinned, Role, RootModel};

const PLAN: &str = "public.connetto_publication";

/// Collects the roots one place of the plan uses.
const FOLLOW: &str = "
    FOR used IN SELECT * FROM public.used_roots(namespaces[place], ids[place]) found ORDER BY found.namespace_id, found.id, found.outdated LOOP
      changed[place] := changed[place] OR used.outdated;
      SELECT known.place::INTEGER INTO inner_place FROM unnest(namespaces, ids) WITH ORDINALITY known (namespace_id, id, place)
      WHERE known.namespace_id = used.namespace_id AND known.id = used.id;
      IF NOT FOUND THEN
        tables := tables || used.root_table;
        namespaces := namespaces || used.namespace_id;
        ids := ids || used.id;
        inner_place := cardinality(ids);
      END IF;
      outers := outers || place;
      inners := inners || inner_place;
    END LOOP;";

/// Whether the live row differs from its newest revision.
fn changed(out: &mut String, request: &Request<'_>) {
    let function = request.function("changed_");
    let differing: Vec<String> = request
        .root
        .members
        .iter()
        .filter_map(|member| {
            let compared: Vec<&str> = member
                .rest
                .iter()
                .map(String::as_str)
                .chain(member.data.iter().map(|column| column.name.as_str()))
                .collect();
            if compared.is_empty() && member.role == Role::Root {
                return None;
            }
            let columns = if compared.is_empty() {
                "TRUE".to_owned()
            } else {
                list(&compared)
            };
            let rows = |namespace: &str, id: &str| {
                format!(
                    "SELECT {columns} FROM {} held WHERE held.{} = {namespace} AND held.{} = {id}",
                    relation(&member.name),
                    ident(&member.root_key[0]),
                    ident(&member.root_key[1])
                )
            };
            // A column of the table would hide a parameter of the same name.
            let live = rows("$1", "$2");
            let frozen = rows("$3", "$4");
            Some(format!(
                "EXISTS ({live} EXCEPT {frozen})\n    OR EXISTS ({frozen} EXCEPT {live})"
            ))
        })
        .collect();
    let differing = if differing.is_empty() {
        "FALSE".to_owned()
    } else {
        differing.join("\n    OR ")
    };
    push!(
        out,
        "\n-- Whether two copies of {} differ in a row or a data column.
CREATE FUNCTION {function}(live_namespace_id UUID, live_id UUID, frozen_namespace_id UUID, frozen_id UUID) RETURNS BOOLEAN
LANGUAGE sql STABLE SET search_path = pg_catalog, pg_temp AS $$
  SELECT {differing}
$$;",
        request.root.name.1
    );
    owned_function(
        out,
        &format!("{function}(UUID, UUID, UUID, UUID)"),
        "authz_freezer",
        "",
    );
}

/// The revision each reference of `ours` moves to, joined as `newest_N`.
fn newest(member: &Member) -> String {
    member
        .pinned
        .iter()
        .enumerate()
        .map(|(position, pinned)| {
            format!(
                "\n    LEFT JOIN unnest(named_namespaces, named_ids, newest_namespaces, newest_ids)
      newest_{position} (named_namespace_id, named_id, namespace_id, id)
      ON (newest_{position}.named_namespace_id, newest_{position}.named_id) = (ours.{}, ours.{})",
                ident(&pinned.columns[0]),
                ident(&pinned.columns[1])
            )
        })
        .collect::<Vec<_>>()
        .concat()
}

/// The value `column` of `ours` holds once its references are moved.
fn moved(member: &Member, column: &str) -> String {
    let own = format!("ours.{}", ident(column));
    member
        .pinned
        .iter()
        .enumerate()
        .find_map(|(position, Pinned { columns, .. })| {
            let part = columns.iter().position(|name| name == column)?;
            let key = ["namespace_id", "id"][part];
            Some(format!("coalesce(newest_{position}.{key}, {own})"))
        })
        .unwrap_or(own)
}

/// Moves references callers may update.
fn update_references(member: &Member, rows: &str, stale: &str) -> String {
    let table = relation(&member.name);
    let joined = newest(member);
    let key = member.root_key.iter().chain(&member.rest).map(|column| {
        let of = |side: &str| member.comparable(column, format!("{side}.{}", ident(column)));
        format!("{} = {}", of("written"), of("ours"))
    });
    let references: Vec<&String> = member
        .pinned
        .iter()
        .flat_map(|pinned| &pinned.columns)
        .collect();
    format!(
        "UPDATE {table} written SET {}
    FROM {table} ours{joined}
    WHERE {rows} AND ({stale}) AND {}",
        references
            .iter()
            .map(|column| format!("{} = {}", ident(column), moved(member, column)))
            .collect::<Vec<_>>()
            .join(", "),
        key.collect::<Vec<_>>().join(" AND ")
    )
}

/// Refuses two rows apart only by the revision they name, which would end on one
/// key.
fn refuse_doubled(out: &mut String, member: &Member, rows: &str) {
    let table = relation(&member.name);
    let name = literal(&member.name.1);
    let joined = newest(member);
    let key: Vec<String> = member
        .rest
        .iter()
        .map(|column| moved(member, column))
        .collect();
    let key = key.join(", ");
    push!(
            out,
            "  SELECT ARRAY[{key}]::TEXT[] INTO doubled FROM {table} ours{joined}
  WHERE {rows} GROUP BY {key} HAVING count(*) > 1 LIMIT 1;
  IF FOUND THEN
    RAISE EXCEPTION 'two rows of % name revisions of one root, which publication moves onto the key %', {name}, doubled
      USING ERRCODE = 'object_not_in_prerequisite_state';
  END IF;"
        );
}

/// Moves references of a primary key, which callers may not update, by writing
/// their rows again.
fn rewrite_references(member: &Member, rows: &str) -> String {
    let table = relation(&member.name);
    let joined = newest(member);
    let written: Vec<&str> = member
        .columns
        .iter()
        .filter(|column| !column.generated && !member.own_archive.contains(&column.name))
        .map(|column| column.name.as_str())
        .collect();
    let stale_row = member
        .pinned
        .iter()
        .map(|pinned| {
            let [namespace, id] = pinned.columns.each_ref().map(|column| ident(column));
            format!(
                "(old.{namespace}, old.{id}) IN (SELECT * FROM unnest(named_namespaces, named_ids))"
            )
        })
        .collect::<Vec<_>>()
        .join(" OR ");
    format!(
        "WITH ours AS (
      DELETE FROM {table} old WHERE {} AND ({stale_row}) RETURNING old.*
    )
    INSERT INTO {table} ({}) SELECT {} FROM ours{joined}",
        rows.replace("ours.", "old."),
        list(&written),
        written
            .iter()
            .map(|column| moved(member, column))
            .collect::<Vec<_>>()
            .join(", ")
    )
}

/// Refuses a reference whose row the newest revision does not hold. A caller
/// who may not read the referenced table is left to its foreign key.
fn refuse_missing(out: &mut String, member: &Member, inside: &Inside) {
    let [namespace, id] = inside.revision.each_ref().map(|column| ident(column));
    let value = |column: &str| match inside.revision.iter().position(|name| name == column) {
        Some(0) => "newest.namespace_id".to_owned(),
        Some(_) => "newest.id".to_owned(),
        None => format!("ours.{}", ident(column)),
    };
    let values: Vec<String> = inside.pairs.iter().map(|(host, _)| value(host)).collect();
    let values = values.join(", ");
    let matched: Vec<String> = inside
        .pairs
        .iter()
        .map(|(host, target)| {
            referenced(
                &inside.own_equality,
                host,
                &format!("target.{}", ident(target)),
                &value(host),
            )
        })
        .collect();
    let key = if member.rest.is_empty() {
        member.root_key.as_slice()
    } else {
        member.rest.as_slice()
    };
    let key: Vec<String> = key
        .iter()
        .map(|column| format!("ours.{}", ident(column)))
        .collect();
    push!(
        out,
        "  SELECT ARRAY[{key}]::TEXT[], ARRAY[{values}]::TEXT[] INTO referencing, missing
  FROM {table} ours JOIN unnest(named_namespaces, named_ids, newest_namespaces, newest_ids)
      newest (named_namespace_id, named_id, namespace_id, id)
    ON (newest.named_namespace_id, newest.named_id) = (ours.{namespace}, ours.{id})
  WHERE ours.{root_namespace} = moved_namespace_id AND ours.{root_id} = moved_id
    AND ({values}) IS NOT NULL AND {readable}
    AND NOT EXISTS (SELECT 1 FROM {target} target WHERE {matched})
  ORDER BY 1 LIMIT 1;
  IF FOUND THEN
    RAISE EXCEPTION 'row % of % names row % of %, which the newest revision does not hold', referencing, {name}, missing, {target_name}
      USING ERRCODE = 'object_not_in_prerequisite_state';
  END IF;",
        key = key.join(", "),
        table = relation(&member.name),
        root_namespace = ident(&member.root_key[0]),
        root_id = ident(&member.root_key[1]),
        readable = scope(&inside.target.1, "read"),
        target = relation(&inside.target),
        matched = matched.join(" AND "),
        name = literal(&member.name.1),
        target_name = literal(&inside.target.1),
    );
}

/// Moves the references of one table to the newest revisions, as the caller.
fn move_member(out: &mut String, member: &Member) {
    let table = relation(&member.name);
    let name = literal(&member.name.1);
    let rows = format!(
        "ours.{} = moved_namespace_id AND ours.{} = moved_id",
        ident(&member.root_key[0]),
        ident(&member.root_key[1])
    );
    let joined = newest(member);
    let stale = (0..member.pinned.len())
        .map(|position| format!("newest_{position}.id IS NOT NULL"))
        .collect::<Vec<_>>()
        .join(" OR ");
    let statement = if member.moves_by_update() {
        update_references(member, &rows, &stale)
    } else {
        refuse_doubled(out, member, &rows);
        rewrite_references(member, &rows)
    };
    push!(
        out,
        "  SELECT count(*) INTO expected FROM {table} ours{joined}
  WHERE {rows} AND ({stale});
  IF expected > 0 THEN
    {statement};
    GET DIAGNOSTICS written = ROW_COUNT;
    IF written <> expected THEN
      RAISE EXCEPTION 'the caller may not move every reference of %', {name} USING ERRCODE = 'insufficient_privilege';
    END IF;
  END IF;"
    );
}

/// The key of every revision the rows of `holders` name.
fn references(holders: &[&Member]) -> String {
    holders
        .iter()
        .flat_map(|member| member.pinned.iter().map(move |pinned| (member, pinned)))
        .map(|(member, pinned)| {
            format!(
                "      SELECT source.{}, source.{} FROM {} source WHERE source.{} = moved_namespace_id AND source.{} = moved_id",
                ident(&pinned.columns[0]),
                ident(&pinned.columns[1]),
                relation(&member.name),
                ident(&member.root_key[0]),
                ident(&member.root_key[1])
            )
        })
        .collect::<Vec<_>>()
        .join("\n      UNION\n")
}

fn move_references(out: &mut String, request: &Request<'_>) {
    let holders: Vec<&Member> = request
        .root
        .members
        .iter()
        .filter(|member| !member.pinned.is_empty())
        .collect();
    if holders.is_empty() {
        return;
    }
    let function = request.function("move_");
    let missing = if request
        .root
        .members
        .iter()
        .all(|member| member.inside.is_empty())
    {
        ""
    } else {
        "\n  referencing TEXT[];\n  missing TEXT[];"
    };
    let doubled = if holders.iter().all(|member| member.moves_by_update()) {
        ""
    } else {
        "\n  doubled TEXT[];"
    };
    push!(
        out,
        "\n-- Moves the references of a live row of {} to the newest revisions, as the caller. A reference whose live root is archived or hidden from the caller stays.
CREATE FUNCTION {function}(moved_namespace_id UUID, moved_id UUID) RETURNS VOID
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
#variable_conflict use_variable
DECLARE
  named_namespaces UUID[];
  named_ids UUID[];
  newest_namespaces UUID[];
  newest_ids UUID[];
  expected BIGINT;
  written BIGINT;{doubled}{missing}
BEGIN
  SELECT array_agg(newest.named_namespace_id), array_agg(newest.named_id), array_agg(newest.namespace_id), array_agg(newest.id)
  INTO named_namespaces, named_ids, newest_namespaces, newest_ids
  FROM (
    SELECT array_agg(held.namespace_id) AS namespaces, array_agg(held.id) AS ids FROM (
{}
    ) held (namespace_id, id)
  ) named CROSS JOIN LATERAL authz.newest_revisions(named.namespaces, named.ids) newest
  WHERE (newest.namespace_id, newest.id) <> (newest.named_namespace_id, newest.named_id);
  IF newest_ids IS NULL THEN
    RETURN;
  END IF;",
        request.root.name.1,
        references(&holders),
    );
    for member in &request.root.members {
        for inside in &member.inside {
            refuse_missing(out, member, inside);
        }
    }
    for member in holders {
        move_member(out, member);
    }
    push!(out, "END\n$$;");
    granted_to(out, &format!("{function}(UUID, UUID)"), &request.callers);
}

fn freeze(out: &mut String, request: &Request<'_>) {
    let function = request.function("freeze_");
    push!(
        out,
        "\n-- Copies a live row of {name} the caller writes into its next revision.
CREATE FUNCTION {function}(live_namespace_id UUID, live_id UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  live public.resources := authz_private.lock_resource(live_namespace_id, live_id, 'ownable'::authz.resource_kind, 'writer'::authz.role, FALSE);
  revision public.resources;
BEGIN
{scopes}
  IF NOT {update} THEN
    RAISE EXCEPTION 'the caller asks for % on %', 'update', {table} USING ERRCODE = 'insufficient_privilege';
  END IF;
{row}
  revision := authz_private.create_revision(live);
  PERFORM {copy}(live.namespace_id, live.id, revision.namespace_id, revision.id, revision.kind, FALSE);
END
$$;",
        name = request.root.name.1,
        scopes = request.require_scopes(&["read"]),
        update = scope(&request.root.name.1, "update"),
        table = literal(&request.root.name.1),
        row = request.require_row("live.namespace_id", "live.id", "ownable"),
        copy = request.function("copy_"),
    );
    request.own(out, &function, "UUID, UUID");
}

pub(super) fn write(out: &mut String, request: &Request<'_>) {
    changed(out, request);
    move_references(out, request);
    freeze(out, request);
}

/// The live roots the references of one live row lead to.
fn used(out: &mut String, roots: &[RootModel]) -> bool {
    let arms: Vec<String> = roots
        .iter()
        .flat_map(|root| &root.members)
        .flat_map(|member| member.pinned.iter().map(move |pinned| (member, pinned)))
        .map(|(member, pinned)| {
            let [namespace, id] = pinned.columns.each_ref().map(|column| ident(column));
            format!(
                "    SELECT {}::TEXT, source.{namespace}, source.{id} FROM {} source WHERE source.{} = $1 AND source.{} = $2",
                literal(&pinned.root.1),
                relation(&member.name),
                ident(&member.root_key[0]),
                ident(&member.root_key[1])
            )
        })
        .collect();
    if arms.is_empty() {
        return false;
    }
    push!(
        out,
        "\n-- The live roots whose revisions a live row names, and whether it names an older one.
CREATE FUNCTION public.used_roots(outer_namespace_id UUID, outer_id UUID)
RETURNS TABLE (root_table TEXT, namespace_id UUID, id UUID, outdated BOOLEAN)
LANGUAGE sql STABLE SET search_path = pg_catalog, pg_temp AS $$
  WITH held (root_table, namespace_id, id) AS (
{}
  )
  SELECT held.root_table, newest.root_namespace_id, newest.root_id,
    bool_or((newest.namespace_id, newest.id) <> (held.namespace_id, held.id))
  FROM (SELECT array_agg(held.namespace_id) AS namespaces, array_agg(held.id) AS ids FROM held) named
  CROSS JOIN LATERAL authz.newest_revisions(named.namespaces, named.ids) newest
  JOIN held ON held.namespace_id = newest.named_namespace_id AND held.id = newest.named_id
  GROUP BY held.root_table, newest.root_namespace_id, newest.root_id
$$;",
        arms.join("\n    UNION\n")
    );
    owned_function(out, "public.used_roots(UUID, UUID)", "authz_freezer", "");
    true
}

fn plan(out: &mut String, roots: &[RootModel], callers: &str) {
    let uses = used(out, roots);
    let mut branches = String::new();
    for root in roots {
        let request = Request::new(root);
        push!(
            branches,
            "      WHEN {} THEN
{}
{}
        changed := changed || NOT EXISTS (SELECT 1 FROM (
            SELECT later.namespace_id, later.id FROM public.revisions later
            WHERE later.root_namespace_id = namespaces[place] AND later.root_id = ids[place] ORDER BY later.number DESC LIMIT 1
          ) newest WHERE NOT {}(namespaces[place], ids[place], newest.namespace_id, newest.id));",
            literal(&root.name.1),
            request.require_scopes(&["read"]),
            request.require_row("namespaces[place]", "ids[place]", "ownable"),
            request.function("changed_"),
        );
    }
    let follow = if uses { FOLLOW } else { "" };
    let used_record = if uses {
        "\n  used RECORD;\n  inner_place INTEGER;"
    } else {
        ""
    };
    push!(
        out,
        "\n-- The live roots publishing one would freeze, each after the changed roots it uses. A root is changed when it differs
-- from its newest revision, names an older revision or uses a changed root.
CREATE FUNCTION {PLAN}(published_table TEXT, published_namespace_id UUID, published_id UUID)
RETURNS TABLE (root_table TEXT, namespace_id UUID, id UUID)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
#variable_conflict use_variable
DECLARE
  tables TEXT[] := ARRAY[published_table];
  namespaces UUID[] := ARRAY[published_namespace_id];
  ids UUID[] := ARRAY[published_id];
  changed BOOLEAN[] := '{{}}'::BOOLEAN[];
  outers INTEGER[] := '{{}}'::INTEGER[];
  inners INTEGER[] := '{{}}'::INTEGER[];
  place INTEGER := 1;
  waiting INTEGER[];
  ready INTEGER[];{used_record}
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.resources live
    WHERE live.namespace_id = published_namespace_id AND live.id = published_id AND live.kind = 'ownable'::authz.resource_kind
      AND authz_private.caller_holds(live, 'reader'::authz.role)) THEN
    RAISE EXCEPTION 'no ownable % is readable', published_id USING ERRCODE = 'no_data_found';
  END IF;
  WHILE place <= cardinality(ids) LOOP
    CASE tables[place]
{branches}      ELSE
        RAISE EXCEPTION '% is no table with forks', tables[place] USING ERRCODE = 'invalid_parameter_value';
    END CASE;{follow}
    place := place + 1;
  END LOOP;
  waiting := ARRAY(SELECT generate_series(1, cardinality(ids)));
  WHILE cardinality(waiting) > 0 LOOP
    ready := ARRAY(SELECT candidate.place FROM unnest(waiting) candidate (place)
      WHERE NOT EXISTS (SELECT 1 FROM unnest(outers, inners) edge (outer_place, inner_place)
        WHERE edge.outer_place = candidate.place AND edge.inner_place = ANY (waiting))
      ORDER BY candidate.place);
    IF cardinality(ready) = 0 THEN
      RAISE EXCEPTION 'references form a cycle among %',
        (SELECT string_agg(tables[blocked.place] || ' ' || ids[blocked.place], ', ' ORDER BY blocked.place) FROM unnest(waiting) blocked (place))
        USING ERRCODE = 'object_not_in_prerequisite_state';
    END IF;
    FOREACH place IN ARRAY ready LOOP
      IF changed[place] OR EXISTS (SELECT 1 FROM unnest(outers, inners) edge (outer_place, inner_place)
        WHERE edge.outer_place = place AND changed[edge.inner_place]) THEN
        changed[place] := TRUE;
        root_table := tables[place];
        namespace_id := namespaces[place];
        id := ids[place];
        RETURN NEXT;
      END IF;
    END LOOP;
    waiting := ARRAY(SELECT blocked.place FROM unnest(waiting) blocked (place) WHERE blocked.place <> ALL (ready));
  END LOOP;
END
$$;"
    );
    owned_function(
        out,
        &format!("{PLAN}(TEXT, UUID, UUID)"),
        "authz_freezer",
        callers,
    );
}

/// Writes the publication of every root and the functions `connetto-server`
/// calls for it.
pub(super) fn forward(out: &mut String, roots: &[RootModel]) {
    let callers = reaching(roots);
    plan(out, roots, &callers);
    let open = "public.open_publication";
    push!(
        out,
        "\n-- Locks the roots a publication freezes in the order of their keys, then answers them in the order it freezes them.
CREATE FUNCTION {open}(published_table TEXT, published_namespace_id UUID, published_id UUID)
RETURNS TABLE (root_table TEXT, namespace_id UUID, id UUID)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  planned RECORD;
BEGIN
  PERFORM authz.refuse_repeatable_read();
  FOR planned IN SELECT found.namespace_id, found.id FROM {PLAN}(published_table, published_namespace_id, published_id) found
    UNION SELECT published_namespace_id, published_id ORDER BY 1, 2 LOOP
    PERFORM authz_private.lock_resource(planned.namespace_id, planned.id, 'ownable'::authz.resource_kind, 'writer'::authz.role, FALSE);
  END LOOP;
  -- A publication that held a lock before may have frozen some of them.
  RETURN QUERY SELECT * FROM {PLAN}(published_table, published_namespace_id, published_id);
END
$$;"
    );
    owned_function(
        out,
        &format!("{open}(TEXT, UUID, UUID)"),
        "authz_freezer",
        &callers,
    );
    let mut branches = String::new();
    for root in roots {
        let moves = if root.members.iter().any(|member| !member.pinned.is_empty()) {
            format!(
                "\n        PERFORM {}(planned.namespace_id, planned.id);",
                object(&root.name, "move_", "")
            )
        } else {
            String::new()
        };
        push!(
            branches,
            "      WHEN {} THEN{moves}\n        PERFORM {}(planned.namespace_id, planned.id);",
            literal(&root.name.1),
            object(&root.name, "freeze_", "")
        );
    }
    let publish = "public.connetto_publish";
    push!(
        out,
        "\n-- Publishes a live root of the named table with every changed root it uses, and answers its newest revision.
CREATE FUNCTION {publish}(root_table TEXT, live_namespace_id UUID, live_id UUID) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  planned RECORD;
BEGIN
  FOR planned IN SELECT * FROM {open}(root_table, live_namespace_id, live_id) LOOP
    CASE planned.root_table
{branches}      ELSE
        RAISE EXCEPTION '% is no table with forks', planned.root_table USING ERRCODE = 'invalid_parameter_value';
    END CASE;
  END LOOP;
  RETURN QUERY SELECT * FROM authz.newest_revision_of(live_namespace_id, live_id);
END
$$;"
    );
    granted_to(out, &format!("{publish}(TEXT, UUID, UUID)"), &callers);
}
