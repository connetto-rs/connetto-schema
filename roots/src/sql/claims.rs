//! Writes the check of each claimable table that no other editor holds the
//! ownable or fork of a written row.

use std::{collections::BTreeMap, fmt::Write as _};

use super::{has_conflicts, ident, inner, object, owned_function, relation};
use crate::{
    Finding,
    model::{Changed, Model, Name, Writes},
};

/// The roles whose writes a claim refuses. A foreign key action runs as the
/// owner of its table and passes.
const EDITORS: &str = "current_user IN ('authenticated', 'bot_installation', 'delegated')";

const PREFIX: &str = "held_";

/// The columns naming the owner of a row beside what callers write of it.
type Checked<'model> = ([&'model str; 2], Writes);

/// Every table a check guards, the conflict tables of the roots among them.
fn checked(model: &Model) -> BTreeMap<Name, Checked<'_>> {
    let conflicts = model
        .roots
        .iter()
        .flat_map(|root| &root.members)
        .filter(|member| has_conflicts(member))
        .map(|member| {
            let (schema, table) = &member.name;
            let writes = Writes {
                deleted: !member.callers.update.is_empty(),
                ..Writes::default()
            };
            (
                (schema.clone(), format!("{table}_conflicts")),
                (member.root_key.each_ref().map(String::as_str), writes),
            )
        });
    model
        .claimable
        .iter()
        .map(|table| {
            (
                table.name.clone(),
                (
                    table.owner.each_ref().map(String::as_str),
                    table.writes.clone(),
                ),
            )
        })
        .chain(conflicts)
        .filter(|(_, (_, writes))| writes.any())
        .collect()
}

/// A finding for each check whose name `PostgreSQL` would truncate, and for
/// each two tables whose checks would share one.
pub(crate) fn names(model: &Model) -> Vec<Finding> {
    let mut findings = Vec::new();
    let mut tables: Vec<String> = checked(model).into_keys().map(|(_, table)| table).collect();
    tables.sort_unstable();
    for same in tables.chunk_by(|left, right| left == right) {
        if same.len() > 1 {
            findings.push(Finding::SameName {
                name: same[0].clone(),
            });
        }
        let name = format!("{PREFIX}{}", same[0]);
        if name.len() > super::LONGEST_NAME {
            findings.push(Finding::LongName { name });
        }
    }
    findings
}

/// Whether another editor holds the owner of `row`.
fn held(row: &str, owner: [&str; 2]) -> String {
    let [namespace, id] = owner.map(ident);
    format!(
        "EXISTS (SELECT 1 FROM public.edit_claims claim
      WHERE claim.resource_namespace_id = {row}.{namespace} AND claim.resource_id = {row}.{id} AND claim.holding AND claim.expires_at > now()
        AND (claim.user_id IS DISTINCT FROM authz.user_id()
          OR claim.installation_namespace_id IS DISTINCT FROM authz.acting_installation_namespace_id()
          OR claim.installation_id IS DISTINCT FROM authz.acting_installation_id()))"
    )
}

/// The condition refusing a write, which reads each owner the row had or gets.
fn refused(owner: [&str; 2], writes: &Writes) -> String {
    let updated = !writes.updated.is_empty();
    let moved = writes
        .updated
        .iter()
        .any(|column| owner.contains(&column.name.as_str()));
    let mut conditions = Vec::new();
    if writes.deleted || moved {
        let guard = if updated && !moved {
            "TG_OP = 'DELETE' AND "
        } else if writes.inserted {
            "TG_OP <> 'INSERT' AND "
        } else {
            ""
        };
        conditions.push((guard, held("OLD", owner)));
    }
    if writes.inserted || updated {
        let guard = if writes.deleted {
            "TG_OP <> 'DELETE' AND "
        } else {
            ""
        };
        conditions.push((guard, held("NEW", owner)));
    }
    match conditions.as_slice() {
        [(guard, condition)] => format!("{guard}{condition}"),
        several => several
            .iter()
            .map(|(guard, condition)| format!("({guard}{condition})"))
            .collect::<Vec<_>>()
            .join("\n    OR "),
    }
}

/// The values of `columns` in `row`, as the update check compares them.
fn values(row: &str, columns: &[Changed]) -> String {
    let values: Vec<String> = columns
        .iter()
        .map(|column| {
            let value = format!("{row}.{}", ident(&column.name));
            if column.as_text {
                format!("{value}::TEXT")
            } else {
                value
            }
        })
        .collect();
    match values.as_slice() {
        [value] => value.clone(),
        several => format!("({})", several.join(", ")),
    }
}

pub(super) fn write(out: &mut String, model: &Model) {
    for (name, (owner, writes)) in checked(model) {
        let table = relation(&name);
        let function = object(&("authz_write".to_owned(), name.1.clone()), PREFIX, "");
        push!(
            out,
            "
-- Refuses a write under an ownable or a fork another editor holds.
-- It reads every claim, as an app whose list leaves out the claims is refused too.
CREATE FUNCTION {function}() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF {} THEN
    RAISE EXCEPTION 'another editor holds this resource' USING ERRCODE = 'object_in_use';
  END IF;
  RETURN NULL;
END
$$;",
            refused(owner, &writes)
        );
        owned_function(out, &format!("{function}()"), "authz_writer", "");
        let events: Vec<&str> = [(writes.inserted, "INSERT"), (writes.deleted, "DELETE")]
            .into_iter()
            .filter_map(|(written, event)| written.then_some(event))
            .collect();
        if !events.is_empty() {
            push!(
                out,
                "CREATE TRIGGER {} AFTER {} ON {table}
  FOR EACH ROW WHEN ({EDITORS}) EXECUTE FUNCTION {function}();",
                inner(&name.1, "held"),
                events.join(" OR "),
            );
        }
        if !writes.updated.is_empty() {
            push!(
                out,
                "CREATE TRIGGER {} AFTER UPDATE ON {table}
  FOR EACH ROW WHEN ({EDITORS}
    AND {} IS DISTINCT FROM {})
  EXECUTE FUNCTION {function}();",
                inner(&name.1, "update_held"),
                values("OLD", &writes.updated),
                values("NEW", &writes.updated),
            );
        }
    }
}
