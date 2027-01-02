//! Writes what keeps the stored states of co-edited texts beside their texts.
//!
//! A state follows its text into a fork and a proposal, and back on refresh
//! and acceptance. It holds deleted text, so a caller gets none of a live row
//! they do not write.

use std::fmt::Write as _;

use super::{ident, inner, literal, object, owned_function, relation};
use crate::model::{CO_EDITED_TEXT, Claimable, Member, ROW, RootModel};

/// The co-edited columns of a root, each beside its table.
fn fields(root: &RootModel) -> impl Iterator<Item = (&Member, &str)> {
    root.members.iter().flat_map(|member| {
        member
            .columns
            .iter()
            .filter(|column| column.data_type == CO_EDITED_TEXT)
            .map(move |column| (member, column.name.as_str()))
    })
}

/// Whether the root holds co-edited columns.
pub(crate) fn has_states(root: &RootModel) -> bool {
    fields(root).next().is_some()
}

/// The columns naming the row of a state under another copy. A row that is the
/// resource itself takes the key of the copy, and every other row keeps its own.
fn row_under(root: &RootModel, namespace: &str, id: &str) -> [String; 2] {
    let mut tables: Vec<String> = fields(root)
        .filter(|(member, _)| member.rest.is_empty())
        .map(|(member, _)| format!("({}, {})", literal(&member.name.0), literal(&member.name.1)))
        .collect();
    tables.dedup();
    let of = |kept: &str, taken: &str| {
        if tables.is_empty() {
            return format!("stored.{kept}");
        }
        format!(
            "CASE WHEN (stored.table_schema, stored.table_name) IN ({}) THEN {taken} ELSE stored.{kept} END",
            tables.join(", ")
        )
    };
    [of("row_namespace_id", namespace), of("row_id", id)]
}

/// The statement copying the states of a row to its fork or proposal, for a
/// root with co-edited columns.
pub(super) fn copied(root: &RootModel) -> Option<String> {
    if !has_states(root) {
        return None;
    }
    let [row_namespace, row_id] = row_under(root, "target_namespace_id", "target_id");
    Some(format!(
        "INSERT INTO public.co_edited_states (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id,
    row_namespace_id, row_id, table_schema, table_name, column_name, state, live_updated_at)
  SELECT target_namespace_id, target_id, target_kind, stored.organization_namespace_id, stored.organization_id,
    {row_namespace},
    {row_id},
    stored.table_schema, stored.table_name, stored.column_name, stored.state,
    CASE WHEN stored.resource_kind = 'ownable'::authz.resource_kind THEN stored.updated_at ELSE stored.live_updated_at END
  FROM public.co_edited_states stored WHERE stored.resource_namespace_id = source_namespace_id AND stored.resource_id = source_id
    AND (target_kind = 'proposal'::authz.resource_kind
      OR (target_kind = 'fork'::authz.resource_kind AND EXISTS (SELECT 1 FROM public.resources held
        WHERE held.namespace_id = source_namespace_id AND held.id = source_id AND authz_private.caller_holds(held, 'writer'::authz.role))))"
    ))
}

/// The key of the lock on the first states of a resource.
fn first_states(namespace: &str, id: &str) -> String {
    format!("hashtextextended('first states of ' || {namespace}::TEXT || ' ' || {id}::TEXT, 0)")
}

/// Holds back the insertion of a state while a merge that may bring the same
/// one runs. The trigger fires before the row exists, so the waiting editor
/// holds nothing the merge needs.
pub(super) fn gate(out: &mut String, roots: &[RootModel]) {
    if !roots.iter().any(has_states) {
        return;
    }
    push!(
        out,
        "
-- Makes an editor who stores the first state of a text and a merge into its resource wait for each other.
CREATE FUNCTION authz_write.wait_for_merge() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM pg_advisory_xact_lock_shared({});
  RETURN NEW;
END
$$;
REVOKE EXECUTE ON FUNCTION authz_write.wait_for_merge() FROM PUBLIC, authenticated;
CREATE TRIGGER co_edited_states_wait_for_merge BEFORE INSERT ON public.co_edited_states
  FOR EACH ROW EXECUTE FUNCTION authz_write.wait_for_merge();",
        first_states("NEW.resource_namespace_id", "NEW.resource_id"),
    );
}

/// Locks the states of a resource before its texts, in the order its editors
/// write them. The lock on its first states comes before those on the rows,
/// which then include the states it waited for.
pub(super) fn lock(root: &RootModel, namespace: &str, id: &str) -> String {
    if !has_states(root) {
        return String::new();
    }
    format!(
        "\n  PERFORM pg_advisory_xact_lock({});
  PERFORM 1 FROM public.co_edited_states stored
  WHERE stored.resource_namespace_id = {namespace} AND stored.resource_id = {id} FOR UPDATE;",
        first_states(namespace, id)
    )
}

/// The merge a state follows.
#[derive(Clone, Copy, PartialEq, Eq)]
pub(super) enum Merge {
    /// A proposal into its live row.
    Accept,
    /// A live row into its fork.
    Refresh,
}

/// Carries over the state of each text a finished merge took, for a caller
/// who writes the live row. Each side is the namespace and id of its root.
pub(super) fn carried(
    root: &RootModel,
    merge: Merge,
    live: [&str; 2],
    ours: [&str; 2],
    theirs: [&str; 2],
    base: [&str; 2],
) -> String {
    let taken: Vec<String> = fields(root)
        .map(|(member, column)| {
            let under = |side: &str, [namespace, id]: [&str; 2]| {
                let mut conditions = vec![
                    format!("{side}.{} = {namespace}", ident(&member.root_key[0])),
                    format!("{side}.{} = {id}", ident(&member.root_key[1])),
                ];
                if !member.rest.is_empty() {
                    let [row_namespace, row_id] = ROW;
                    conditions.push(format!("{side}.{row_namespace} = stored.row_namespace_id"));
                    conditions.push(format!("{side}.{row_id} = stored.row_id"));
                }
                conditions.join(" AND ")
            };
            let text = |side: &str| member.comparable(column, format!("{side}.{}", ident(column)));
            let table = relation(&member.name);
            format!(
                "(stored.table_schema = {} AND stored.table_name = {} AND stored.column_name = {}
        AND EXISTS (SELECT 1 FROM {table} ours, {table} theirs
          WHERE {} AND {}
            AND {} IS NOT DISTINCT FROM {}
            AND NOT EXISTS (SELECT 1 FROM {table} base
              WHERE {} AND {} IS NOT DISTINCT FROM {})))",
                literal(&member.name.0),
                literal(&member.name.1),
                literal(column),
                under("ours", ours),
                under("theirs", theirs),
                text("ours"),
                text("theirs"),
                under("base", base),
                text("base"),
                text("theirs"),
            )
        })
        .collect();
    if taken.is_empty() {
        return String::new();
    }
    let taken = taken.join("\n      OR ");
    let [row_namespace, row_id] = row_under(root, ours[0], ours[1]);
    // A live state the proposal's does not contain keeps its versions, and a save meanwhile is read again here.
    let (kind, contained, guard) = match merge {
        Merge::Accept => (
            "ownable",
            "NULL",
            "\n      AND held.updated_at = stored.live_updated_at",
        ),
        Merge::Refresh => ("fork", "stored.updated_at", ""),
    };
    format!(
        "  IF EXISTS (SELECT 1 FROM public.resources resource WHERE resource.namespace_id = {live_namespace} AND resource.id = {live_id}
    AND authz_private.caller_holds(resource, 'writer'::authz.role)) THEN
    UPDATE public.co_edited_states held SET state = stored.state, live_updated_at = {contained}
    FROM public.co_edited_states stored
    WHERE stored.resource_namespace_id = {theirs_namespace} AND stored.resource_id = {theirs_id}
      AND held.resource_namespace_id = {ours_namespace} AND held.resource_id = {ours_id}
      AND held.table_schema = stored.table_schema AND held.table_name = stored.table_name AND held.column_name = stored.column_name
      AND held.row_namespace_id = {row_namespace}
      AND held.row_id = {row_id}{guard}
      AND ({taken});
    INSERT INTO public.co_edited_states (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id,
      row_namespace_id, row_id, table_schema, table_name, column_name, state, live_updated_at)
    SELECT {ours_namespace}, {ours_id}, '{kind}'::authz.resource_kind, stored.organization_namespace_id, stored.organization_id,
      {row_namespace},
      {row_id},
      stored.table_schema, stored.table_name, stored.column_name, stored.state, {contained}
    FROM public.co_edited_states stored
    WHERE stored.resource_namespace_id = {theirs_namespace} AND stored.resource_id = {theirs_id}
      AND ({taken})
    ON CONFLICT DO NOTHING;
  END IF;\n",
        live_namespace = live[0],
        live_id = live[1],
        ours_namespace = ours[0],
        ours_id = ours[1],
        theirs_namespace = theirs[0],
        theirs_id = theirs[1],
    )
}

/// Ties each state to its field, where `found` says whether `NEW` names one.
pub(super) fn write(out: &mut String, tables: &[&Claimable], found: &str) {
    push!(
        out,
        "
GRANT SELECT, INSERT, UPDATE (state, live_updated_at) ON public.co_edited_states TO authz_freezer;
GRANT SELECT, DELETE ON public.co_edited_states TO authz_writer;

-- Refuses a state whose resource holds no such field once its transaction ends, as a client may write it before the row.
CREATE FUNCTION authz_write.check_stored_field() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.co_edited_states stored
    WHERE stored.resource_namespace_id = NEW.resource_namespace_id AND stored.resource_id = NEW.resource_id
      AND stored.row_namespace_id = NEW.row_namespace_id AND stored.row_id = NEW.row_id
      AND stored.table_schema = NEW.table_schema AND stored.table_name = NEW.table_name AND stored.column_name = NEW.column_name)
    AND NOT (
    {found}) THEN
    RAISE EXCEPTION 'the resource of the state holds no such field' USING ERRCODE = 'foreign_key_violation';
  END IF;
  RETURN NULL;
END
$$;
REVOKE EXECUTE ON FUNCTION authz_write.check_stored_field() FROM PUBLIC, authenticated;
CREATE CONSTRAINT TRIGGER co_edited_states_check_field AFTER INSERT ON public.co_edited_states
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION authz_write.check_stored_field();"
    );
    for table in tables {
        let (schema, name) = &table.name;
        // As long as the name of the check of its table, so that check's findings cover it.
        let function = object(&("authz_write".to_owned(), name.clone()), "text_", "");
        let [namespace, id] = table.owner.each_ref().map(|column| ident(column));
        let [row_namespace, row_id] = ROW;
        push!(
            out,
            "
-- Deletes the states of the texts of a deleted row, which no foreign key ties to it.
CREATE FUNCTION {function}() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  DELETE FROM public.co_edited_states
  WHERE resource_namespace_id = OLD.{namespace} AND resource_id = OLD.{id}
    AND row_namespace_id = OLD.{row_namespace} AND row_id = OLD.{row_id} AND table_schema = {} AND table_name = {};
  RETURN NULL;
END
$$;",
            literal(schema),
            literal(name),
        );
        owned_function(out, &format!("{function}()"), "authz_writer", "");
        push!(
            out,
            "CREATE TRIGGER {} AFTER DELETE ON {}
  FOR EACH ROW EXECUTE FUNCTION {function}();",
            inner(name, "delete_states"),
            relation(&table.name),
        );
    }
}
