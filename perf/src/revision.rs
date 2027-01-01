//! What a schema revision changes for the known queries against its base
//! revision, both loaded with the same seed and timed in turns.

use std::{
    fmt::Write as _,
    path::{Path, PathBuf},
};

use serde::Serialize;

use crate::{
    error::Error,
    report::{self, Broken, Finding, Report},
    timing::{Outcome, Timing},
};

/// The base revision and how much slower than it a query may get.
#[derive(Clone, Debug)]
pub struct Base {
    /// The template database holding the base revision.
    pub template: String,
    /// The query files of the base revision.
    pub queries: Vec<PathBuf>,
    /// A median more than `ratio` times the base's and more than `floor_ms`
    /// milliseconds above it is slower.
    pub ratio: f64,
    pub floor_ms: f64,
}

/// A known query whose median round trip grew.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Slower {
    pub source: String,
    pub pass: String,
    pub base_ms: f64,
    pub median_ms: f64,
    pub base_planning_ms: Option<f64>,
    pub planning_ms: Option<f64>,
}

/// A known query that answers differently, by its row count or SQLSTATE.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
pub struct Changed {
    pub source: String,
    pub pass: String,
    pub base: Outcome,
    pub answer: Outcome,
}

/// What a revision adds to the findings of its base.
#[derive(Clone, Debug, Serialize)]
pub struct Comparison {
    pub base: String,
    /// The findings with only the failures the base does not have.
    pub added: Vec<Finding>,
    /// The queries that raise an error only on the revision.
    pub broken: Vec<Broken>,
    pub slower: Vec<Slower>,
    pub changed: Vec<Changed>,
    /// The queries measured without a base to compare with.
    pub alone: Vec<String>,
    /// The statistics `ANALYZE` sampled at random that the sides do not share.
    pub sampled: Vec<String>,
    #[serde(skip)]
    pub revision_report: Report,
    #[serde(skip)]
    pub base_report: Report,
}

impl Comparison {
    /// Compares the reports of two runs over the same data.
    #[must_use]
    pub fn new(revision: Report, base: Report, limits: &Base) -> Self {
        let added = revision
            .findings
            .iter()
            .filter_map(|finding| {
                let failures: Vec<_> = finding
                    .failures
                    .iter()
                    .filter(|failure| !base.breaks(&finding.source, failure))
                    .cloned()
                    .collect();
                (!failures.is_empty()).then(|| Finding {
                    failures,
                    ..finding.clone()
                })
            })
            .collect();
        let broken = revision
            .broken
            .iter()
            .filter(|broken| !base.is_broken(&broken.source))
            .cloned()
            .collect();
        let mut slower = Vec::new();
        let mut changed = Vec::new();
        let mut alone = Vec::new();
        for timing in &revision.timings {
            let Some(before) = base
                .timings
                .iter()
                .find(|before| before.source == timing.source && before.pass == timing.pass)
            else {
                if !alone.contains(&timing.source) {
                    alone.push(timing.source.clone());
                }
                continue;
            };
            if before.outcome != timing.outcome {
                changed.push(Changed {
                    source: timing.source.clone(),
                    pass: timing.pass.clone(),
                    base: before.outcome.clone(),
                    answer: timing.outcome.clone(),
                });
            }
            slower.extend(grown(before, timing, limits));
        }
        Self {
            base: base.commit.clone(),
            added,
            broken,
            slower,
            changed,
            alone,
            sampled: Vec::new(),
            revision_report: revision,
            base_report: base,
        }
    }

    /// Whether the revision adds nothing to its base.
    #[must_use]
    pub fn is_clean(&self) -> bool {
        self.added.is_empty()
            && self.broken.is_empty()
            && self.slower.is_empty()
            && self.changed.is_empty()
    }

    /// Writes the comparison under `root`, with the report of each side in a
    /// directory of its own, and returns its directory.
    ///
    /// # Errors
    ///
    /// Returns the first error writing a file.
    pub fn write(&self, root: &Path) -> Result<PathBuf, Error> {
        let directory = root
            .join(format!(
                "{}-{}-against-{}",
                self.revision_report.commit, self.revision_report.seed, self.base
            ))
            .join(format!("pg{}", self.revision_report.major));
        self.revision_report
            .write_into(&directory.join("revision"))?;
        self.base_report.write_into(&directory.join("base"))?;
        report::write(
            &directory.join("comparison.json"),
            &serde_json::to_string_pretty(self)?,
        )?;
        report::write(&directory.join("comparison.md"), &self.markdown())?;
        Ok(directory)
    }

    /// The comparison as Markdown.
    #[must_use]
    pub fn markdown(&self) -> String {
        let mut text = format!(
            "# {} against {} on PostgreSQL {}\n\nSeed {}.\n",
            self.revision_report.commit,
            self.base,
            self.revision_report.major,
            self.revision_report.seed
        );
        if self.is_clean() {
            text.push_str("\nNothing got worse.\n");
        }
        if !self.added.is_empty() {
            text.push_str("\n## Added failures\n\n");
            for finding in &self.added {
                for failure in &finding.failures {
                    let _ = writeln!(
                        text,
                        "- {}, assertion {} on {}: {}",
                        finding.source,
                        failure.assertion.number(),
                        failure.pass.name(),
                        failure.detail
                    );
                }
            }
        }
        if !self.broken.is_empty() {
            text.push_str("\n## Newly broken known queries\n\n");
            for broken in &self.broken {
                let _ = writeln!(text, "- {}", broken.message);
            }
        }
        if !self.slower.is_empty() {
            text.push_str("\n## Slower queries\n\nMedian milliseconds per round trip, planning included.\n\n| query | pass | base | now | base planning | planning now |\n|---|---|---|---|---|---|\n");
            for slower in &self.slower {
                let planning = |figure: Option<f64>| {
                    figure.map_or_else(|| "-".to_owned(), |figure| format!("{figure:.2}"))
                };
                let _ = writeln!(
                    text,
                    "| {} | {} | {:.2} | {:.2} | {} | {} |",
                    slower.source,
                    slower.pass,
                    slower.base_ms,
                    slower.median_ms,
                    planning(slower.base_planning_ms),
                    planning(slower.planning_ms)
                );
            }
        }
        if !self.changed.is_empty() {
            text.push_str(
                "\n## Changed answers\n\n| query | pass | base | now |\n|---|---|---|---|\n",
            );
            for changed in &self.changed {
                let _ = writeln!(
                    text,
                    "| {} | {} | {} | {} |",
                    changed.source, changed.pass, changed.base, changed.answer
                );
            }
        }
        if !self.alone.is_empty() {
            text.push_str("\n## Measured without a base\n\n");
            for source in &self.alone {
                let _ = writeln!(text, "- {source}");
            }
        }
        if !self.sampled.is_empty() {
            text.push_str("\n## Sampled statistics\n\nEach side sampled these at random, so plans that depend on them can differ by chance.\n\n");
            for name in &self.sampled {
                let _ = writeln!(text, "- {name}");
            }
        }
        text
    }
}

/// `timing` against `before` when its median grew past both bounds.
fn grown(before: &Timing, timing: &Timing, limits: &Base) -> Option<Slower> {
    let base_ms = before.rls.as_ref()?.median_ms;
    let median_ms = timing.rls.as_ref()?.median_ms;
    (median_ms > base_ms * limits.ratio && median_ms - base_ms > limits.floor_ms).then(|| Slower {
        source: timing.source.clone(),
        pass: timing.pass.clone(),
        base_ms,
        median_ms,
        base_planning_ms: before.planning_ms,
        planning_ms: timing.planning_ms,
    })
}

#[cfg(test)]
mod tests {
    use std::time::Duration;

    use super::{Base, Comparison};
    use crate::{
        assess::{Assertion, Failure},
        generate::Pass,
        queries::Class,
        report::{Broken, Finding, Report},
        timing::{Latency, Outcome, Timing},
    };

    fn limits() -> Base {
        Base {
            template: "base".to_owned(),
            queries: Vec::new(),
            ratio: 1.2,
            floor_ms: 5.0,
        }
    }

    fn timing(source: &str, median_ms: u64, outcome: Outcome) -> Timing {
        Timing {
            source: source.to_owned(),
            persona: "member".to_owned(),
            class: Class::PointRead,
            pass: "base".to_owned(),
            outcome,
            rls: Latency::of(&mut [Duration::from_millis(median_ms)]),
            deferred: None,
            planning_ms: None,
        }
    }

    fn timed(timings: Vec<Timing>) -> Report {
        Report {
            timings,
            ..Report::default()
        }
    }

    fn failing(failures: &[(Assertion, Pass, &str)]) -> Report {
        Report {
            findings: vec![Finding {
                source: "q".to_owned(),
                failures: failures
                    .iter()
                    .map(|(assertion, pass, subject)| {
                        Failure::new(*assertion, *pass, subject, String::new())
                    })
                    .collect(),
                ..Finding::default()
            }],
            ..Report::default()
        }
    }

    #[test]
    fn a_median_must_pass_the_ratio_and_the_floor_to_be_slower() {
        let slower = |base: u64, now: u64| {
            !Comparison::new(
                timed(vec![timing("q", now, Outcome::Rows(1))]),
                timed(vec![timing("q", base, Outcome::Rows(1))]),
                &limits(),
            )
            .is_clean()
        };
        assert!(slower(20, 26));
        assert!(!slower(10, 15), "5 ms is the floor itself");
        assert!(!slower(100, 119), "19 percent is under the ratio");
        assert!(!slower(26, 20));
    }

    #[test]
    fn only_failures_the_base_lacks_are_added() {
        let base = failing(&[(Assertion::CallsFlat, Pass::Reach, "f()")]);
        let revision = failing(&[
            (Assertion::CallsFlat, Pass::Reach, "f()"),
            (Assertion::CallsFlat, Pass::Tenants, "f()"),
            (Assertion::WithinLimit, Pass::Base, "round trip"),
        ]);
        assert!(Comparison::new(revision.clone(), revision.clone(), &limits()).is_clean());
        let compared = Comparison::new(revision, base, &limits());
        let added: Vec<_> = compared.added[0]
            .failures
            .iter()
            .map(|failure| (failure.assertion, failure.pass))
            .collect();
        assert_eq!(
            added,
            [
                (Assertion::CallsFlat, Pass::Tenants),
                (Assertion::WithinLimit, Pass::Base)
            ]
        );
    }

    #[test]
    fn changed_answers_and_new_errors_are_reported_and_new_queries_are_not() {
        let base = timed(vec![timing("q", 1, Outcome::Rows(1))]);
        let changed = Comparison::new(
            timed(vec![timing("q", 1, Outcome::Refused("42501".to_owned()))]),
            base.clone(),
            &limits(),
        );
        assert_eq!(changed.changed.len(), 1);
        assert!(!changed.is_clean());

        let broken = Report {
            broken: vec![Broken {
                source: "q".to_owned(),
                message: "q fails".to_owned(),
            }],
            ..Report::default()
        };
        assert!(!Comparison::new(broken.clone(), Report::default(), &limits()).is_clean());
        assert!(Comparison::new(broken.clone(), broken, &limits()).is_clean());

        let new = Comparison::new(
            timed(vec![timing("new", 900, Outcome::Rows(1))]),
            base,
            &limits(),
        );
        assert!(new.is_clean());
        assert_eq!(new.alone, ["new"]);
    }
}
