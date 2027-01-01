//! What a schema revision changes for the known queries against its base
//! revision, both loaded with the same seed and timed in turns.

use std::{
    collections::BTreeSet,
    fmt::Write as _,
    path::{Path, PathBuf},
};

use serde::Serialize;

use crate::{
    assess::{Assertion, Failure, StageTime},
    error::Error,
    report::{self, Broken, Finding, KnownRun, Report},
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

impl Base {
    /// Whether `now_ms` is above `base_ms` by more than both bounds.
    fn slower(&self, base_ms: f64, now_ms: f64) -> bool {
        now_ms > base_ms * self.ratio && now_ms - base_ms > self.floor_ms
    }

    /// Whether `failure` of `source` is one the revision adds to the report
    /// `before` of the base.
    ///
    /// A measurement cut off is added when the same measurement of the base
    /// was faster by more than the bounds, the cut-off being the least time it
    /// takes. Counts are added only when every measurement of the base behind
    /// them finished.
    #[must_use]
    pub fn adds(&self, before: &Report, source: &str, failure: &Failure) -> bool {
        if before.breaks(source, failure) {
            return false;
        }
        let Some(run) = before.known.iter().find(|run| run.source == source) else {
            return true;
        };
        match (&failure.cut_off, failure.assertion) {
            (Some(now), _) => run
                .stages
                .of(now.pass, now.stage)
                .is_some_and(|base| self.slower(base.elapsed_ms, now.elapsed_ms)),
            (None, Assertion::WithinLimit) => true,
            (None, Assertion::RefusalNoDearer) => !run.refusal_unjudged,
            (None, _) => !run.stages.cut_off(),
        }
    }
}

/// How long one side took for a measurement.
#[derive(Clone, Copy, Debug, PartialEq, Serialize)]
pub struct Taken {
    pub milliseconds: f64,
    /// Whether it was cancelled at the known timeout after that time.
    pub cut_off: bool,
}

impl Taken {
    /// The time of an answer, its median unless it timed out.
    fn answer(timing: &Timing) -> Option<Self> {
        let (milliseconds, cut_off) = match (timing.timed_out_ms, &timing.rls) {
            (Some(milliseconds), _) => (milliseconds, true),
            (None, Some(latency)) => (latency.median_ms, false),
            (None, None) => return None,
        };
        Some(Self {
            milliseconds,
            cut_off,
        })
    }

    fn cell(taken: Option<Self>) -> String {
        match taken {
            None => "-".to_owned(),
            Some(taken) if taken.cut_off => format!("cut off at {:.2}", taken.milliseconds),
            Some(taken) => format!("{:.2}", taken.milliseconds),
        }
    }
}

impl From<&StageTime> for Taken {
    fn from(time: &StageTime) -> Self {
        Self {
            milliseconds: time.elapsed_ms,
            cut_off: time.cut_off,
        }
    }
}

/// A measurement the known timeout cancelled on one side or on both.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct CutOff {
    /// The known query and its variant.
    pub source: String,
    pub pass: String,
    /// The measurement of the scale assertions it was, or `answer` for the
    /// round trip.
    pub measurement: &'static str,
    /// Absent when the side did not get to this measurement.
    pub base: Option<Taken>,
    pub revision: Option<Taken>,
    /// Whether the revision fails for it.
    pub fails: bool,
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
    /// The measurements that reached the known timeout, whose queries are not
    /// compared by their counts.
    pub cut_off: Vec<CutOff>,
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
        let added: Vec<_> = revision
            .findings
            .iter()
            .filter_map(|finding| {
                let failures: Vec<_> = finding
                    .failures
                    .iter()
                    .filter(|failure| limits.adds(&base, &finding.source, failure))
                    .cloned()
                    .collect();
                (!failures.is_empty()).then(|| Finding {
                    failures,
                    ..finding.clone()
                })
            })
            .collect();
        let mut cut_off: Vec<_> = revision
            .known
            .iter()
            .flat_map(|run| {
                let before = base.known.iter().find(|before| before.source == run.source);
                stages_cut_off(before, run, &added)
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
                cut_off.extend(answer_cut_off(None, timing, false));
                continue;
            };
            let differs = before.outcome != timing.outcome
                && match (Taken::answer(before), timing.timed_out_ms) {
                    (Some(base), _) if base.cut_off => false,
                    (Some(base), Some(now)) => limits.slower(base.milliseconds, now),
                    _ => true,
                };
            cut_off.extend(answer_cut_off(Some(before), timing, differs));
            if differs {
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
            cut_off,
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

    /// The measurements cut off that do not fail the revision, which leave
    /// open whether it got worse.
    pub fn uncompared(&self) -> impl Iterator<Item = &CutOff> {
        self.cut_off.iter().filter(|cut_off| !cut_off.fails)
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
            text.push_str(if self.cut_off.is_empty() {
                "\nNothing got worse.\n"
            } else {
                "\nNothing that could be compared got worse. The measurements cut off could not.\n"
            });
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
        if !self.cut_off.is_empty() {
            text.push_str("\n## Cut off\n\nMilliseconds of the measurements the known timeout cancelled on either side. The counts of their queries are not compared, and one fails only when the base finished it faster by more than the bounds on slower queries.\n\n| query | pass | measurement | base | now | result |\n|---|---|---|---|---|---|\n");
            for cut_off in &self.cut_off {
                let _ = writeln!(
                    text,
                    "| {} | {} | {} | {} | {} | {} |",
                    cut_off.source,
                    cut_off.pass,
                    cut_off.measurement,
                    Taken::cell(cut_off.base),
                    Taken::cell(cut_off.revision),
                    if cut_off.fails {
                        "fails"
                    } else {
                        "not compared"
                    }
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

/// The measurements behind the counts of `run` that were cut off in it or in
/// the run `before` of the base. Those among the failures of `added` fail.
fn stages_cut_off(before: Option<&KnownRun>, run: &KnownRun, added: &[Finding]) -> Vec<CutOff> {
    let stages: BTreeSet<_> = before
        .into_iter()
        .chain([run])
        .flat_map(|run| run.stages.iter())
        .filter(|time| time.cut_off)
        .map(|time| (time.pass, time.stage))
        .collect();
    stages
        .into_iter()
        .map(|(pass, stage)| CutOff {
            source: run.source.clone(),
            pass: pass.name().to_owned(),
            measurement: stage.name(),
            base: before
                .and_then(|before| before.stages.of(pass, stage))
                .map(Taken::from),
            revision: run.stages.of(pass, stage).map(Taken::from),
            fails: added
                .iter()
                .filter(|finding| finding.source == run.source)
                .flat_map(|finding| &finding.failures)
                .filter_map(|failure| failure.cut_off)
                .any(|time| (time.pass, time.stage) == (pass, stage)),
        })
        .collect()
}

/// The answer `timing` when it or the one `before` of the base timed out.
fn answer_cut_off(before: Option<&Timing>, timing: &Timing, fails: bool) -> Option<CutOff> {
    let base = before.and_then(Taken::answer);
    let revision = Taken::answer(timing);
    base.into_iter()
        .chain(revision)
        .any(|taken| taken.cut_off)
        .then(|| CutOff {
            source: format!("known query {}", timing.source),
            pass: timing.pass.clone(),
            measurement: "answer",
            base,
            revision,
            fails,
        })
}

/// `timing` against `before` when its median grew past both bounds.
fn grown(before: &Timing, timing: &Timing, limits: &Base) -> Option<Slower> {
    let base_ms = before.rls.as_ref()?.median_ms;
    let median_ms = timing.rls.as_ref()?.median_ms;
    limits.slower(base_ms, median_ms).then(|| Slower {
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
        assess::{self, Assertion, Failure, Limits, Observation, Stage},
        generate::Pass,
        measure::{CANCELLED, Measurement},
        queries::Class,
        report::{Broken, Finding, KnownRun, Report},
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
            timed_out_ms: None,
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

    /// The report of a query whose `stage` took `seconds` on reach, with the
    /// failures `counts` when nothing was cut off.
    fn measured(
        stage: Stage,
        seconds: u64,
        cut_off: bool,
        counts: &[(Assertion, Pass, &str)],
    ) -> Report {
        let mut observation = Observation {
            class: Some(Class::ReachRead),
            ..Observation::default()
        };
        observation.stages.record(
            Pass::Reach,
            stage,
            &Measurement {
                error: cut_off.then(|| (CANCELLED.to_owned(), String::new())),
                elapsed: Duration::from_secs(seconds),
                ..Measurement::default()
            },
        );
        let limits = Limits {
            factor: 10,
            large: std::collections::BTreeSet::new(),
            large_by_pass: std::collections::BTreeMap::new(),
            array_checks: Vec::new(),
        };
        let mut report = failing(counts);
        if cut_off {
            report.findings[0].failures = assess::assess(&observation, &limits).0;
        }
        report.known = vec![KnownRun {
            source: "q".to_owned(),
            stages: observation.stages,
            ..KnownRun::default()
        }];
        report
    }

    /// Checks a cut-off of every measurement against the time of the same one
    /// on the base.
    #[test]
    fn a_cut_off_fails_only_against_a_clearly_faster_base() {
        for stage in [Stage::Statement, Stage::HelperBuilds, Stage::SnapshotForm] {
            let compared = |base_seconds| {
                Comparison::new(
                    measured(stage, 60, true, &[]),
                    measured(stage, base_seconds, false, &[]),
                    &limits(),
                )
            };
            let far = compared(1);
            assert_eq!(far.added[0].failures[0].assertion, Assertion::Finishes);
            assert!(far.cut_off[0].fails);
            assert_eq!(far.uncompared().count(), 0);

            let near = compared(55);
            assert!(near.is_clean(), "{}", near.markdown());
            assert_eq!(near.uncompared().count(), 1);
            let markdown = near.markdown();
            assert!(!markdown.contains("Nothing got worse."), "{markdown}");
            assert!(
                markdown.contains(&format!(
                    "| q | reach | {} | 55000.00 | cut off at 60000.00 | not compared |",
                    stage.name()
                )),
                "{markdown}"
            );
        }
    }

    /// Counts the base never completed cannot show that the revision added them.
    #[test]
    fn counts_are_not_added_against_a_base_cut_off() {
        let counts = [(Assertion::NoRepeatedReachBuild, Pass::Reach, "f()")];
        let revision = measured(Stage::HelperBuilds, 59, false, &counts);
        let compared = Comparison::new(
            revision.clone(),
            measured(Stage::HelperBuilds, 60, true, &[]),
            &limits(),
        );
        assert!(compared.is_clean(), "{}", compared.markdown());
        assert_eq!(compared.uncompared().count(), 1);

        let finished = measured(Stage::HelperBuilds, 59, false, &[]);
        assert!(!Comparison::new(revision, finished, &limits()).is_clean());
    }

    /// The admitted variant reaching the cut-off on the base leaves nothing to
    /// hold a refusal of the revision against.
    #[test]
    fn a_refusal_the_base_could_not_judge_is_not_added() {
        let refusal = [(Assertion::RefusalNoDearer, Pass::Reach, "tuples")];
        let revision = measured(Stage::Statement, 1, false, &refusal);
        let mut base = measured(Stage::Statement, 1, false, &[]);
        assert!(!Comparison::new(revision.clone(), base.clone(), &limits()).is_clean());
        base.known[0].refusal_unjudged = true;
        assert!(Comparison::new(revision, base, &limits()).is_clean());
    }

    #[test]
    fn a_timed_out_answer_changes_only_against_a_clearly_faster_base() {
        let timed_out = Timing {
            rls: None,
            timed_out_ms: Some(60_000.0),
            ..timing("q", 1, Outcome::TimedOut)
        };
        let finished = |milliseconds| timed(vec![timing("q", milliseconds, Outcome::Rows(1))]);
        let compared = |revision: Report, base: Report| {
            let compared = Comparison::new(revision, base, &limits());
            (compared.changed.len(), compared.uncompared().count())
        };
        let cut = timed(vec![timed_out]);
        assert_eq!(compared(cut.clone(), finished(1_000)), (1, 0));
        assert_eq!(compared(cut.clone(), finished(55_000)), (0, 1));
        assert_eq!(compared(finished(55_000), cut.clone()), (0, 1));
        assert_eq!(compared(cut.clone(), cut), (0, 1));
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
