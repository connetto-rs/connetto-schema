//! The authorization question a known statement asks, derived from its text
//! and its class alone, so that adding a query file needs no annotation for
//! `OpenFGA` to answer it.
//!
//! A read on one table asks whether the caller may see each row its filter
//! selects, judged by `Check` for a point read and by `StreamedListObjects`
//! intersected with those rows for a list or reach read. A write on one table
//! asks whether the caller may change each row it changes, judged on the
//! stored row and the row it produces.

use std::{
    collections::{BTreeMap, BTreeSet},
    fmt::Write as _,
    ops::ControlFlow,
};

use rls2fga::{
    parser::names::stored_ident_name,
    types::{ActionStatement, ColumnCommand},
};
use sqlparser::ast::{
    AssignmentTarget, Delete, Expr, FromTable, GroupByExpr, Ident, Insert, LimitClause, ObjectName,
    ObjectNamePart, OnConflict, OnConflictAction, OnInsert, OrderBy, OrderByKind, Query,
    SelectItem, SetExpr, Statement, TableFactor, TableObject, TableWithJoins, Update, Value, Visit,
    Visitor,
};

use crate::{queries::Class, sql};

/// What a write's question appends to it to return the rows it judges.
const STORED_AND_PRODUCED: &str = " RETURNING to_jsonb(old), to_jsonb(new)";

/// Why a statement has no question `OpenFGA` answers alone.
#[derive(Clone, Copy, Debug, PartialEq, Eq, thiserror::Error)]
pub enum Unmapped {
    #[error("sqlparser cannot parse it as one statement")]
    Unparsed,
    #[error("its class names another statement kind")]
    Class,
    #[error("it reads more than one plain table")]
    Relation,
    #[error("it nests a query")]
    Subquery,
    #[error("it projects something other than a column")]
    Projection,
    #[error("it has a clause the harness does not reapply over the judged rows")]
    Clause,
    #[error("it resolves a conflict other than by doing nothing on any key")]
    Conflict,
    #[error("it returns rows")]
    Returning,
    #[error("it assigns columns it does not name")]
    Columns,
}

/// The authorization question of one statement.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Question {
    /// The table or view the statement reads or writes, as written.
    pub table: String,
    pub action: ActionStatement,
    /// The columns the statement touches under each column command, as
    /// `PostgreSQL` folds their names.
    pub columns: BTreeMap<ColumnCommand, BTreeSet<String>>,
    /// The statement producing the rows the question judges, to run with
    /// row-level security bypassed in a transaction rolled back afterwards.
    /// A read returns each row its filter selects as one `jsonb` column, in
    /// the statement's order. A write returns the stored row and the row it
    /// produces of every row it changes, as two `jsonb` columns, each `NULL`
    /// where the write has no such row.
    pub rows: String,
    /// The number of judged rows a read answers at most, in the order of
    /// [`rows`](Self::rows).
    pub limit: Option<u64>,
}

impl Question {
    /// The question `statement` asks as a known query of `class`.
    ///
    /// # Errors
    ///
    /// Returns why the statement has no question of its own.
    pub fn of(class: Class, statement: &str) -> Result<Self, Unmapped> {
        let reads = matches!(class, Class::PointRead | Class::ListRead | Class::ReachRead);
        match sql::parse(statement).ok_or(Unmapped::Unparsed)? {
            Statement::Query(query) if reads => Self::read(&query),
            Statement::Insert(insert) if !reads => Self::insert(&insert, statement),
            Statement::Update(update) if !reads => Self::update(&update, statement),
            Statement::Delete(delete) if !reads => Self::delete(&delete, statement),
            _ => Err(Unmapped::Class),
        }
    }

    fn read(query: &Query) -> Result<Self, Unmapped> {
        let SetExpr::Select(select) = query.body.as_ref() else {
            return Err(Unmapped::Subquery);
        };
        if query.with.is_some() {
            return Err(Unmapped::Subquery);
        }
        let grouped = match &select.group_by {
            GroupByExpr::All(_) => true,
            GroupByExpr::Expressions(expressions, _) => !expressions.is_empty(),
        };
        if grouped
            || query.fetch.is_some()
            || select.distinct.is_some()
            || select.having.is_some()
            || select.into.is_some()
            || !select.named_window.is_empty()
        {
            return Err(Unmapped::Clause);
        }
        let [from] = select.from.as_slice() else {
            return Err(Unmapped::Relation);
        };
        let (table, range) = relation(from)?;
        let mut reads = Reads::default();
        for item in &select.projection {
            let SelectItem::UnnamedExpr(
                column @ (Expr::Identifier(_) | Expr::CompoundIdentifier(_)),
            ) = item
            else {
                return Err(Unmapped::Projection);
            };
            reads.add(column)?;
        }
        reads.add(&select.selection)?;
        let order = match &query.order_by {
            None => &[][..],
            Some(OrderBy {
                kind: OrderByKind::Expressions(order),
                ..
            }) => order.as_slice(),
            Some(_) => return Err(Unmapped::Clause),
        };
        for ordered in order {
            // A position names an output column the judged rows do not have.
            if matches!(ordered.expr, Expr::Value(_)) {
                return Err(Unmapped::Clause);
            }
            reads.add(&ordered.expr)?;
        }
        let mut rows = format!("SELECT to_jsonb({range}) FROM {from}");
        if let Some(selection) = &select.selection {
            let _ = write!(rows, " WHERE {selection}");
        }
        for (index, ordered) in order.iter().enumerate() {
            let separator = if index == 0 { " ORDER BY " } else { ", " };
            let _ = write!(rows, "{separator}{ordered}");
        }
        Ok(Self {
            table,
            action: if query.locks.is_empty() {
                ActionStatement::Select
            } else {
                ActionStatement::SelectForUpdate
            },
            columns: touched([(ColumnCommand::Select, reads.0)]),
            rows,
            limit: limit(query.limit_clause.as_ref())?,
        })
    }

    fn insert(insert: &Insert, statement: &str) -> Result<Self, Unmapped> {
        let TableObject::TableName(table) = &insert.table else {
            return Err(Unmapped::Relation);
        };
        if insert.returning.is_some() {
            return Err(Unmapped::Returning);
        }
        match &insert.on {
            None
            | Some(OnInsert::OnConflict(OnConflict {
                conflict_target: None,
                action: OnConflictAction::DoNothing,
            })) => {}
            Some(_) => return Err(Unmapped::Conflict),
        }
        if insert.columns.is_empty() || !insert.assignments.is_empty() {
            return Err(Unmapped::Columns);
        }
        if let Some(source) = &insert.source
            && let ControlFlow::Break(why) = source.visit(&mut Source::default())
        {
            return Err(why);
        }
        let assigned = insert
            .columns
            .iter()
            .map(column)
            .collect::<Result<_, _>>()?;
        Ok(Self {
            table: table.to_string(),
            action: ActionStatement::Insert,
            columns: touched([(ColumnCommand::Insert, assigned)]),
            rows: format!("{statement}{STORED_AND_PRODUCED}"),
            limit: None,
        })
    }

    /// The question of `update`, which `PostgreSQL` filters by the `SELECT`
    /// policies as well only where it reads a column.
    fn update(update: &Update, statement: &str) -> Result<Self, Unmapped> {
        if update.from.is_some() {
            return Err(Unmapped::Relation);
        }
        if update.returning.is_some() {
            return Err(Unmapped::Returning);
        }
        let (table, _) = relation(&update.table)?;
        let mut reads = Reads::default();
        let mut set = BTreeSet::new();
        for assignment in &update.assignments {
            match &assignment.target {
                AssignmentTarget::ColumnName(name) => {
                    set.insert(column(name)?);
                }
                AssignmentTarget::Tuple(names) => {
                    for name in names {
                        set.insert(column(name)?);
                    }
                }
            }
            reads.add(&assignment.value)?;
        }
        reads.add(&update.selection)?;
        Ok(Self {
            table,
            action: if reads.0.is_empty() {
                ActionStatement::UpdateWithoutWhere
            } else {
                ActionStatement::Update
            },
            columns: touched([
                (ColumnCommand::Select, reads.0),
                (ColumnCommand::Update, set),
            ]),
            rows: format!("{statement}{STORED_AND_PRODUCED}"),
            limit: None,
        })
    }

    fn delete(delete: &Delete, statement: &str) -> Result<Self, Unmapped> {
        if delete.returning.is_some() {
            return Err(Unmapped::Returning);
        }
        let (FromTable::WithFromKeyword(from) | FromTable::WithoutKeyword(from)) = &delete.from;
        let ([from], true, None) = (from.as_slice(), delete.tables.is_empty(), &delete.using)
        else {
            return Err(Unmapped::Relation);
        };
        let (table, _) = relation(from)?;
        let mut reads = Reads::default();
        reads.add(&delete.selection)?;
        Ok(Self {
            table,
            action: ActionStatement::Delete,
            columns: touched([(ColumnCommand::Select, reads.0)]),
            rows: format!("{statement}{STORED_AND_PRODUCED}"),
            limit: None,
        })
    }
}

/// The table `from` names as written, and the name its rows go by in the
/// statement.
fn relation(from: &TableWithJoins) -> Result<(String, Ident), Unmapped> {
    let TableFactor::Table {
        name,
        alias,
        args: None,
        sample,
        ..
    } = &from.relation
    else {
        return Err(Unmapped::Relation);
    };
    if !from.joins.is_empty() {
        return Err(Unmapped::Relation);
    }
    if sample.is_some() {
        return Err(Unmapped::Clause);
    }
    let range = match alias {
        Some(alias) => alias.name.clone(),
        None => match name.0.last() {
            Some(ObjectNamePart::Identifier(table)) => table.clone(),
            _ => return Err(Unmapped::Relation),
        },
    };
    Ok((name.to_string(), range))
}

/// The number of rows `clause` keeps, which must be a constant without an
/// offset.
fn limit(clause: Option<&LimitClause>) -> Result<Option<u64>, Unmapped> {
    let Some(clause) = clause else {
        return Ok(None);
    };
    let LimitClause::LimitOffset {
        limit,
        offset: None,
        limit_by,
    } = clause
    else {
        return Err(Unmapped::Clause);
    };
    if !limit_by.is_empty() {
        return Err(Unmapped::Clause);
    }
    match limit {
        None => Ok(None),
        Some(Expr::Value(value)) => match &value.value {
            Value::Null => Ok(None),
            Value::Number(number, _) => number.parse().map(Some).map_err(|_| Unmapped::Clause),
            _ => Err(Unmapped::Clause),
        },
        Some(_) => Err(Unmapped::Clause),
    }
}

/// The column `name` names, as `PostgreSQL` stores its name.
fn column(name: &ObjectName) -> Result<String, Unmapped> {
    match name.0.last() {
        Some(ObjectNamePart::Identifier(column)) => Ok(stored_ident_name(column).into_owned()),
        _ => Err(Unmapped::Unparsed),
    }
}

/// The columns of each command in `entries` that touches any.
fn touched<const N: usize>(
    entries: [(ColumnCommand, BTreeSet<String>); N],
) -> BTreeMap<ColumnCommand, BTreeSet<String>> {
    entries
        .into_iter()
        .filter(|(_, columns)| !columns.is_empty())
        .collect()
}

/// The columns the expressions it visits read, breaking on a nested query,
/// whose reads row-level security filters as a question of their own.
#[derive(Default)]
struct Reads(BTreeSet<String>);

impl Reads {
    fn add(&mut self, node: &impl Visit) -> Result<(), Unmapped> {
        match node.visit(self) {
            ControlFlow::Break(why) => Err(why),
            ControlFlow::Continue(()) => Ok(()),
        }
    }
}

impl Visitor for Reads {
    type Break = Unmapped;

    fn pre_visit_query(&mut self, _: &Query) -> ControlFlow<Unmapped> {
        ControlFlow::Break(Unmapped::Subquery)
    }

    fn pre_visit_expr(&mut self, expr: &Expr) -> ControlFlow<Unmapped> {
        let column = match expr {
            Expr::Identifier(column) => Some(column),
            Expr::CompoundIdentifier(parts) => parts.last(),
            _ => None,
        };
        if let Some(column) = column {
            self.0.insert(stored_ident_name(column).into_owned());
        }
        ControlFlow::Continue(())
    }
}

/// Breaks on a stored table or a nested query an `INSERT`'s source reads,
/// whose rows row-level security filters as a question of their own.
#[derive(Default)]
struct Source {
    queries: usize,
}

impl Visitor for Source {
    type Break = Unmapped;

    fn pre_visit_query(&mut self, _: &Query) -> ControlFlow<Unmapped> {
        self.queries += 1;
        if self.queries > 1 {
            ControlFlow::Break(Unmapped::Subquery)
        } else {
            ControlFlow::Continue(())
        }
    }

    fn pre_visit_table_factor(&mut self, factor: &TableFactor) -> ControlFlow<Unmapped> {
        if matches!(factor, TableFactor::Table { args: None, .. }) {
            ControlFlow::Break(Unmapped::Relation)
        } else {
            ControlFlow::Continue(())
        }
    }
}

#[cfg(test)]
mod tests {
    use std::path::PathBuf;

    use super::*;
    use crate::queries;

    fn columns(entries: &[(ColumnCommand, &[&str])]) -> BTreeMap<ColumnCommand, BTreeSet<String>> {
        entries
            .iter()
            .map(|(command, names)| {
                (
                    *command,
                    names.iter().map(|name| (*name).to_owned()).collect(),
                )
            })
            .collect()
    }

    #[test]
    fn a_point_read_judges_the_rows_its_filter_selects() {
        let question = Question::of(
            Class::PointRead,
            "SELECT role, \"Expires\" FROM grants WHERE Resource_Id = 'b' AND grants.grantee_id = 'c'",
        )
        .unwrap();
        assert_eq!(
            question,
            Question {
                table: "grants".to_owned(),
                action: ActionStatement::Select,
                columns: columns(&[(
                    ColumnCommand::Select,
                    &["Expires", "grantee_id", "resource_id", "role"]
                )]),
                rows: "SELECT to_jsonb(grants) FROM grants WHERE Resource_Id = 'b' AND grants.grantee_id = 'c'"
                    .to_owned(),
                limit: None,
            }
        );
    }

    #[test]
    fn a_list_read_keeps_its_order_and_reapplies_its_limit() {
        let question = Question::of(
            Class::ListRead,
            "SELECT id, table_name FROM platform_audit_events AS events ORDER BY at DESC LIMIT 50",
        )
        .unwrap();
        assert_eq!(
            question.rows,
            "SELECT to_jsonb(events) FROM platform_audit_events AS events ORDER BY at DESC"
        );
        assert_eq!(question.limit, Some(50));
        assert_eq!(
            question.columns,
            columns(&[(ColumnCommand::Select, &["at", "id", "table_name"])])
        );
    }

    #[test]
    fn a_locking_read_is_judged_as_the_update_policies_filter_it() {
        let question = Question::of(
            Class::PointRead,
            "SELECT id FROM resources WHERE id = 'a' FOR UPDATE",
        )
        .unwrap();
        assert_eq!(question.action, ActionStatement::SelectForUpdate);
        assert_eq!(
            question.rows,
            "SELECT to_jsonb(resources) FROM resources WHERE id = 'a'"
        );
    }

    #[test]
    fn an_update_reads_its_filter_and_values_and_sets_its_targets() {
        let statement = "UPDATE resources SET archived_at = now(), writers_can_share = NOT archived WHERE id = 'b'";
        let question = Question::of(Class::SingleRowWrite, statement).unwrap();
        assert_eq!(
            question,
            Question {
                table: "resources".to_owned(),
                action: ActionStatement::Update,
                columns: columns(&[
                    (ColumnCommand::Select, &["archived", "id"]),
                    (ColumnCommand::Update, &["archived_at", "writers_can_share"]),
                ]),
                rows: format!("{statement} RETURNING to_jsonb(old), to_jsonb(new)"),
                limit: None,
            }
        );
    }

    #[test]
    fn an_update_choosing_no_rows_reads_no_select_policy() {
        let question = Question::of(
            Class::BulkWrite,
            "UPDATE resources SET writers_can_share = TRUE",
        )
        .unwrap();
        assert_eq!(question.action, ActionStatement::UpdateWithoutWhere);
        assert_eq!(
            question.columns,
            columns(&[(ColumnCommand::Update, &["writers_can_share"])])
        );
    }

    #[test]
    fn an_insert_assigns_its_column_list_and_reads_nothing_of_the_table() {
        let statement = "INSERT INTO resources (namespace_id, id, kind) SELECT 'a', gen_random_uuid(), 'folder' FROM generate_series(1, 50) AS step ON CONFLICT DO NOTHING";
        let question = Question::of(Class::BulkWrite, statement).unwrap();
        assert_eq!(
            question,
            Question {
                table: "resources".to_owned(),
                action: ActionStatement::Insert,
                columns: columns(&[(ColumnCommand::Insert, &["id", "kind", "namespace_id"])]),
                rows: format!("{statement} RETURNING to_jsonb(old), to_jsonb(new)"),
                limit: None,
            }
        );
    }

    #[test]
    fn a_delete_reads_its_filter() {
        let question = Question::of(
            Class::BulkWrite,
            "DELETE FROM resources WHERE namespace_id = 'a' AND id = 'b'",
        )
        .unwrap();
        assert_eq!(question.action, ActionStatement::Delete);
        assert_eq!(
            question.columns,
            columns(&[(ColumnCommand::Select, &["id", "namespace_id"])])
        );
    }

    fn assert_unmapped(class: Class, cases: &[(&str, Unmapped)]) {
        for (statement, why) in cases {
            assert_eq!(Question::of(class, statement), Err(*why), "{statement}");
        }
    }

    #[test]
    fn a_read_outside_one_table_has_no_question() {
        assert_unmapped(
            Class::ListRead,
            &[
                ("SELECT id FROM resources; SELECT 1", Unmapped::Unparsed),
                ("DELETE FROM resources", Unmapped::Class),
                (
                    "SELECT r.id FROM resources AS r JOIN grants AS g ON g.resource_id = r.id",
                    Unmapped::Relation,
                ),
                ("SELECT id FROM resources, grants", Unmapped::Relation),
                (
                    "SELECT id FROM generate_series(1, 2) AS id",
                    Unmapped::Relation,
                ),
                (
                    "SELECT id FROM resources WHERE id IN (SELECT resource_id FROM grants)",
                    Unmapped::Subquery,
                ),
                (
                    "WITH chosen AS (SELECT id FROM resources) SELECT id FROM chosen",
                    Unmapped::Subquery,
                ),
                (
                    "SELECT id FROM resources UNION SELECT id FROM grants",
                    Unmapped::Subquery,
                ),
                ("SELECT count(*) FROM resources", Unmapped::Projection),
                ("SELECT * FROM resources", Unmapped::Projection),
                ("SELECT id AS key FROM resources", Unmapped::Projection),
                ("SELECT DISTINCT kind FROM resources", Unmapped::Clause),
                ("SELECT kind FROM resources GROUP BY kind", Unmapped::Clause),
                ("SELECT id FROM resources ORDER BY 1", Unmapped::Clause),
                (
                    "SELECT id FROM resources LIMIT 5 OFFSET 5",
                    Unmapped::Clause,
                ),
            ],
        );
    }

    #[test]
    fn a_write_outside_one_table_has_no_question() {
        assert_unmapped(
            Class::SingleRowWrite,
            &[
                ("SELECT id FROM resources", Unmapped::Class),
                (
                    "UPDATE resources SET kind = 'folder' FROM grants WHERE grants.resource_id = resources.id",
                    Unmapped::Relation,
                ),
                (
                    "INSERT INTO grants (id) VALUES ('a') ON CONFLICT (id) DO NOTHING",
                    Unmapped::Conflict,
                ),
                (
                    "INSERT INTO grants (id) VALUES ('a') ON CONFLICT (id) DO UPDATE SET role = 'reader'",
                    Unmapped::Conflict,
                ),
                (
                    "DELETE FROM grants WHERE id = 'a' RETURNING id",
                    Unmapped::Returning,
                ),
                (
                    "INSERT INTO grants (resource_id) SELECT id FROM resources",
                    Unmapped::Relation,
                ),
                (
                    "INSERT INTO grants (resource_id) SELECT (SELECT id FROM resources LIMIT 1)",
                    Unmapped::Subquery,
                ),
                ("INSERT INTO grants VALUES ('a')", Unmapped::Columns),
            ],
        );
    }

    /// Every known query asks a question, so that `OpenFGA` times each one.
    #[test]
    fn every_known_query_asks_a_question() {
        let directory = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("queries");
        for query in queries::read_all(&[directory]).unwrap() {
            let mut statement = String::new();
            for (index, part) in query.template.split(['{', '}']).enumerate() {
                statement.push_str(if index % 2 == 1 { "'anchor'" } else { part });
            }
            if let Err(why) = Question::of(query.class, &statement) {
                panic!("{}: {why}", query.name);
            }
        }
    }
}
