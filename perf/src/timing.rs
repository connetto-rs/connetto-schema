//! Uninstrumented answer latency, the round trip an application sees, as
//! opposed to the instrumented `EXPLAIN` runs the scale assertions read.
//!
//! Every sample runs the statement as the persona in a transaction it rolls
//! back, so writes leave the database as they found it. The time covers
//! sending the statement, receiving every row and checking what the schema
//! defers to the commit.

use std::{
    fmt::{self, Display, Formatter},
    time::{Duration, Instant},
};

use postgres::{Client, SimpleQueryMessage};
use serde::Serialize;

use crate::{
    error::Error,
    generate::Persona,
    measure::{CANCELLED, request_settings},
    queries::Class,
};

/// Runs before the timed samples, to settle caches and plans.
pub const WARMUPS: usize = 5;

/// Timed runs per cell.
pub const SAMPLES: usize = 30;

/// Runs of the planner alone per cell.
pub const PLANNINGS: usize = 5;

/// What a statement answered, which every run of one cell must repeat.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
pub enum Outcome {
    /// The rows it returned or wrote.
    Rows(u64),
    /// The SQLSTATE it raised, such as `42501` for a refused write.
    Refused(String),
    /// It ran past the timeout.
    TimedOut,
}

impl Display for Outcome {
    fn fmt(&self, formatter: &mut Formatter<'_>) -> fmt::Result {
        match self {
            Self::Rows(rows) => write!(formatter, "{rows} rows"),
            Self::Refused(sqlstate) => write!(formatter, "refused {sqlstate}"),
            Self::TimedOut => formatter.write_str("timed out"),
        }
    }
}

/// Milliseconds over the timed samples of one cell.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Latency {
    pub samples: usize,
    pub median_ms: f64,
    /// The nearest-rank 95th percentile.
    pub p95_ms: f64,
    pub min_ms: f64,
    pub max_ms: f64,
}

impl Latency {
    /// The statistics of `samples`, none when it is empty.
    #[must_use]
    pub fn of(samples: &mut [Duration]) -> Option<Self> {
        samples.sort_unstable();
        let milliseconds = |at: usize| samples[at].as_secs_f64() * 1000.0;
        let count = samples.len();
        let last = count.checked_sub(1)?;
        let median_ms = if count % 2 == 1 {
            milliseconds(count / 2)
        } else {
            f64::midpoint(milliseconds(count / 2 - 1), milliseconds(count / 2))
        };
        // The smallest sample at least 95 percent of the samples do not exceed.
        let p95 = (count * 95).div_ceil(100) - 1;
        Some(Self {
            samples: count,
            median_ms,
            p95_ms: milliseconds(p95),
            min_ms: milliseconds(0),
            max_ms: milliseconds(last),
        })
    }
}

/// The latency of one known query in one variant on one pass.
#[derive(Clone, Debug, Serialize)]
pub struct Timing {
    /// The known query and its variant.
    pub source: String,
    pub persona: String,
    pub class: Class,
    pub pass: String,
    /// What row-level security answered.
    pub outcome: Outcome,
    /// The row-level security round trip with the deferred checks, absent when
    /// the statement timed out.
    pub rls: Option<Latency>,
    /// The part of `rls` the checks deferred to the commit took.
    pub deferred: Option<Latency>,
    /// The median planning time, absent when the statement cannot be planned.
    pub planning_ms: Option<f64>,
    /// How long the run that timed out took.
    pub timed_out_ms: Option<f64>,
}

/// One statement to time as one persona on one database.
pub struct Cell<'a> {
    pub client: &'a mut Client,
    pub persona: &'a Persona,
    pub statement: &'a str,
}

/// What timing one cell gave, as [`Timing`] reports it.
#[derive(Clone, Debug)]
pub struct Answer {
    pub outcome: Outcome,
    pub rls: Option<Latency>,
    pub deferred: Option<Latency>,
    pub planning_ms: Option<f64>,
    pub timed_out_ms: Option<f64>,
}

/// The samples of one cell so far.
struct Trial {
    setup: String,
    outcome: Outcome,
    round_trips: Vec<Duration>,
    deferred: Vec<Duration>,
    /// The time of the run that timed out, after which the cell is not run.
    timed_out: Option<Duration>,
}

impl Trial {
    /// Ends the trial with the run `sample` that timed out. The samples it
    /// has are dropped, since they are only the runs fast enough to finish.
    fn time_out(&mut self, sample: &Sample) {
        self.outcome = Outcome::TimedOut;
        self.timed_out = Some(sample.answered + sample.deferred);
        self.round_trips.clear();
        self.deferred.clear();
    }
}

/// Times every cell through row-level security, [`WARMUPS`] untimed rounds
/// then [`SAMPLES`] timed ones, each statement cancelled after `timeout`.
/// Every round runs each cell once and the next round starts with the next
/// cell, so a change in the load of the machine reaches all of them alike. A
/// statement that times out once answers as timed out and is not run again.
///
/// # Errors
///
/// Returns an error of the server other than one a statement raised, and
/// [`Error::UnstableAnswer`] when two runs of a cell answer differently.
pub fn rls(cells: &mut [Cell<'_>], timeout: Duration) -> Result<Vec<Answer>, Error> {
    let mut trials = Vec::with_capacity(cells.len());
    for cell in &mut *cells {
        let setup = setup(cell.persona, timeout);
        let sample = run(cell.client, &setup, cell.statement)?;
        let mut trial = Trial {
            outcome: sample.outcome.clone(),
            setup,
            round_trips: Vec::with_capacity(SAMPLES),
            deferred: Vec::with_capacity(SAMPLES),
            timed_out: None,
        };
        if sample.outcome == Outcome::TimedOut {
            trial.time_out(&sample);
        }
        trials.push(trial);
    }
    let count = cells.len();
    for round in 1..WARMUPS + SAMPLES {
        for turn in 0..count {
            let at = (round + turn) % count;
            let (cell, trial) = (&mut cells[at], &mut trials[at]);
            if trial.outcome == Outcome::TimedOut {
                continue;
            }
            let sample = run(cell.client, &trial.setup, cell.statement)?;
            if sample.outcome == Outcome::TimedOut {
                trial.time_out(&sample);
                continue;
            }
            if trial.outcome != sample.outcome {
                return Err(Error::UnstableAnswer {
                    statement: cell.statement.to_owned(),
                    first: format!("{:?}", trial.outcome),
                    later: format!("{:?}", sample.outcome),
                });
            }
            if round >= WARMUPS {
                trial.round_trips.push(sample.answered + sample.deferred);
                trial.deferred.push(sample.deferred);
            }
        }
    }
    cells
        .iter_mut()
        .zip(trials)
        .map(|(cell, mut trial)| {
            Ok(Answer {
                outcome: trial.outcome,
                rls: Latency::of(&mut trial.round_trips),
                deferred: Latency::of(&mut trial.deferred),
                planning_ms: planning(cell.client, &trial.setup, cell.statement)?,
                timed_out_ms: trial
                    .timed_out
                    .map(|elapsed| elapsed.as_secs_f64() * 1000.0),
            })
        })
        .collect()
}

/// The median time the server plans `statement` in, in milliseconds.
fn planning(client: &mut Client, setup: &str, statement: &str) -> Result<Option<f64>, Error> {
    let explain = format!("EXPLAIN (SUMMARY, FORMAT JSON) {statement}");
    let mut samples = Vec::with_capacity(PLANNINGS);
    for _ in 0..PLANNINGS {
        let mut transaction = client.transaction()?;
        transaction.batch_execute(setup)?;
        let explained = transaction.query_one(&explain, &[]);
        transaction.rollback()?;
        match explained {
            Ok(row) => {
                let plan: serde_json::Value = row.get(0);
                samples.extend(
                    plan[0]["Planning Time"]
                        .as_f64()
                        .map(|milliseconds| Duration::from_secs_f64(milliseconds / 1000.0)),
                );
            }
            Err(error) if error.as_db_error().is_some() => return Ok(None),
            Err(error) => return Err(error.into()),
        }
    }
    Ok(Latency::of(&mut samples).map(|latency| latency.median_ms))
}

/// The statements preparing one run, the session settings of the
/// instrumented runs without their statistics tracking, then the persona's
/// request settings.
fn setup(persona: &Persona, timeout: Duration) -> String {
    format!(
        "SET LOCAL jit = off; SET LOCAL max_parallel_workers_per_gather = 0; SET LOCAL work_mem = '64MB';
         SET LOCAL track_functions = 'none'; SET LOCAL statement_timeout = {};{}{}",
        timeout.as_millis(),
        request_settings(persona),
        persona.set_role_statement()
    )
}

/// One run of a statement.
struct Sample {
    outcome: Outcome,
    /// The time of the statement's own call.
    answered: Duration,
    /// The time of the deferred checks, zero when the statement failed.
    deferred: Duration,
}

/// Runs `statement` once after `setup` in a transaction rolled back
/// afterwards. The statement goes over the simple query protocol, one round
/// trip parsing, planning and running it as an ad hoc application query does,
/// and every row it returns is received. Deferred constraints are then
/// checked, as a commit checks them, and a violation answers as the
/// statement's refusal.
fn run(client: &mut Client, setup: &str, statement: &str) -> Result<Sample, Error> {
    let mut transaction = client.transaction()?;
    transaction.batch_execute(setup)?;
    let started = Instant::now();
    let result = transaction.simple_query(statement);
    let answered = started.elapsed();
    let mut deferred = Duration::ZERO;
    let checked = result.and_then(|messages| {
        let started = Instant::now();
        let checked = transaction.batch_execute("SET CONSTRAINTS ALL IMMEDIATE");
        deferred = started.elapsed();
        checked.map(|()| messages)
    });
    let outcome = match checked {
        Ok(messages) => Outcome::Rows(
            messages
                .iter()
                .find_map(|message| match message {
                    SimpleQueryMessage::CommandComplete(rows) => Some(*rows),
                    _ => None,
                })
                .unwrap_or_default(),
        ),
        Err(error) => match error.as_db_error() {
            Some(database) if database.code().code() == CANCELLED => Outcome::TimedOut,
            Some(database) => Outcome::Refused(database.code().code().to_owned()),
            None => return Err(error.into()),
        },
    };
    transaction.rollback()?;
    Ok(Sample {
        outcome,
        answered,
        deferred,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn milliseconds(values: &[u64]) -> Vec<Duration> {
        values.iter().copied().map(Duration::from_millis).collect()
    }

    #[test]
    fn no_samples_have_no_latency() {
        assert_eq!(Latency::of(&mut []), None);
    }

    #[test]
    fn one_sample_is_every_statistic() {
        let latency = Latency::of(&mut milliseconds(&[7])).expect("one sample");
        assert_eq!(
            (
                latency.median_ms,
                latency.p95_ms,
                latency.min_ms,
                latency.max_ms
            ),
            (7.0, 7.0, 7.0, 7.0)
        );
    }

    #[test]
    fn an_even_count_takes_the_middle_pair_for_the_median() {
        let latency = Latency::of(&mut milliseconds(&[4, 1, 3, 2])).expect("samples");
        assert!((latency.median_ms - 2.5).abs() < f64::EPSILON);
    }

    #[test]
    fn thirty_samples_put_the_95th_percentile_at_the_29th() {
        let mut samples = milliseconds(&(1..=30).rev().collect::<Vec<_>>());
        let latency = Latency::of(&mut samples).expect("samples");
        assert!((latency.p95_ms - 29.0).abs() < f64::EPSILON);
        assert!((latency.max_ms - 30.0).abs() < f64::EPSILON);
    }
}
