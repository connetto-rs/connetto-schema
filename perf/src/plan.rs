//! Readers of `EXPLAIN (FORMAT JSON)` plans.

use std::collections::BTreeSet;

use serde_json::Value;

/// Every plan node in `plan`, outermost first.
fn nodes(plan: &Value) -> Vec<&serde_json::Map<String, Value>> {
    let mut found = Vec::new();
    let mut pending = vec![plan];
    while let Some(value) = pending.pop() {
        match value {
            Value::Array(items) => pending.extend(items.iter().rev()),
            Value::Object(fields) => {
                if fields.contains_key("Node Type") {
                    found.push(fields);
                }
                pending.extend(fields.values());
            }
            _ => {}
        }
    }
    found
}

/// A count of `node`, fractional where PostgreSQL 18 averages rows over loops.
fn count(node: &serde_json::Map<String, Value>, field: &str) -> f64 {
    node.get(field).and_then(Value::as_f64).unwrap_or_default()
}

/// The rows a node returned over all its loops.
fn rows(node: &serde_json::Map<String, Value>) -> f64 {
    count(node, "Actual Rows") * count(node, "Actual Loops")
}

/// The shared buffers the statement hit or read, helpers included.
#[must_use]
pub fn buffers(plan: &Value) -> Option<u64> {
    let top = plan.get(0)?.get("Plan")?;
    let blocks = |field: &str| top.get(field).and_then(Value::as_u64);
    Some(blocks("Shared Hit Blocks")? + blocks("Shared Read Blocks")?)
}

/// Every node of `plan` as its type and the relation or function it reads.
#[must_use]
pub fn shape(plan: &Value) -> Vec<String> {
    nodes(plan).into_iter().map(describe).collect()
}

fn describe(node: &serde_json::Map<String, Value>) -> String {
    let kind = node
        .get("Node Type")
        .and_then(Value::as_str)
        .unwrap_or_default();
    ["Relation Name", "Function Name", "Index Name", "CTE Name"]
        .iter()
        .find_map(|field| node.get(*field).and_then(Value::as_str))
        .map_or_else(|| kind.to_owned(), |target| format!("{kind} on {target}"))
}

/// The names of the relations `plan` scans, unqualified as plans without
/// `VERBOSE` give them.
#[must_use]
pub fn scanned(plan: &Value) -> BTreeSet<String> {
    nodes(plan)
        .into_iter()
        .filter_map(|node| {
            node.get("Relation Name")
                .and_then(Value::as_str)
                .map(str::to_owned)
        })
        .collect()
}

/// Whether an init plan or subplan of `plan` never ran.
#[must_use]
pub fn skipped_subplans(plan: &Value) -> bool {
    nodes(plan).into_iter().any(|node| {
        matches!(
            node.get("Parent Relationship").and_then(Value::as_str),
            Some("InitPlan" | "SubPlan")
        ) && node.get("Actual Loops").is_some()
            && count(node, "Actual Loops") < 1.0
    })
}

/// The scan node that returned the most rows over all its loops, named by
/// node type and relation or function.
#[must_use]
pub fn heaviest_scan(plan: &Value) -> Option<String> {
    nodes(plan)
        .into_iter()
        .filter(|node| {
            node.get("Node Type")
                .and_then(Value::as_str)
                .is_some_and(|kind| kind.ends_with("Scan"))
        })
        .max_by(|left, right| {
            let weight = |node: &serde_json::Map<String, Value>| {
                rows(node) + count(node, "Rows Removed by Filter")
            };
            weight(left).total_cmp(&weight(right))
        })
        .map(|node| format!("{}, {:.0} rows", describe(node), rows(node)))
}

/// Every node of `plan` whose filter compares each row it examines with an
/// init plan's array element by element, with the rows it examined over all
/// its loops.
#[must_use]
pub fn array_walks(plan: &Value) -> Vec<(String, f64)> {
    nodes(plan)
        .into_iter()
        .filter_map(|node| {
            let walked = [
                ("Filter", "Rows Removed by Filter"),
                ("Join Filter", "Rows Removed by Join Filter"),
            ]
            .into_iter()
            .find(|(filter, _)| {
                node.get(*filter)
                    .and_then(Value::as_str)
                    .is_some_and(|text| {
                        text.contains("ANY ((InitPlan") || text.contains("ALL ((InitPlan")
                    })
            })?;
            let examined =
                (count(node, "Actual Rows") + count(node, walked.1)) * count(node, "Actual Loops");
            Some((describe(node), examined))
        })
        .collect()
}

/// Every transition table `plan` rescans once per row of a nested loop's
/// outer side, by name, with the rows it returned over all its loops.
#[must_use]
pub fn transition_loops(plan: &Value) -> Vec<(String, f64)> {
    nodes(plan)
        .into_iter()
        .filter(|node| node.get("Node Type").and_then(Value::as_str) == Some("Nested Loop"))
        .filter_map(|node| node.get("Plans")?.as_array())
        .flatten()
        .filter_map(Value::as_object)
        .filter(|child| {
            child.get("Parent Relationship").and_then(Value::as_str) == Some("Inner")
                && child.get("Node Type").and_then(Value::as_str) == Some("Named Tuplestore Scan")
                && count(child, "Actual Loops") > 1.0
        })
        .map(|child| {
            let name = child
                .get("Tuplestore Name")
                .and_then(Value::as_str)
                .unwrap_or_default();
            (name.to_owned(), rows(child))
        })
        .collect()
}

/// The operation, the unqualified target table and the rows fed to it of a
/// plan topped by `ModifyTable`.
#[must_use]
pub fn written(plan: &Value) -> Option<(&str, &str, f64)> {
    let top = plan.get(0)?.get("Plan")?.as_object()?;
    if top.get("Node Type")?.as_str()? != "ModifyTable" {
        return None;
    }
    let fed = top
        .get("Plans")?
        .as_array()?
        .iter()
        .filter_map(Value::as_object)
        .find(|child| child.get("Parent Relationship").and_then(Value::as_str) == Some("Outer"))
        .map(rows)?;
    Some((
        top.get("Operation")?.as_str()?,
        top.get("Relation Name")?.as_str()?,
        fed,
    ))
}

#[cfg(test)]
mod tests {
    use super::{
        array_walks, buffers, heaviest_scan, scanned, shape, skipped_subplans, transition_loops,
        written,
    };

    #[test]
    fn plans_are_read_for_relations_skipped_subplans_and_the_heaviest_scan() {
        let plan = serde_json::json!([{"Plan": {
            "Node Type": "Nested Loop", "Actual Rows": 3.0, "Actual Loops": 1.0,
            "Shared Hit Blocks": 40, "Shared Read Blocks": 2,
            "Plans": [
                {"Node Type": "Seq Scan", "Relation Name": "teams", "Actual Rows": 2.0, "Actual Loops": 1.0},
                {"Node Type": "Index Scan", "Relation Name": "resources", "Actual Rows": 0.4, "Actual Loops": 10000.0},
                {"Node Type": "Function Scan", "Function Name": "organization_kinds_with", "Parent Relationship": "InitPlan",
                  "Actual Rows": 0.0, "Actual Loops": 0.0}
            ]
        }}]);
        assert_eq!(
            scanned(&plan).into_iter().collect::<Vec<_>>(),
            ["resources", "teams"]
        );
        assert!(skipped_subplans(&plan));
        assert_eq!(
            heaviest_scan(&plan).as_deref(),
            Some("Index Scan on resources, 4000 rows")
        );
        assert_eq!(buffers(&plan), Some(42));
        assert_eq!(
            shape(&plan),
            [
                "Nested Loop",
                "Seq Scan on teams",
                "Index Scan on resources",
                "Function Scan on organization_kinds_with"
            ]
        );
    }

    #[test]
    fn array_walks_are_found_in_filters_with_the_rows_they_examine() {
        let plan = serde_json::json!([{"Plan": {
            "Node Type": "Seq Scan", "Relation Name": "resources",
            "Filter": "((kind = 'ownable') OR (id = ANY ((InitPlan 5).col1)))",
            "Actual Rows": 3.0, "Rows Removed by Filter": 97.0, "Actual Loops": 2.0,
            "Plans": [
                {"Node Type": "Index Scan", "Relation Name": "teams",
                  "Index Cond": "(id = ANY ((InitPlan 1).col1))", "Actual Rows": 5.0, "Actual Loops": 1.0},
                {"Node Type": "Seq Scan", "Relation Name": "grants",
                  "Filter": "(ANY ((grantee_id = (hashed SubPlan 2).col1)))",
                  "Actual Rows": 10.0, "Rows Removed by Filter": 90.0, "Actual Loops": 1.0},
                {"Node Type": "Nested Loop", "Join Filter": "(team.id <> ALL ((InitPlan 3).col1))",
                  "Actual Rows": 1.0, "Rows Removed by Join Filter": 1.0, "Actual Loops": 1.0}
            ]
        }}]);
        assert_eq!(
            array_walks(&plan),
            [
                ("Seq Scan on resources".to_owned(), 200.0),
                ("Nested Loop".to_owned(), 2.0)
            ]
        );
    }

    #[test]
    fn writes_report_their_operation_table_and_the_rows_fed_to_it() {
        let plan = serde_json::json!([{"Plan": {
            "Node Type": "ModifyTable", "Operation": "Update", "Relation Name": "resources",
            "Actual Rows": 0.0, "Actual Loops": 1.0,
            "Plans": [
                {"Node Type": "Function Scan", "Parent Relationship": "InitPlan",
                  "Actual Rows": 500.0, "Actual Loops": 1.0},
                {"Node Type": "Index Scan", "Parent Relationship": "Outer",
                  "Actual Rows": 100.0, "Actual Loops": 2.0}
            ]
        }}]);
        assert_eq!(written(&plan), Some(("Update", "resources", 200.0)));
        let read = serde_json::json!([{"Plan": {
            "Node Type": "Seq Scan", "Relation Name": "resources", "Actual Rows": 3.0, "Actual Loops": 1.0
        }}]);
        assert_eq!(written(&read), None);
    }

    #[test]
    fn transition_tables_rescanned_per_outer_row_are_found() {
        let joined = |loops: f64| {
            serde_json::json!({"Query Text": "INSERT INTO audit_events SELECT ...", "Plan": {
                "Node Type": "Nested Loop", "Actual Rows": 0.0, "Actual Loops": 1.0,
                "Plans": [
                    {"Node Type": "Named Tuplestore Scan", "Tuplestore Name": "old_rows",
                      "Parent Relationship": "Outer", "Actual Rows": loops, "Actual Loops": 1.0},
                    {"Node Type": "Named Tuplestore Scan", "Tuplestore Name": "new_rows",
                      "Parent Relationship": "Inner", "Actual Rows": loops, "Actual Loops": loops}
                ]
            }})
        };
        assert_eq!(
            transition_loops(&joined(200.0)),
            [("new_rows".to_owned(), 40_000.0)]
        );
        assert_eq!(transition_loops(&joined(1.0)), []);
    }
}
