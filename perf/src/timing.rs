//! Uninstrumented answer latency, the round trip an application sees, as
//! opposed to the instrumented `EXPLAIN` runs the scale assertions read.
//!
//! Every sample runs the statement as the persona in a transaction it rolls
//! back, so writes leave the database as they found it. Only the call sending
//! the statement and receiving every row is timed.

use std::{
    fmt::Write as _,
    time::{Duration, Instant},
};

use postgres::{Client, SimpleQueryMessage};
use serde::Serialize;

use crate::{
    database::literal, error::Error, generate::Persona, measure::CANCELLED, probe::Probed,
    queries::Class,
};

/// Runs before the timed samples, to settle caches and plans.
pub const WARMUPS: usize = 5;

/// Timed runs per cell.
pub const SAMPLES: usize = 30;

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
    /// The row-level security round trip, absent when the statement timed
    /// out.
    pub rls: Option<Latency>,
    /// The policy probe of a write.
    pub probe: Option<Probed>,
}

/// Times `statement` as `persona` through row-level security on `client`,
/// [`WARMUPS`] untimed runs then [`SAMPLES`] timed ones, each cancelled after
/// `timeout`. A statement timing out is not run again.
///
/// # Errors
///
/// Returns an error of the server other than one the statement raised, and
/// [`Error::UnstableAnswer`] when two runs answer differently.
pub fn rls(
    client: &mut Client,
    persona: &Persona,
    statement: &str,
    timeout: Duration,
) -> Result<(Outcome, Option<Latency>), Error> {
    let setup = setup(persona, timeout);
    let (outcome, _) = run(client, &setup, statement)?;
    if outcome == Outcome::TimedOut {
        return Ok((outcome, None));
    }
    let mut samples = Vec::with_capacity(SAMPLES);
    for round in 1..WARMUPS + SAMPLES {
        let (repeated, elapsed) = run(client, &setup, statement)?;
        if repeated != outcome {
            return Err(Error::UnstableAnswer {
                statement: statement.to_owned(),
                first: format!("{outcome:?}"),
                later: format!("{repeated:?}"),
            });
        }
        if round >= WARMUPS {
            samples.push(elapsed);
        }
    }
    Ok((outcome, Latency::of(&mut samples)))
}

/// The statements preparing one run as `persona`, the session settings of
/// the instrumented runs without their statistics tracking, then the
/// persona's request settings and role.
pub(crate) fn setup(persona: &Persona, timeout: Duration) -> String {
    let mut setup = bypassed(persona, timeout);
    setup.push_str("SET LOCAL ROLE app;");
    setup
}

/// [`setup`] without taking the persona's role, so that row-level security
/// does not apply.
pub(crate) fn bypassed(persona: &Persona, timeout: Duration) -> String {
    let mut setup = format!(
        "SET LOCAL jit = off; SET LOCAL max_parallel_workers_per_gather = 0; SET LOCAL work_mem = '64MB';
         SET LOCAL track_functions = 'none'; SET LOCAL statement_timeout = {};
         SET CONSTRAINTS ALL IMMEDIATE;",
        timeout.as_millis()
    );
    for (name, value) in &persona.settings {
        let _ = write!(
            setup,
            "SELECT set_config({}, {}, true);",
            literal(name),
            literal(value)
        );
    }
    setup
}

/// One run of `statement` after `setup` in a transaction rolled back
/// afterwards, with the time the statement's call took. The statement goes
/// over the simple query protocol, one round trip parsing, planning and
/// running it as an ad hoc application query does, and every row it returns
/// is received.
fn run(client: &mut Client, setup: &str, statement: &str) -> Result<(Outcome, Duration), Error> {
    let mut transaction = client.transaction()?;
    transaction.batch_execute(setup)?;
    let started = Instant::now();
    let answered = transaction.simple_query(statement);
    let elapsed = started.elapsed();
    let outcome = match answered {
        Ok(messages) => Outcome::Rows(
            messages
                .iter()
                .find_map(|message| match message {
                    SimpleQueryMessage::CommandComplete(rows) => Some(*rows),
                    _ => None,
                })
                .unwrap_or_default(),
        ),
        Err(error) => refusal(error)?,
    };
    transaction.rollback()?;
    Ok((outcome, elapsed))
}

/// What a statement raising `error` answered.
///
/// # Errors
///
/// Returns `error` when the server did not raise it.
pub(crate) fn refusal(error: postgres::Error) -> Result<Outcome, Error> {
    match error.as_db_error() {
        Some(database) if database.code().code() == CANCELLED => Ok(Outcome::TimedOut),
        Some(database) => Ok(Outcome::Refused(database.code().code().to_owned())),
        None => Err(error.into()),
    }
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
