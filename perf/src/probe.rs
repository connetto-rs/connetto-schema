//! The row-level security half of a write's authorization question. Every
//! policy applying to the write is evaluated over the rows the write reads
//! and produces, combined as `PostgreSQL` combines them, in one `SELECT`
//! timed apart from executing the write. The probe is timed only once its
//! answer matches what the write itself did.

use std::{fmt::Write as _, time::Duration};

use postgres::{Client, SimpleQueryMessage};
use rls2fga::types::{ActionStatement, ColumnCommand};
use serde::Serialize;

use crate::{
    database::{literal, quote},
    error::Error,
    generate::Persona,
    question::Question,
    timing::{self, Latency, Outcome},
};

/// The stored and the produced row of one row a write changes, as JSON text,
/// each absent where the write has no such row.
pub type Judged = (Option<String>, Option<String>);

/// What the probe of one write found.
#[derive(Clone, Debug, Serialize)]
pub enum Probed {
    /// No probe answers the write, and why.
    Unpaired(String),
    /// The probe answered otherwise than the write did.
    Disagrees(Outcome),
    /// The probe's round trip, absent when it timed out.
    Timed(Option<Latency>),
}

/// One policy of a table applying to the role the personas act as.
#[derive(Clone, Debug)]
struct Policy {
    /// `pg_policy.polcmd`, `*` for every command.
    command: String,
    permissive: bool,
    using: Option<String>,
    check: Option<String>,
}

/// The table a write changes and the policies applying to the personas'
/// role on it.
#[derive(Clone, Debug)]
pub struct Table {
    /// The table as `regclass` renders it, naming it whatever the search path.
    relation: String,
    /// The name policy expressions qualify the table's columns with.
    name: String,
    /// Whether row-level security is enabled on the table.
    enabled: bool,
    policies: Vec<Policy>,
}

impl Table {
    /// The policies of `table`, none when it names no table, as a view
    /// writing another table's rows with its owner's rights.
    ///
    /// # Errors
    ///
    /// Returns the error of reading the catalog.
    pub fn read(client: &mut Client, table: &str) -> Result<Option<Self>, Error> {
        let Some(found) = client.query_opt(
            "SELECT oid::regclass::text, relname::text, relrowsecurity FROM pg_class
             WHERE oid = to_regclass($1) AND relkind IN ('r', 'p')",
            &[&table],
        )?
        else {
            return Ok(None);
        };
        let policies = client
            .query(
                "SELECT polcmd::text, polpermissive, pg_get_expr(polqual, polrelid),
                        pg_get_expr(polwithcheck, polrelid)
                 FROM pg_policy
                 WHERE polrelid = to_regclass($1)
                   AND EXISTS (SELECT FROM unnest(polroles) AS role
                               WHERE role = 0 OR pg_has_role('app', role, 'USAGE'))
                 ORDER BY polname",
                &[&table],
            )?
            .iter()
            .map(|policy| Policy {
                command: policy.get(0),
                permissive: policy.get(1),
                using: policy.get(2),
                check: policy.get(3),
            })
            .collect();
        Ok(Some(Self {
            relation: found.get(0),
            name: found.get(1),
            enabled: found.get(2),
            policies,
        }))
    }

    /// The expression a row satisfies under the policies of `command` and
    /// of every command, each policy contributing `expression`, `TRUE` where
    /// row-level security is disabled. Permissive policies combine with `OR`
    /// and restrictive ones with `AND`, and without a permissive expression
    /// no row passes.
    fn combined(&self, command: &str, expression: impl Fn(&Policy) -> Option<&str>) -> String {
        if !self.enabled {
            return "TRUE".to_owned();
        }
        let mut permissive = String::new();
        let mut restrictive = String::new();
        let applying = self
            .policies
            .iter()
            .filter(|policy| policy.command == command || policy.command == "*");
        for policy in applying {
            let Some(expression) = expression(policy) else {
                continue;
            };
            if policy.permissive {
                let separator = if permissive.is_empty() { "" } else { " OR " };
                let _ = write!(permissive, "{separator}({expression})");
            } else {
                let _ = write!(restrictive, " AND ({expression})");
            }
        }
        if permissive.is_empty() {
            "FALSE".to_owned()
        } else {
            format!("({permissive}){restrictive}")
        }
    }

    /// The expression of the `USING` clauses of `command`.
    fn using(&self, command: &str) -> String {
        self.combined(command, |policy| policy.using.as_deref())
    }

    /// The expression of the `WITH CHECK` clauses of `command`, a policy
    /// without one checking its `USING` clause.
    fn check(&self, command: &str) -> String {
        self.combined(command, |policy| {
            policy.check.as_deref().or(policy.using.as_deref())
        })
    }

    /// What the stored row and the produced row of `question`'s write must
    /// satisfy, each absent where the write does not judge that row. A write
    /// reading a column also needs the `SELECT` policies to pass both rows.
    fn judgements(&self, question: &Question) -> Option<(Option<String>, Option<String>)> {
        let reads = question.columns.contains_key(&ColumnCommand::Select);
        let with_select = |expression: String| {
            if reads {
                format!("{expression} AND {}", self.using("r"))
            } else {
                expression
            }
        };
        Some(match question.action {
            ActionStatement::Insert => (None, Some(self.check("a"))),
            ActionStatement::Update | ActionStatement::UpdateWithoutWhere => (
                Some(with_select(self.using("w"))),
                Some(with_select(self.check("w"))),
            ),
            ActionStatement::Delete => (Some(with_select(self.using("d"))), None),
            _ => return None,
        })
    }

    /// Whether the role holds every privilege `question` needs.
    fn privileged(&self, question: &Question) -> String {
        let relation = literal(&self.relation);
        let mut privileges = Vec::new();
        if question.action == ActionStatement::Delete {
            privileges.push(format!("has_table_privilege({relation}, 'DELETE')"));
        }
        for (command, columns) in &question.columns {
            let command = match command {
                ColumnCommand::Select => "SELECT",
                ColumnCommand::Insert => "INSERT",
                ColumnCommand::Update => "UPDATE",
            };
            for column in columns {
                privileges.push(format!(
                    "has_column_privilege({relation}, {}, '{command}')",
                    literal(column)
                ));
            }
        }
        if privileges.is_empty() {
            "TRUE".to_owned()
        } else {
            privileges.join(" AND ")
        }
    }

    /// The probe deciding `question` over `rows`, as one row per judged row
    /// of whether the role holds the privileges, whether the stored row
    /// passes and whether the produced row passes, the last two `NULL` where
    /// the write does not judge that row, and one row of `NULL` judgements
    /// when it changes none. None when the write is not one the probe
    /// decides.
    #[must_use]
    pub fn probe(&self, question: &Question, rows: &[Judged]) -> Option<String> {
        let (stored, produced) = self.judgements(question)?;
        let privileged = self.privileged(question);
        if rows.is_empty() {
            return Some(format!("SELECT {privileged}, NULL::boolean, NULL::boolean"));
        }
        let over = |expression: Option<String>, version: &str| match expression {
            None => "NULL::boolean".to_owned(),
            Some(expression) => format!(
                "(SELECT coalesce({expression}, FALSE) FROM jsonb_populate_record(NULL::{}, judged.{version}) AS {})",
                self.relation,
                quote(&self.name)
            ),
        };
        let mut probe = format!(
            "SELECT {privileged}, {}, {} FROM (VALUES ",
            over(stored, "stored"),
            over(produced, "produced")
        );
        for (index, (stored, produced)) in rows.iter().enumerate() {
            let separator = if index == 0 { "" } else { ", " };
            let json =
                |row: &Option<String>| row.as_deref().map_or_else(|| "NULL".to_owned(), literal);
            let _ = write!(
                probe,
                "{separator}({}::jsonb, {}::jsonb)",
                json(stored),
                json(produced)
            );
        }
        probe.push_str(") AS judged (stored, produced)");
        Some(probe)
    }
}

/// What a write does by its probe's `answers`, each whether the role holds
/// the privileges and whether the stored and the produced row pass. A row
/// whose stored row fails is left alone, and a produced row failing on a row
/// the write changes aborts it.
#[must_use]
pub fn verdict(answers: &[(bool, Option<bool>, Option<bool>)]) -> Outcome {
    let refused = || Outcome::Refused("42501".to_owned());
    let mut changed = 0;
    for (privileged, stored, produced) in answers {
        if !privileged {
            return refused();
        }
        if *stored == Some(false) {
            continue;
        }
        if *produced == Some(false) {
            return refused();
        }
        if stored.is_some() || produced.is_some() {
            changed += 1;
        }
    }
    Outcome::Rows(changed)
}

/// Times the probe of `statement`, a write of `question`, as `persona`
/// when it answers `answered`, what the write did through row-level
/// security.
///
/// # Errors
///
/// Returns an error of the server other than one a statement raised.
pub fn time(
    client: &mut Client,
    persona: &Persona,
    question: &Question,
    answered: &Outcome,
    timeout: Duration,
) -> Result<Probed, Error> {
    let Some(table) = Table::read(client, &question.table)? else {
        return Ok(Probed::Unpaired(format!(
            "{} is not a table",
            question.table
        )));
    };
    let rows = match judged(client, persona, question, timeout)? {
        Ok(rows) => rows,
        Err(outcome) => {
            return Ok(Probed::Unpaired(format!(
                "with row-level security bypassed the write answers {outcome:?}"
            )));
        }
    };
    let Some(probe) = table.probe(question, &rows) else {
        return Ok(Probed::Unpaired(format!(
            "no probe decides {:?}",
            question.action
        )));
    };
    let mut transaction = client.transaction()?;
    transaction.batch_execute(&timing::setup(persona, timeout))?;
    let answers = match transaction.query(&probe, &[]) {
        Ok(answers) => answers
            .iter()
            .map(|answer| (answer.get(0), answer.get(1), answer.get(2)))
            .collect::<Vec<_>>(),
        Err(error) => return Ok(Probed::Disagrees(timing::refusal(error)?)),
    };
    transaction.rollback()?;
    let probed = verdict(&answers);
    if probed != *answered {
        return Ok(Probed::Disagrees(probed));
    }
    let (_, latency) = timing::rls(client, persona, &probe, timeout)?;
    Ok(Probed::Timed(latency))
}

/// The rows `question`'s write judges, written as `persona` with row-level
/// security bypassed in a transaction rolled back afterwards, or what the
/// write answered when it raised.
fn judged(
    client: &mut Client,
    persona: &Persona,
    question: &Question,
    timeout: Duration,
) -> Result<Result<Vec<Judged>, Outcome>, Error> {
    let mut transaction = client.transaction()?;
    transaction.batch_execute(&timing::bypassed(persona, timeout))?;
    let rows = match transaction.simple_query(&question.rows) {
        Ok(messages) => Ok(messages
            .iter()
            .filter_map(|message| match message {
                SimpleQueryMessage::Row(row) => {
                    Some((row.get(0).map(str::to_owned), row.get(1).map(str::to_owned)))
                }
                _ => None,
            })
            .collect()),
        Err(error) => Err(timing::refusal(error)?),
    };
    transaction.rollback()?;
    Ok(rows)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::queries::Class;

    fn policy(command: &str, permissive: bool, using: Option<&str>, check: Option<&str>) -> Policy {
        Policy {
            command: command.to_owned(),
            permissive,
            using: using.map(str::to_owned),
            check: check.map(str::to_owned),
        }
    }

    fn resources(policies: Vec<Policy>) -> Table {
        Table {
            relation: "resources".to_owned(),
            name: "resources".to_owned(),
            enabled: true,
            policies,
        }
    }

    fn question(class: Class, statement: &str) -> Question {
        Question::of(class, statement).expect("a question")
    }

    #[test]
    fn an_update_reading_a_column_passes_its_own_and_the_select_policies_on_both_rows() {
        let policies = resources(vec![
            policy("w", true, Some("u"), Some("c")),
            policy("*", true, Some("a"), None),
            policy("w", false, Some("r"), None),
            policy("r", true, Some("s"), None),
            policy("a", true, None, Some("i")),
        ]);
        let question = question(
            Class::SingleRowWrite,
            "UPDATE resources SET kind = 'folder' WHERE id = 'b'",
        );
        let rows = [(
            Some(r#"{"id": "b"}"#.to_owned()),
            Some(r#"{"id": "b's"}"#.to_owned()),
        )];
        assert_eq!(
            policies.probe(&question, &rows).expect("a probe"),
            "SELECT has_column_privilege('resources', 'id', 'SELECT') AND has_column_privilege('resources', 'kind', 'UPDATE'), \
             (SELECT coalesce(((u) OR (a)) AND (r) AND ((a) OR (s)), FALSE) FROM jsonb_populate_record(NULL::resources, judged.stored) AS \"resources\"), \
             (SELECT coalesce(((c) OR (a)) AND (r) AND ((a) OR (s)), FALSE) FROM jsonb_populate_record(NULL::resources, judged.produced) AS \"resources\") \
             FROM (VALUES ('{\"id\": \"b\"}'::jsonb, '{\"id\": \"b''s\"}'::jsonb)) AS judged (stored, produced)"
        );
    }

    #[test]
    fn an_update_reading_no_column_skips_the_select_policies() {
        let policies = resources(vec![
            policy("w", true, Some("u"), None),
            policy("r", true, Some("s"), None),
        ]);
        let question = question(Class::BulkWrite, "UPDATE resources SET kind = 'folder'");
        let probe = policies.probe(&question, &[(Some("{}".to_owned()), Some("{}".to_owned()))]);
        assert!(!probe.expect("a probe").contains("(s)"));
    }

    #[test]
    fn an_insert_checks_only_the_produced_row_and_a_write_changing_nothing_still_checks_privileges()
    {
        let policies = resources(vec![policy("a", true, None, Some("i"))]);
        let question = question(
            Class::SingleRowWrite,
            "INSERT INTO resources (id) VALUES ('b')",
        );
        let probe = policies
            .probe(&question, &[(None, Some("{}".to_owned()))])
            .expect("a probe");
        assert!(probe.starts_with(
            "SELECT has_column_privilege('resources', 'id', 'INSERT'), NULL::boolean, (SELECT coalesce(((i)), FALSE)"
        ));
        assert!(
            probe.ends_with("(VALUES (NULL::jsonb, '{}'::jsonb)) AS judged (stored, produced)")
        );
        assert_eq!(
            policies.probe(&question, &[]).expect("a probe"),
            "SELECT has_column_privilege('resources', 'id', 'INSERT'), NULL::boolean, NULL::boolean"
        );
    }

    #[test]
    fn without_a_permissive_policy_no_row_passes_and_without_row_level_security_every_row_does() {
        let mut policies = resources(vec![policy("d", false, Some("r"), None)]);
        assert_eq!(policies.using("d"), "FALSE");
        policies.enabled = false;
        assert_eq!(policies.using("d"), "TRUE");
    }

    #[test]
    fn a_delete_needs_the_table_privilege() {
        let policies = resources(vec![policy("d", true, Some("d"), None)]);
        let question = question(Class::BulkWrite, "DELETE FROM resources WHERE id = 'b'");
        assert!(policies.probe(&question, &[]).expect("a probe").starts_with(
            "SELECT has_table_privilege('resources', 'DELETE') AND has_column_privilege('resources', 'id', 'SELECT'), "
        ));
    }

    #[test]
    fn the_verdict_counts_the_rows_the_write_changes() {
        let refused = Outcome::Refused("42501".to_owned());
        for (answers, expected) in [
            (vec![(true, None, None)], Outcome::Rows(0)),
            (vec![(false, None, None)], refused.clone()),
            (
                vec![
                    (true, Some(true), Some(true)),
                    (true, Some(false), Some(false)),
                ],
                Outcome::Rows(1),
            ),
            (vec![(true, Some(true), Some(false))], refused.clone()),
            (
                vec![(true, None, Some(true)), (true, None, Some(true))],
                Outcome::Rows(2),
            ),
            (
                vec![(true, None, Some(true)), (true, None, Some(false))],
                refused,
            ),
            (vec![(true, Some(true), None)], Outcome::Rows(1)),
        ] {
            assert_eq!(verdict(&answers), expected, "{answers:?}");
        }
    }
}
