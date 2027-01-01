//! The scale assertions over the measurements of one known query.

use std::collections::{BTreeMap, BTreeSet};

use serde::Serialize;

use crate::{
    generate::Pass,
    measure::{Build, Measurement},
    plan,
    queries::{Class, Variant},
};

/// One assertion of the scale check, numbered as the design numbers them.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize)]
pub enum Assertion {
    /// Every known query finishes within the known timeout.
    Finishes,
    /// Growing unrelated tenants leaves the tuples touched per relation unchanged.
    TenantsFlat,
    /// Growing the caller's reach leaves reach-independent statements
    /// unchanged and lets the rest grow at most in proportion.
    ReachBounded,
    /// No point read and no write scans a large table sequentially.
    NoSequentialScan,
    /// Helper calls per statement are equal on the base and the grown data.
    CallsFlat,
    /// No statement builds a reach-sized helper more than once.
    NoRepeatedReachBuild,
    /// A refused point read costs no more than an admitted one.
    RefusalNoDearer,
    /// No row filter and no policy check of a write compares several rows
    /// with a subquery's array element by element.
    NoArrayWalk,
    /// No nested statement rescans a transition table once per row of the
    /// other side of a nested loop.
    NoTransitionLoop,
    /// The median round trip of a known query stays within the limit its file
    /// sets.
    WithinLimit,
}

impl Assertion {
    #[must_use]
    pub const fn number(self) -> &'static str {
        match self {
            Self::Finishes => "0",
            Self::TenantsFlat => "1",
            Self::ReachBounded => "2",
            Self::NoSequentialScan => "3",
            Self::CallsFlat => "4",
            Self::NoRepeatedReachBuild => "5",
            Self::RefusalNoDearer => "2b",
            Self::NoArrayWalk => "6",
            Self::NoTransitionLoop => "7",
            Self::WithinLimit => "8",
        }
    }
}

/// One of the measurements of a known query on a database, each of which the
/// known timeout can cancel.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize)]
pub enum Stage {
    /// The counted runs of the statement.
    Statement,
    /// The run that records the helper results and the nested plans.
    HelperBuilds,
    /// The runs with every policy and view in snapshot form.
    SnapshotForm,
}

impl Stage {
    #[must_use]
    pub const fn name(self) -> &'static str {
        match self {
            Self::Statement => "statement",
            Self::HelperBuilds => "helper builds",
            Self::SnapshotForm => "snapshot form",
        }
    }
}

/// How long one measurement took.
#[derive(Clone, Copy, Debug, PartialEq, Serialize)]
pub struct StageTime {
    pub pass: Pass,
    pub stage: Stage,
    /// The least time it takes when `cut_off`.
    pub elapsed_ms: f64,
    /// Whether the known timeout cancelled it.
    pub cut_off: bool,
}

/// The time of every measurement of one known query in one variant.
#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Stages(Vec<StageTime>);

impl Stages {
    /// Adds the time of `measurement` and returns whether it was cut off.
    pub fn record(&mut self, pass: Pass, stage: Stage, measurement: &Measurement) -> bool {
        let cut_off = measurement.cancelled();
        self.0.push(StageTime {
            pass,
            stage,
            elapsed_ms: measurement.elapsed.as_secs_f64() * 1000.0,
            cut_off,
        });
        cut_off
    }

    pub fn iter(&self) -> impl Iterator<Item = &StageTime> {
        self.0.iter()
    }

    /// The time of `stage` on `pass`, if it ran.
    #[must_use]
    pub fn of(&self, pass: Pass, stage: Stage) -> Option<&StageTime> {
        self.iter()
            .find(|time| time.pass == pass && time.stage == stage)
    }

    /// Whether any measurement was cut off, which leaves the counts incomplete.
    #[must_use]
    pub fn cut_off(&self) -> bool {
        self.iter().any(|time| time.cut_off)
    }
}

/// What one known query in one variant measured on each database.
#[derive(Clone, Debug, Default)]
pub struct Observation {
    pub class: Option<Class>,
    pub variant: Option<Variant>,
    pub runs: BTreeMap<Pass, Measurement>,
    /// The runs with every policy and view in snapshot form.
    pub baselines: BTreeMap<Pass, Measurement>,
    pub builds: BTreeMap<Pass, Vec<Build>>,
    /// The plans of the statements the run nested, as `auto_explain` logs them.
    pub nested: BTreeMap<Pass, Vec<serde_json::Value>>,
    pub stages: Stages,
}

impl Observation {
    /// Tuples above the snapshot baseline, excluding sequential reads outside `large` when supplied.
    #[must_use]
    pub fn excess(&self, pass: Pass, large: Option<&BTreeSet<String>>) -> BTreeMap<String, u64> {
        let Some(run) = self.runs.get(&pass) else {
            return BTreeMap::new();
        };
        let baseline = self.baselines.get(&pass);
        run.tuples
            .iter()
            .map(|(relation, tuples)| {
                let counted = |measurement: &Measurement, total: u64| {
                    if large.is_some_and(|relations| !relations.contains(relation)) {
                        total.saturating_sub(
                            measurement
                                .sequential_tuples
                                .get(relation)
                                .copied()
                                .unwrap_or_default(),
                        )
                    } else {
                        total
                    }
                };
                let inherent = baseline.map_or(0, |baseline| {
                    counted(
                        baseline,
                        baseline.tuples.get(relation).copied().unwrap_or_default(),
                    )
                });
                (
                    relation.clone(),
                    counted(run, *tuples).saturating_sub(inherent),
                )
            })
            .filter(|(_, tuples)| *tuples > 0)
            .collect()
    }
}

/// A broken assertion.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Failure {
    pub assertion: Assertion,
    /// The database whose run broke it.
    pub pass: Pass,
    /// The relation, function or helper call it concerns.
    pub subject: String,
    pub detail: String,
    /// The tuples a growth failure's relation touched over its snapshot form.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub tuples: Option<TupleGrowth>,
    /// The measurement that did not finish.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cut_off: Option<StageTime>,
    /// The policies and views whose snapshot form alone clears it.
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub cleared_by: Vec<String>,
}

/// The tuples a relation touched over its snapshot form on base and on the
/// grown database.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize)]
pub struct TupleGrowth {
    pub base: u64,
    pub grown: u64,
}

impl Failure {
    #[must_use]
    pub fn new(assertion: Assertion, pass: Pass, subject: &str, detail: String) -> Self {
        Self {
            assertion,
            pass,
            subject: subject.to_owned(),
            detail,
            tuples: None,
            cut_off: None,
            cleared_by: Vec::new(),
        }
    }

    /// Whether `other` breaks the same assertion on the same database for the
    /// same subject.
    #[must_use]
    pub fn matches(&self, other: &Self) -> bool {
        self.assertion == other.assertion
            && self.pass == other.pass
            && self.subject == other.subject
    }
}

/// The limits the assertions apply.
#[derive(Clone, Debug)]
pub struct Limits {
    pub factor: u64,
    /// Relations at least as large as the design's large tables.
    pub large: BTreeSet<String>,
    /// Relations meeting the large-table threshold on each database.
    pub large_by_pass: BTreeMap<Pass, BTreeSet<String>>,
    /// The policy checks that compare each written row with a subquery's
    /// array, which plans never show.
    pub array_checks: Vec<ArrayCheck>,
}

/// A policy whose `WITH CHECK` compares the written row with a subquery's
/// array element by element.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ArrayCheck {
    /// The table, unqualified as plans without `VERBOSE` name it.
    pub table: String,
    /// The plan operation the check applies to, `Insert` or `Update`.
    pub operation: &'static str,
    pub policy: String,
}

/// Every assertion `observation` breaks, and the notes the report lists
/// without failing, such as repeated calls whose cost stays flat and counts
/// that dropped on the grown data.
///
/// An observation with a measurement cut off breaks [`Assertion::Finishes`]
/// alone, since its counts are incomplete.
///
/// # Panics
///
/// Panics on an observation without its class.
#[must_use]
pub fn assess(observation: &Observation, limits: &Limits) -> (Vec<Failure>, Vec<String>) {
    let cancelled: Vec<Failure> = observation
        .stages
        .iter()
        .filter(|time| time.cut_off)
        .map(|time| {
            let stage = time.stage.name();
            Failure {
                cut_off: Some(*time),
                ..Failure::new(
                    Assertion::Finishes,
                    time.pass,
                    stage,
                    format!(
                        "the {stage} measurement was cancelled at the known timeout after {:.2} ms",
                        time.elapsed_ms
                    ),
                )
            }
        })
        .collect();
    if !cancelled.is_empty() {
        return (cancelled, Vec::new());
    }
    let mut failures = Vec::new();
    let mut notes = Vec::new();
    let class = observation.class.expect("an observation names its class");
    let flat = class.reach_independent() || observation.variant == Some(Variant::Unreachable);
    for pass in [Pass::Tenants, Pass::Reach] {
        if !observation.runs.contains_key(&pass) {
            continue;
        }
        let large = limits.large_by_pass.get(&pass);
        let base = observation.excess(Pass::Base, large);
        let grown = observation.excess(pass, large);
        let proportional = pass == Pass::Reach && !flat;
        for (relation, before, after) in growth(&base, &grown) {
            let allowed = if proportional {
                before.saturating_mul(limits.factor)
            } else {
                before
            };
            let change = format!(
                "{relation} touched {before} tuples over the snapshot form on base and {after} on {}",
                pass.name()
            );
            if after > allowed {
                let (assertion, bound) = if pass == Pass::Tenants {
                    (Assertion::TenantsFlat, "unchanged")
                } else if proportional {
                    (Assertion::ReachBounded, "at most proportional")
                } else {
                    (Assertion::ReachBounded, "unchanged")
                };
                failures.push(Failure {
                    tuples: Some(TupleGrowth {
                        base: before,
                        grown: after,
                    }),
                    ..Failure::new(
                        assertion,
                        pass,
                        relation,
                        format!("{change}, expected {bound}"),
                    )
                });
            } else if after < before {
                notes.push(format!("{change}, a plan change"));
            }
        }
    }
    if class.forbids_sequential_scans() {
        for (pass, run) in &observation.runs {
            for (relation, scans) in &run.sequential_scans {
                if limits.large.contains(relation) {
                    failures.push(Failure::new(
                        Assertion::NoSequentialScan,
                        *pass,
                        relation,
                        format!("{scans} sequential scans of {relation}"),
                    ));
                }
            }
        }
    }
    calls(observation, &mut failures, &mut notes);
    notes.extend(repeated_builds(observation, &mut failures));
    array_walks(observation, limits, &mut failures);
    transition_loops(observation, &mut failures);
    (failures, notes)
}

/// Fails helper calls that grow with the data, and notes calls that drop and
/// functions called more than once outside the set-returning builds.
fn calls(observation: &Observation, failures: &mut Vec<Failure>, notes: &mut Vec<String>) {
    let base_calls = observation
        .runs
        .get(&Pass::Base)
        .map_or_else(BTreeMap::new, |run| run.calls.clone());
    for (pass, run) in observation
        .runs
        .iter()
        .filter(|(pass, _)| **pass != Pass::Base)
    {
        for (function, before, after) in growth(&base_calls, &run.calls) {
            let change = format!(
                "{function} called {before} times on base and {after} on {}",
                pass.name()
            );
            if after > before {
                failures.push(Failure::new(Assertion::CallsFlat, *pass, function, change));
            } else if after < before {
                notes.push(format!("{change}, a plan change"));
            }
        }
    }
    let built: BTreeSet<&str> = observation
        .builds
        .get(&Pass::Base)
        .into_iter()
        .flatten()
        .map(|build| build.function.as_str())
        .collect();
    for (function, calls) in &base_calls {
        let name = function.split('(').next().unwrap_or_default();
        if *calls > 1 && !built.contains(name) {
            notes.push(format!("{function} called {calls} times on base"));
        }
    }
}

/// Fails every reach-sized helper built more than once in one statement, a
/// helper being reach-sized when its output grows between the base and the
/// grown reach for the persona running the statement.
fn repeated_builds(observation: &Observation, failures: &mut Vec<Failure>) -> Vec<String> {
    let summarize = |pass: Pass| {
        let mut calls: BTreeMap<String, (u64, u64)> = BTreeMap::new();
        for build in observation.builds.get(&pass).into_iter().flatten() {
            let entry = calls.entry(build.call()).or_default();
            entry.0 += 1;
            entry.1 = entry.1.max(build.rows);
        }
        calls
    };
    let base = summarize(Pass::Base);
    let reach = summarize(Pass::Reach);
    let mut notes = Vec::new();
    let calls: BTreeSet<&String> = base.keys().chain(reach.keys()).collect();
    for call in calls {
        let (base_count, base_rows) = base.get(call).copied().unwrap_or_default();
        let (reach_count, reach_rows) = reach.get(call).copied().unwrap_or_default();
        let count = base_count.max(reach_count);
        if count < 2 {
            continue;
        }
        let pass = if reach_count >= base_count {
            Pass::Reach
        } else {
            Pass::Base
        };
        let detail = format!(
            "{call} built {base_count} times returning up to {base_rows} rows on base, {reach_count} times returning up to {reach_rows} with 10 times the reach"
        );
        if reach_rows > base_rows {
            failures.push(Failure::new(
                Assertion::NoRepeatedReachBuild,
                pass,
                call,
                detail,
            ));
        } else {
            notes.push(detail);
        }
    }
    notes
}

/// Fails every plan node that compares more than one row with a subquery's
/// array element by element, and every policy check doing so for more than
/// one written row, on the database where it examined the most.
fn array_walks(observation: &Observation, limits: &Limits, failures: &mut Vec<Failure>) {
    let mut walks: BTreeMap<String, (Pass, f64, bool)> = BTreeMap::new();
    let mut widen = |subject: String, pass: Pass, examined: f64, written: bool| {
        let entry = walks.entry(subject).or_insert((pass, examined, written));
        if examined > entry.1 {
            *entry = (pass, examined, written);
        }
    };
    for (pass, run) in &observation.runs {
        let Some(plan) = run.plan.as_ref() else {
            continue;
        };
        for (node, examined) in plan::array_walks(plan) {
            widen(node, *pass, examined, false);
        }
        if let Some((operation, table, fed)) = plan::written(plan) {
            for check in limits
                .array_checks
                .iter()
                .filter(|check| check.table == table && check.operation == operation)
            {
                widen(
                    format!("policy {} on {table}", check.policy),
                    *pass,
                    fed,
                    true,
                );
            }
        }
    }
    for (subject, (pass, examined, written)) in walks {
        if examined > 1.0 {
            let compared = if written {
                format!("checked each of {examined:.0} written rows against")
            } else {
                format!("compared each of {examined:.0} rows with")
            };
            failures.push(Failure::new(
                Assertion::NoArrayWalk,
                pass,
                &subject,
                format!(
                    "{subject} {compared} a subquery's array element by element on {}",
                    pass.name()
                ),
            ));
        }
    }
}

/// Fails every nested statement that rescans a transition table once per
/// row of the other side of a nested loop, on each database where it did.
fn transition_loops(observation: &Observation, failures: &mut Vec<Failure>) {
    for (pass, plans) in &observation.nested {
        for nested in plans {
            let text = nested
                .get("Query Text")
                .and_then(serde_json::Value::as_str)
                .unwrap_or_default();
            let statement: String = text
                .split_whitespace()
                .collect::<Vec<_>>()
                .join(" ")
                .chars()
                .take(120)
                .collect();
            for (table, rows) in plan::transition_loops(nested) {
                failures.push(Failure::new(
                    Assertion::NoTransitionLoop,
                    *pass,
                    &format!("transition table {table}"),
                    format!(
                        "{statement} read {rows:.0} rows of {table} by rescanning it per row on {}",
                        pass.name()
                    ),
                ));
            }
        }
    }
}

/// Fails a refused point read whose policies and helpers touch more tuples
/// than the admitted one's on any database.
#[must_use]
pub fn refusal(admitted: &Observation, refused: &Observation) -> Vec<Failure> {
    let total = |observation: &Observation, pass: Pass| {
        observation.excess(pass, None).values().sum::<u64>()
    };
    let mut failures = Vec::new();
    for pass in refused
        .runs
        .keys()
        .filter(|pass| admitted.runs.contains_key(pass))
    {
        let (refused_tuples, admitted_tuples) = (total(refused, *pass), total(admitted, *pass));
        if refused_tuples > admitted_tuples {
            failures.push(Failure::new(
                Assertion::RefusalNoDearer,
                *pass,
                "tuples",
                format!(
                    "the refused variant touched {refused_tuples} tuples over the snapshot form and the admitted one {admitted_tuples}"
                ),
            ));
        }
    }
    failures
}

/// Every key of either count with its value before and after.
fn growth<'a>(
    before: &'a BTreeMap<String, u64>,
    after: &'a BTreeMap<String, u64>,
) -> impl Iterator<Item = (&'a str, u64, u64)> {
    let keys: BTreeSet<&String> = before.keys().chain(after.keys()).collect();
    keys.into_iter().map(|key| {
        (
            key.as_str(),
            before.get(key).copied().unwrap_or_default(),
            after.get(key).copied().unwrap_or_default(),
        )
    })
}

#[cfg(test)]
mod tests {
    use std::collections::BTreeSet;

    use super::{ArrayCheck, Assertion, Limits, Observation, Stage, assess, refusal};
    use crate::{
        generate::Pass,
        measure::{Build, Measurement},
        queries::{Class, Variant},
    };

    fn measurement(tuples: &[(&str, u64)], calls: &[(&str, u64)]) -> Measurement {
        Measurement {
            tuples: tuples
                .iter()
                .map(|(relation, count)| ((*relation).to_owned(), *count))
                .collect(),
            calls: calls
                .iter()
                .map(|(function, count)| ((*function).to_owned(), *count))
                .collect(),
            ..Measurement::default()
        }
    }

    fn observation(
        class: Class,
        base: Measurement,
        tenants: Measurement,
        reach: Measurement,
    ) -> Observation {
        Observation {
            class: Some(class),
            variant: Some(Variant::Reachable),
            runs: [
                (Pass::Base, base),
                (Pass::Tenants, tenants),
                (Pass::Reach, reach),
            ]
            .into_iter()
            .collect(),
            ..Observation::default()
        }
    }

    fn limits() -> Limits {
        Limits {
            factor: 10,
            large: ["public.resources".to_owned()]
                .into_iter()
                .collect::<BTreeSet<_>>(),
            large_by_pass: Pass::ALL
                .into_iter()
                .map(|pass| (pass, ["public.resources".to_owned()].into_iter().collect()))
                .collect(),
            array_checks: Vec::new(),
        }
    }

    fn broken(observation: &Observation) -> Vec<Assertion> {
        assess(observation, &limits())
            .0
            .iter()
            .map(|failure| failure.assertion)
            .collect()
    }

    /// Measures mixed sequential and index reads of one relation.
    fn scan_measurement(sequential: u64, index: u64) -> Measurement {
        Measurement {
            sequential_tuples: [("public.blocks".to_owned(), sequential)]
                .into_iter()
                .collect(),
            ..measurement(&[("public.blocks", sequential + index)], &[])
        }
    }

    /// Checks growth with the measured database's relation classification.
    fn scan_growth(pass: Pass, large: bool, index_growth: bool) -> Vec<Assertion> {
        let base = scan_measurement(40, 4);
        let grown = scan_measurement(400, if index_growth { 5 } else { 4 });
        let mut observed = observation(Class::PointRead, base.clone(), base.clone(), base);
        observed.runs.insert(pass, grown);
        let mut bounds = limits();
        if large {
            bounds
                .large_by_pass
                .get_mut(&pass)
                .unwrap()
                .insert("public.blocks".to_owned());
        }
        assess(&observed, &bounds)
            .0
            .into_iter()
            .map(|failure| failure.assertion)
            .collect()
    }

    /// Small sequential scans do not count toward tenant growth.
    #[test]
    fn small_tenant_sequential_growth_passes() {
        assert_eq!(scan_growth(Pass::Tenants, false, false), []);
    }

    /// Small index scans count toward tenant growth.
    #[test]
    fn small_tenant_index_growth_fails() {
        assert_eq!(
            scan_growth(Pass::Tenants, false, true),
            [Assertion::TenantsFlat]
        );
    }

    /// Relations large only on tenants retain sequential accounting.
    #[test]
    fn large_tenant_sequential_growth_fails() {
        assert_eq!(
            scan_growth(Pass::Tenants, true, false),
            [Assertion::TenantsFlat]
        );
    }

    /// Small sequential scans do not count toward reach growth.
    #[test]
    fn small_reach_sequential_growth_passes() {
        assert_eq!(scan_growth(Pass::Reach, false, false), []);
    }

    /// Small index scans count toward reach growth.
    #[test]
    fn small_reach_index_growth_fails() {
        assert_eq!(
            scan_growth(Pass::Reach, false, true),
            [Assertion::ReachBounded]
        );
    }

    /// Snapshot subtraction uses index tuples on both databases.
    #[test]
    fn small_scan_baselines_use_matching_counts() {
        let mut observed = observation(
            Class::PointRead,
            scan_measurement(100, 4),
            scan_measurement(40, 5),
            scan_measurement(200, 4),
        );
        observed.baselines = [
            (Pass::Base, scan_measurement(90, 2)),
            (Pass::Tenants, scan_measurement(0, 3)),
            (Pass::Reach, scan_measurement(150, 2)),
        ]
        .into_iter()
        .collect();
        assert_eq!(broken(&observed), []);
        observed.runs.insert(Pass::Tenants, scan_measurement(0, 6));
        assert_eq!(broken(&observed), [Assertion::TenantsFlat]);
    }

    #[test]
    fn flat_point_reads_pass_and_growing_ones_fail() {
        let flat = measurement(&[("public.resources", 3)], &[("authz.caller_id()", 1)]);
        assert_eq!(
            broken(&observation(
                Class::PointRead,
                flat.clone(),
                flat.clone(),
                flat.clone()
            )),
            []
        );
        let reach = measurement(&[("public.resources", 4)], &[("authz.caller_id()", 1)]);
        assert_eq!(
            broken(&observation(
                Class::PointRead,
                flat.clone(),
                flat.clone(),
                reach
            )),
            [Assertion::ReachBounded]
        );
        let tenants = measurement(
            &[("public.resources", 3), ("public.grants", 1)],
            &[("authz.caller_id()", 1)],
        );
        assert_eq!(
            broken(&observation(Class::PointRead, flat.clone(), tenants, flat)),
            [Assertion::TenantsFlat]
        );
    }

    #[test]
    fn reach_reads_grow_at_most_in_proportion() {
        let base = measurement(&[("public.resources", 100)], &[]);
        let bounded = measurement(&[("public.resources", 1000)], &[]);
        let unbounded = measurement(&[("public.resources", 1001)], &[]);
        assert_eq!(
            broken(&observation(
                Class::ReachRead,
                base.clone(),
                base.clone(),
                bounded
            )),
            []
        );
        assert_eq!(
            broken(&observation(
                Class::ReachRead,
                base.clone(),
                base,
                unbounded
            )),
            [Assertion::ReachBounded]
        );
    }

    #[test]
    fn calls_that_track_rows_and_sequential_scans_fail() {
        let base = measurement(&[], &[("authz.acting_installation_id()", 2)]);
        let grown = measurement(&[], &[("authz.acting_installation_id()", 20)]);
        assert_eq!(
            broken(&observation(
                Class::ListRead,
                base.clone(),
                base.clone(),
                grown
            )),
            [Assertion::CallsFlat]
        );
        let mut scanning = base.clone();
        scanning
            .sequential_scans
            .insert("public.resources".to_owned(), 1);
        assert_eq!(
            broken(&observation(
                Class::PointRead,
                scanning.clone(),
                base.clone(),
                base
            )),
            [Assertion::NoSequentialScan]
        );
    }

    #[test]
    fn repeated_reach_sized_builds_fail_and_flat_ones_are_noted() {
        let build = |function: &str, rows| Build {
            function: function.to_owned(),
            arguments: vec!["admin".to_owned()],
            rows,
        };
        let mut duplicated = observation(
            Class::ReachRead,
            Measurement::default(),
            Measurement::default(),
            Measurement::default(),
        );
        duplicated.builds.insert(
            Pass::Base,
            vec![
                build("authz.organization_kinds_with", 10),
                build("authz.organization_kinds_with", 10),
                build("authz.blocking", 0),
                build("authz.blocking", 0),
            ],
        );
        duplicated.builds.insert(
            Pass::Reach,
            vec![
                build("authz.organization_kinds_with", 100),
                build("authz.organization_kinds_with", 100),
                build("authz.blocking", 0),
                build("authz.blocking", 0),
            ],
        );
        let (failures, notes) = assess(&duplicated, &limits());
        assert_eq!(failures.len(), 1);
        assert_eq!(failures[0].assertion, Assertion::NoRepeatedReachBuild);
        assert!(
            failures[0]
                .detail
                .contains("authz.organization_kinds_with(admin)")
        );
        assert_eq!(notes.len(), 1);
        assert!(notes[0].contains("authz.blocking(admin)"));

        let mut single = duplicated.clone();
        single
            .builds
            .insert(Pass::Base, vec![build("authz.organization_kinds_with", 10)]);
        single.builds.insert(
            Pass::Reach,
            vec![build("authz.organization_kinds_with", 100)],
        );
        assert_eq!(assess(&single, &limits()).0, []);
    }

    #[test]
    fn array_walks_over_several_rows_fail() {
        let planned = |filtered: f64| Measurement {
            plan: Some(serde_json::json!([{"Plan": {
                "Node Type": "Seq Scan", "Relation Name": "resources",
                "Filter": "(id = ANY ((InitPlan 1).col1))",
                "Actual Rows": 1.0, "Rows Removed by Filter": filtered, "Actual Loops": 1.0
            }}])),
            ..Measurement::default()
        };
        let listed = observation(
            Class::ReachRead,
            planned(99.0),
            planned(999.0),
            planned(199.0),
        );
        let (failures, _) = assess(&listed, &limits());
        assert_eq!(failures.len(), 1, "{failures:#?}");
        assert_eq!(failures[0].assertion, Assertion::NoArrayWalk);
        assert_eq!(failures[0].pass, Pass::Tenants);
        assert_eq!(failures[0].subject, "Seq Scan on resources");

        let single = observation(Class::PointRead, planned(0.0), planned(0.0), planned(0.0));
        assert_eq!(assess(&single, &limits()).0, []);
    }

    #[test]
    fn bulk_writes_through_array_checks_fail() {
        let wrote = |operation: &str, fed: f64| Measurement {
            plan: Some(serde_json::json!([{"Plan": {
                "Node Type": "ModifyTable", "Operation": operation, "Relation Name": "resources",
                "Actual Rows": 0.0, "Actual Loops": 1.0,
                "Plans": [{"Node Type": "Index Scan", "Parent Relationship": "Outer",
                  "Actual Rows": fed, "Actual Loops": 1.0}]
            }}])),
            ..Measurement::default()
        };
        let checked = Limits {
            array_checks: vec![ArrayCheck {
                table: "resources".to_owned(),
                operation: "Update",
                policy: "resources_update".to_owned(),
            }],
            ..limits()
        };
        let bulk = observation(
            Class::BulkWrite,
            wrote("Update", 20.0),
            wrote("Update", 20.0),
            wrote("Update", 200.0),
        );
        let (failures, _) = assess(&bulk, &checked);
        assert_eq!(failures.len(), 1, "{failures:#?}");
        assert_eq!(failures[0].assertion, Assertion::NoArrayWalk);
        assert_eq!(failures[0].pass, Pass::Reach);
        assert_eq!(failures[0].subject, "policy resources_update on resources");

        let single = observation(
            Class::SingleRowWrite,
            wrote("Update", 1.0),
            wrote("Update", 1.0),
            wrote("Update", 1.0),
        );
        assert_eq!(assess(&single, &checked).0, []);
        let inserted = observation(
            Class::BulkWrite,
            wrote("Insert", 20.0),
            wrote("Insert", 20.0),
            wrote("Insert", 20.0),
        );
        assert_eq!(assess(&inserted, &checked).0, []);
    }

    #[test]
    fn refusals_dearer_than_admissions_fail() {
        let cheap = observation(
            Class::PointRead,
            measurement(&[("public.resources", 1)], &[]),
            Measurement::default(),
            Measurement::default(),
        );
        let dear = observation(
            Class::PointRead,
            measurement(&[("public.resources", 5)], &[]),
            Measurement::default(),
            Measurement::default(),
        );
        assert_eq!(refusal(&dear, &cheap), []);
        assert_eq!(
            refusal(&cheap, &dear)[0].assertion,
            Assertion::RefusalNoDearer
        );
    }

    /// Whichever measurement is cut off, the counts of the others are not judged.
    #[test]
    fn a_cancelled_measurement_fails_only_for_not_finishing() {
        let cancelled = Measurement {
            error: Some((
                "57014".to_owned(),
                "canceling statement due to statement timeout".to_owned(),
            )),
            ..measurement(&[("public.resources", 9)], &[])
        };
        for stage in [Stage::Statement, Stage::HelperBuilds, Stage::SnapshotForm] {
            let mut observed = observation(
                Class::PointRead,
                measurement(&[("public.resources", 1)], &[]),
                measurement(&[("public.resources", 9)], &[]),
                measurement(&[("public.resources", 9)], &[]),
            );
            assert_eq!(broken(&observed).len(), 2);
            observed.stages.record(Pass::Tenants, stage, &cancelled);
            let (failures, notes) = assess(&observed, &limits());
            assert_eq!(
                failures
                    .iter()
                    .map(|failure| (failure.assertion, failure.pass, failure.subject.as_str()))
                    .collect::<Vec<_>>(),
                [(Assertion::Finishes, Pass::Tenants, stage.name())]
            );
            assert_eq!(notes, Vec::<String>::new());
        }
    }

    #[test]
    fn inherent_scans_are_subtracted_and_decreases_only_noted() {
        let mut scan = observation(
            Class::ReachRead,
            measurement(&[("public.resources", 2_202)], &[]),
            measurement(&[("public.resources", 20_202)], &[]),
            measurement(&[("public.resources", 2_202)], &[]),
        );
        scan.baselines = [
            (Pass::Base, measurement(&[("public.resources", 2_200)], &[])),
            (
                Pass::Tenants,
                measurement(&[("public.resources", 20_200)], &[]),
            ),
            (
                Pass::Reach,
                measurement(&[("public.resources", 2_200)], &[]),
            ),
        ]
        .into_iter()
        .collect();
        assert_eq!(broken(&scan), []);
        scan.runs.insert(
            Pass::Tenants,
            measurement(&[("public.resources", 20_203)], &[]),
        );
        assert_eq!(broken(&scan), [Assertion::TenantsFlat]);
        scan.runs.insert(
            Pass::Tenants,
            measurement(&[("public.resources", 20_201)], &[]),
        );
        let (failures, notes) = assess(&scan, &limits());
        assert_eq!(failures, []);
        assert!(
            notes.iter().any(|note| note.ends_with("a plan change")),
            "{notes:?}"
        );
    }
}
