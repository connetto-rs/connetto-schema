//! Statement rewrites on the `sqlparser` syntax tree that make a statement
//! return the same rows on both sides, list the functions it calls, and
//! reduce it while an oracle holds.

use std::{collections::BTreeSet, ops::ControlFlow};

use sqlparser::{
    ast::{
        BinaryOperator, Expr, GroupByExpr, InTarget, Query, SetExpr, Statement, TableFactor,
        TableSampleKind, TableSampleSeed, TableSampleSeedModifier, Value, Visit, VisitMut, Visitor,
        VisitorMut,
    },
    dialect::PostgreSqlDialect,
    parser::Parser,
};

use crate::error::Error;

fn parse(text: &str) -> Option<Statement> {
    let mut statements = Parser::parse_sql(&PostgreSqlDialect {}, text).ok()?;
    (statements.len() == 1).then(|| statements.remove(0))
}

/// `text` without `LIMIT`, `OFFSET` and `FETCH` and with every `TABLESAMPLE`
/// drawn `REPEATABLE (0)`, or `None` when `sqlparser` cannot parse it.
#[must_use]
pub fn comparable(text: &str) -> Option<String> {
    struct Pin(bool);
    impl VisitorMut for Pin {
        type Break = ();
        fn pre_visit_query(&mut self, query: &mut Query) -> ControlFlow<()> {
            if query.limit_clause.take().is_some() | query.fetch.take().is_some() {
                self.0 = true;
            }
            ControlFlow::Continue(())
        }
        fn pre_visit_table_factor(&mut self, factor: &mut TableFactor) -> ControlFlow<()> {
            if let TableFactor::Table {
                sample:
                    Some(
                        TableSampleKind::BeforeTableAlias(sample)
                        | TableSampleKind::AfterTableAlias(sample),
                    ),
                ..
            } = factor
            {
                sample.seed = Some(TableSampleSeed {
                    modifier: TableSampleSeedModifier::Repeatable,
                    value: Value::Number("0".to_owned(), false).into(),
                });
                self.0 = true;
            }
            ControlFlow::Continue(())
        }
    }
    let mut statement = parse(text)?;
    let mut pin = Pin(false);
    let _ = VisitMut::visit(&mut statement, &mut pin);
    Some(if pin.0 {
        statement.to_string()
    } else {
        text.to_owned()
    })
}

/// The lowercased unqualified names of the functions `text` calls, or `None`
/// when `sqlparser` cannot parse it.
#[must_use]
pub fn functions(text: &str) -> Option<BTreeSet<String>> {
    struct Names(BTreeSet<String>);
    impl Visitor for Names {
        type Break = ();
        fn pre_visit_expr(&mut self, expr: &Expr) -> ControlFlow<()> {
            if let Expr::Function(function) = expr
                && let Some(name) = function.name.0.last().and_then(|part| part.as_ident())
            {
                self.0.insert(name.value.to_lowercase());
            }
            ControlFlow::Continue(())
        }
    }
    let statement = parse(text)?;
    let mut names = Names(BTreeSet::new());
    let _ = Visit::visit(&statement, &mut names);
    Some(names.0)
}

#[derive(Clone, Copy, Debug)]
enum Edit {
    Cte,
    From,
    Join,
    Subquery,
    Where,
    Conjunct { keep_left: bool },
    GroupBy,
    Having,
    Distinct,
    OrderBy,
    Projection,
    Returning,
}

const EDITS: [Edit; 13] = [
    Edit::Cte,
    Edit::From,
    Edit::Join,
    Edit::Subquery,
    Edit::Where,
    Edit::Conjunct { keep_left: true },
    Edit::Conjunct { keep_left: false },
    Edit::GroupBy,
    Edit::Having,
    Edit::Distinct,
    Edit::OrderBy,
    Edit::Projection,
    Edit::Returning,
];

/// Applies `edit` at its `target`-th site in visiting order and stops.
struct Editor {
    edit: Edit,
    target: usize,
    seen: usize,
}

impl Editor {
    fn at_target(&mut self) -> bool {
        self.seen += 1;
        self.seen - 1 == self.target
    }

    fn remove<T>(&mut self, items: &mut Vec<T>, keep: usize) -> ControlFlow<()> {
        if items.len() > keep {
            if let Some(position) = self
                .target
                .checked_sub(self.seen)
                .filter(|position| *position < items.len())
            {
                items.remove(position);
                return ControlFlow::Break(());
            }
            self.seen += items.len();
        }
        ControlFlow::Continue(())
    }

    fn clear<T>(&mut self, item: &mut Option<T>) -> ControlFlow<()> {
        if item.is_some() && self.at_target() {
            *item = None;
            return ControlFlow::Break(());
        }
        ControlFlow::Continue(())
    }
}

impl VisitorMut for Editor {
    type Break = ();

    fn pre_visit_statement(&mut self, statement: &mut Statement) -> ControlFlow<()> {
        if !matches!(self.edit, Edit::Returning) {
            return ControlFlow::Continue(());
        }
        match statement {
            Statement::Insert(insert) => self.clear(&mut insert.returning),
            Statement::Update(update) => self.clear(&mut update.returning),
            Statement::Delete(delete) => self.clear(&mut delete.returning),
            _ => ControlFlow::Continue(()),
        }
    }

    fn pre_visit_query(&mut self, query: &mut Query) -> ControlFlow<()> {
        match self.edit {
            Edit::Cte => {
                if let Some(with) = &mut query.with {
                    let flow = self.remove(&mut with.cte_tables, 0);
                    if with.cte_tables.is_empty() {
                        query.with = None;
                    }
                    return flow;
                }
                return ControlFlow::Continue(());
            }
            Edit::OrderBy => return self.clear(&mut query.order_by),
            _ => {}
        }
        let SetExpr::Select(select) = query.body.as_mut() else {
            return ControlFlow::Continue(());
        };
        match self.edit {
            Edit::From => self.remove(&mut select.from, 1),
            Edit::Join => {
                for item in &mut select.from {
                    self.remove(&mut item.joins, 0)?;
                }
                ControlFlow::Continue(())
            }
            Edit::Where => self.clear(&mut select.selection),
            Edit::GroupBy => {
                if matches!(&select.group_by, GroupByExpr::Expressions(expressions, _) if !expressions.is_empty())
                    && self.at_target()
                {
                    select.group_by = GroupByExpr::Expressions(Vec::new(), Vec::new());
                    return ControlFlow::Break(());
                }
                ControlFlow::Continue(())
            }
            Edit::Having => self.clear(&mut select.having),
            Edit::Distinct => self.clear(&mut select.distinct),
            Edit::Projection => self.remove(&mut select.projection, 1),
            _ => ControlFlow::Continue(()),
        }
    }

    fn pre_visit_expr(&mut self, expr: &mut Expr) -> ControlFlow<()> {
        match (self.edit, &*expr) {
            (
                Edit::Conjunct { keep_left },
                Expr::BinaryOp {
                    left,
                    op: BinaryOperator::And,
                    right,
                },
            ) => {
                if self.at_target() {
                    *expr = if keep_left {
                        (**left).clone()
                    } else {
                        (**right).clone()
                    };
                    return ControlFlow::Break(());
                }
            }
            (
                Edit::Subquery,
                Expr::Subquery(_)
                | Expr::Exists { .. }
                | Expr::In {
                    target: InTarget::Subquery(_),
                    ..
                },
            ) => {
                if self.at_target() {
                    *expr = Expr::value(Value::Null);
                    return ControlFlow::Break(());
                }
            }
            _ => {}
        }
        ControlFlow::Continue(())
    }
}

/// Reduces `text` one clause or subquery at a time while `still_holds` accepts
/// the step and `budget` oracle calls remain, leaving a statement `sqlparser`
/// cannot parse unchanged.
///
/// # Errors
///
/// Returns the first error of the oracle.
pub fn reduce(
    text: &str,
    budget: usize,
    mut still_holds: impl FnMut(&str) -> Result<bool, Error>,
) -> Result<String, Error> {
    let Some(mut current) = parse(text) else {
        return Ok(text.to_owned());
    };
    let mut calls = 0;
    let mut accepted = false;
    let finish = |current: &Statement, accepted: bool| {
        if accepted {
            current.to_string()
        } else {
            text.to_owned()
        }
    };
    loop {
        let mut reduced = false;
        for edit in EDITS {
            let mut target = 0;
            loop {
                let mut candidate = current.clone();
                let mut editor = Editor {
                    edit,
                    target,
                    seen: 0,
                };
                if VisitMut::visit(&mut candidate, &mut editor).is_continue() {
                    break;
                }
                if calls == budget {
                    return Ok(finish(&current, accepted));
                }
                calls += 1;
                if still_holds(&candidate.to_string())? {
                    current = candidate;
                    reduced = true;
                    accepted = true;
                } else {
                    target += 1;
                }
            }
        }
        if !reduced {
            return Ok(finish(&current, accepted));
        }
    }
}

#[cfg(test)]
mod tests {
    use super::{comparable, functions, parse, reduce};

    #[test]
    fn limits_are_stripped_samples_pinned_and_other_text_kept_verbatim() {
        assert_eq!(
            comparable(
                "SELECT id FROM (SELECT id FROM t LIMIT 3) AS s OFFSET 2 FETCH FIRST 1 ROW ONLY"
            )
            .as_deref(),
            Some("SELECT id FROM (SELECT id FROM t) AS s")
        );
        assert_eq!(
            comparable("select 1 from t as sample_0 tablesample system (10)").as_deref(),
            Some("SELECT 1 FROM t AS sample_0 TABLESAMPLE SYSTEM (10) REPEATABLE (0)")
        );
        assert_eq!(
            comparable("select  id from t").as_deref(),
            Some("select  id from t")
        );
        assert_eq!(comparable("SELEC"), None);
    }

    #[test]
    fn called_functions_are_listed_by_bare_name() {
        let names =
            functions("SELECT pg_catalog.Random(), x FROM t WHERE now() > y").expect("parses");
        assert_eq!(names.into_iter().collect::<Vec<_>>(), ["now", "random"]);
    }

    #[test]
    fn reduction_keeps_only_what_the_oracle_needs() {
        let statement = "WITH c AS (SELECT 1) SELECT DISTINCT a, b FROM t JOIN u ON t.x = u.x, v \
            WHERE t.p = 1 AND (SELECT 1) = 1 ORDER BY a";
        let mut calls = 0;
        let reduced = reduce(statement, 1000, |candidate| {
            calls += 1;
            Ok(parse(candidate).is_some()
                && candidate.contains("JOIN u")
                && candidate.contains("t.p = 1"))
        })
        .expect("the oracle never fails");
        assert_eq!(reduced, "SELECT b FROM t JOIN u ON t.x = u.x WHERE t.p = 1");
        let limited = reduce(statement, 1, |_| Ok(false)).expect("the oracle never fails");
        assert_eq!(limited, statement);
        assert!(calls > 1);
    }
}
