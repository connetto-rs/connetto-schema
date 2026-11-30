//! Each random statement runs on the real database and on the comparator,
//! which admits the same rows through snapshots, and a statement touching at
//! least [`RATIO`] times the tuples on the real side is a hit.

use std::{collections::BTreeSet, time::Duration};

use postgres::Client;

use crate::{
    error::Error,
    generate::Persona,
    measure::{CANCELLED, Measurement, Options, Session},
    plan, sql,
};

/// APOLLO's ratio between the two sides that makes a hit.
pub const RATIO: u64 = 3;

/// Builtins whose result changes between two runs although the server marks
/// them stable.
const CLOCKS: [&str; 10] = [
    "now",
    "current_timestamp",
    "current_date",
    "current_time",
    "localtime",
    "localtimestamp",
    "statement_timestamp",
    "transaction_timestamp",
    "clock_timestamp",
    "timeofday",
];

/// The names of the volatile functions of a database.
pub struct Volatile(BTreeSet<String>);

impl Volatile {
    /// Reads the volatile function names of the database `client` reads.
    ///
    /// # Errors
    ///
    /// Returns the catalog read error.
    pub fn read(client: &mut Client) -> Result<Self, Error> {
        let mut names: BTreeSet<String> = client
            .query(
                "SELECT DISTINCT lower(proname::text) FROM pg_proc WHERE provolatile = 'v'",
                &[],
            )?
            .iter()
            .map(|row| row.get(0))
            .collect();
        names.extend(CLOCKS.iter().map(|name| (*name).to_owned()));
        Ok(Self(names))
    }
    /// The volatile function `statement` calls, if any.
    #[must_use]
    pub fn called(&self, statement: &str) -> Option<String> {
        sql::functions(statement)?
            .intersection(&self.0)
            .next()
            .cloned()
    }
}

/// How the two sides of one statement compare.
#[derive(Debug)]
pub enum Outcome {
    /// The statement cannot be compared.
    Dropped(String),
    /// The real side stayed under the ratio.
    Within,
    /// The real side touched at least the ratio times the tuples.
    Hit {
        real: Box<Measurement>,
        comparator: Box<Measurement>,
    },
    /// The real side hit the timeout and took at least the ratio times as long.
    Slower {
        real: Duration,
        comparator: Duration,
        /// The relations the comparator's plans scanned, as the real side's
        /// cancelled runs leave no plan.
        scanned: BTreeSet<String>,
    },
    /// Both sides hit the timeout.
    BothCancelled,
}

/// The real and comparator databases with a session on each.
pub struct Pair {
    pub real: Session,
    pub comparator: Session,
    pub timeout: Duration,
}

impl Pair {
    /// Compares `statement` as `persona`, after `setup` on the real side.
    ///
    /// # Errors
    ///
    /// Returns an error of the server other than one the statement raised.
    pub fn compare(
        &mut self,
        persona: &Persona,
        statement: &str,
        setup: &[String],
    ) -> Result<Outcome, Error> {
        let real_options = Options {
            setup,
            timeout: Some(self.timeout),
            ..Options::default()
        };
        let comparator_options = Options {
            timeout: Some(self.timeout),
            ..Options::default()
        };
        let real = self
            .real
            .settled(persona, statement, &real_options)?
            .measurement;
        match &real.error {
            Some((code, _)) if code == CANCELLED => {
                return self.timed(persona, statement, &real_options, &comparator_options);
            }
            Some((code, message)) => {
                return Ok(Outcome::Dropped(format!("fails with {code}: {message}")));
            }
            None => {}
        }
        let comparator = self
            .comparator
            .settled(persona, statement, &comparator_options)?
            .measurement;
        if let Some((code, message)) = &comparator.error {
            return Ok(Outcome::Dropped(format!(
                "fails on the comparator with {code}: {message}"
            )));
        }
        let skipped = |measurement: &Measurement| {
            measurement
                .plan
                .as_ref()
                .is_some_and(plan::skipped_subplans)
        };
        if skipped(&real) != skipped(&comparator) {
            return Ok(Outcome::Dropped(
                "one side never ran a subplan the other ran".to_owned(),
            ));
        }
        Ok(if real.total() >= RATIO * comparator.total().max(1) {
            Outcome::Hit {
                real: Box::new(real),
                comparator: Box::new(comparator),
            }
        } else {
            Outcome::Within
        })
    }

    fn timed(
        &mut self,
        persona: &Persona,
        statement: &str,
        real_options: &Options<'_>,
        comparator_options: &Options<'_>,
    ) -> Result<Outcome, Error> {
        let mut real = Vec::new();
        let mut comparator = Vec::new();
        let mut comparator_cancelled = 0;
        let mut scanned = BTreeSet::new();
        for _ in 0..3 {
            real.push(
                self.real
                    .run(persona, statement, real_options)?
                    .measurement
                    .elapsed,
            );
            let run = self
                .comparator
                .run(persona, statement, comparator_options)?
                .measurement;
            match &run.error {
                Some((code, _)) if code == CANCELLED => comparator_cancelled += 1,
                Some((code, message)) => {
                    return Ok(Outcome::Dropped(format!(
                        "fails on the comparator with {code}: {message}"
                    )));
                }
                None => {
                    if let Some(plan) = &run.plan {
                        scanned.extend(plan::scanned(plan));
                    }
                }
            }
            comparator.push(run.elapsed);
        }
        if comparator_cancelled == comparator.len() {
            return Ok(Outcome::BothCancelled);
        }
        let (real, comparator) = (median(real), median(comparator));
        Ok(
            if real.as_nanos() >= u128::from(RATIO) * comparator.as_nanos() {
                Outcome::Slower {
                    real,
                    comparator,
                    scanned,
                }
            } else {
                Outcome::Within
            },
        )
    }
}

fn median(mut durations: Vec<Duration>) -> Duration {
    durations.sort();
    durations[durations.len() / 2]
}

/// Every relation on which `real` touched at least [`RATIO`] times the
/// tuples of `comparator`, as the relation and both counts.
#[must_use]
pub fn dearer_relations(real: &Measurement, comparator: &Measurement) -> Vec<(String, u64, u64)> {
    real.tuples
        .iter()
        .filter_map(|(relation, tuples)| {
            let against = comparator.tuples.get(relation).copied().unwrap_or_default();
            (*tuples >= RATIO * against.max(1)).then(|| (relation.clone(), *tuples, against))
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::dearer_relations;
    use crate::measure::Measurement;

    fn measurement(tuples: &[(&str, u64)]) -> Measurement {
        Measurement {
            tuples: tuples
                .iter()
                .map(|(relation, count)| ((*relation).to_owned(), *count))
                .collect(),
            ..Measurement::default()
        }
    }

    #[test]
    fn relations_reaching_the_ratio_on_their_own_are_named() {
        let real = measurement(&[
            ("public.teams", 480),
            ("public.user_blocks", 2),
            ("public.grants", 7),
        ]);
        let comparator = measurement(&[("public.teams", 20), ("public.grants", 3)]);
        assert_eq!(
            dearer_relations(&real, &comparator),
            [("public.teams".to_owned(), 480, 20)]
        );
    }
}
