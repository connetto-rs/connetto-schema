//! The findings of a run and the directory they are written to.

use std::{
    collections::BTreeMap,
    fmt::Write as _,
    fs,
    path::{Path, PathBuf},
};

use serde::Serialize;

use crate::{
    assess::Failure,
    error::Error,
    fga::Load,
    probe::Probed,
    timing::{Latency, Outcome, Timing},
};

/// One statement whose cost the check rejects.
#[derive(Clone, Debug, Default, Serialize)]
pub struct Finding {
    /// The known query and variant, or the SQLsmith run, it came from.
    pub source: String,
    pub persona: String,
    pub statement: String,
    /// The SQLsmith statement it was reduced from.
    pub original: Option<String>,
    /// The broken scale assertions of a known query.
    pub failures: Vec<Failure>,
    /// The tuples or time on the real side against the comparator.
    pub comparison: Option<String>,
    /// The policies and views whose snapshot form removes the cost.
    pub blamed: Vec<String>,
    /// The largest helper result built for the statement.
    pub helper: Option<String>,
    /// The scan node that returned the most rows.
    pub node: Option<String>,
    /// Databases whose plan differs in shape from the base plan.
    pub notes: Vec<String>,
    #[serde(skip)]
    pub plans: Vec<(String, serde_json::Value)>,
    #[serde(skip)]
    pub nested: Vec<String>,
}

/// What one SQLsmith run generated and what became of it.
#[derive(Clone, Debug, Default, Serialize)]
pub struct SmithRun {
    pub persona: String,
    pub seed: u64,
    pub generated: usize,
    pub unparsed: usize,
    pub within: usize,
    pub hits: usize,
    pub dropped: BTreeMap<String, usize>,
    #[serde(skip)]
    pub statements: Vec<String>,
}

/// The shared buffers one known query in one variant used per database, a
/// figure the report shows and never fails on.
#[derive(Clone, Debug, Default, Serialize)]
pub struct KnownRun {
    pub source: String,
    pub buffers: BTreeMap<String, u64>,
    pub failed: bool,
}

/// Everything a run reports.
#[derive(Clone, Debug, Default, Serialize)]
pub struct Report {
    pub commit: String,
    pub seed: u64,
    pub major: i32,
    pub findings: Vec<Finding>,
    /// Observations that do not fail the check, such as helpers built more
    /// than once whose result stays flat.
    pub notes: Vec<String>,
    pub known: Vec<KnownRun>,
    /// Known queries that raised an error, so the list needs fixing.
    pub broken: Vec<String>,
    pub smith: Vec<SmithRun>,
    /// The `OpenFGA` store each pass loaded, when the run compares it.
    pub fga: Vec<Load>,
    /// The answer latency of each known query, variant and pass, when the run
    /// compares `OpenFGA` with row-level security.
    pub timings: Vec<Timing>,
}

impl Report {
    /// The directory under `root` a run of this commit, seed and major goes to.
    #[must_use]
    pub fn directory(&self, root: &Path) -> PathBuf {
        root.join(format!("{}-{}", self.commit, self.seed))
            .join(format!("pg{}", self.major))
    }

    /// Writes the report under `root` and returns its directory.
    ///
    /// # Errors
    ///
    /// Returns the first error writing a file.
    pub fn write(&self, root: &Path) -> Result<PathBuf, Error> {
        let directory = self.directory(root);
        for child in ["plans", "nested", "smith"] {
            create(&directory.join(child))?;
        }
        write(
            &directory.join("findings.json"),
            &serde_json::to_string_pretty(self)?,
        )?;
        write(&directory.join("findings.md"), &self.markdown())?;
        for (index, finding) in self.findings.iter().enumerate() {
            for (label, plan) in &finding.plans {
                write(
                    &directory
                        .join("plans")
                        .join(format!("{index}-{label}.json")),
                    &serde_json::to_string_pretty(plan)?,
                )?;
            }
            if !finding.nested.is_empty() {
                write(
                    &directory.join("nested").join(format!("{index}.json")),
                    &finding.nested.join("\n"),
                )?;
            }
        }
        for run in &self.smith {
            let statements = run
                .statements
                .iter()
                .fold(String::new(), |mut text, statement| {
                    let _ = writeln!(text, "{statement};");
                    text
                });
            write(
                &directory.join("smith").join(format!("{}.sql", run.persona)),
                &statements,
            )?;
        }
        Ok(directory)
    }

    /// The findings as Markdown.
    #[must_use]
    pub fn markdown(&self) -> String {
        let mut text = format!(
            "# Performance check of {} on PostgreSQL {}\n\nSeed {}. {} findings.\n",
            self.commit,
            self.major,
            self.seed,
            self.findings.len()
        );
        for (index, finding) in self.findings.iter().enumerate() {
            let _ = write!(
                text,
                "\n## {index}. {} as `{}`\n\n```sql\n{}\n```\n\n",
                finding.source, finding.persona, finding.statement
            );
            for failure in &finding.failures {
                let cleared = if failure.cleared_by.is_empty() {
                    String::new()
                } else {
                    format!(" (cleared by {})", failure.cleared_by.join(", "))
                };
                let _ = writeln!(
                    text,
                    "- assertion {} on {}: {}{cleared}",
                    failure.assertion.number(),
                    failure.pass.name(),
                    failure.detail
                );
            }
            if let Some(comparison) = &finding.comparison {
                let _ = writeln!(text, "- {comparison}");
            }
            let blamed = if finding.blamed.is_empty() {
                "no single policy or view".to_owned()
            } else {
                finding.blamed.join(", ")
            };
            let _ = writeln!(text, "- blamed: {blamed}");
            if let Some(helper) = &finding.helper {
                let _ = writeln!(text, "- largest helper build: `{helper}`");
            }
            if let Some(node) = &finding.node {
                let _ = writeln!(text, "- heaviest scan: {node}");
            }
            for note in &finding.notes {
                let _ = writeln!(text, "- {note}");
            }
            if let Some(original) = &finding.original {
                let _ = write!(text, "\nReduced from\n\n```sql\n{original}\n```\n");
            }
        }
        if !self.broken.is_empty() {
            text.push_str("\n## Broken known queries\n\n");
            for broken in &self.broken {
                let _ = writeln!(text, "- {broken}");
            }
        }
        if !self.known.is_empty() {
            text.push_str(
                "\n## Known queries\n\nShared buffers hit or read per database.\n\n| query | base | tenants | reach | result |\n|---|---|---|---|---|\n",
            );
            for run in &self.known {
                let buffers = |pass: &str| {
                    run.buffers
                        .get(pass)
                        .map_or_else(|| "-".to_owned(), u64::to_string)
                };
                let _ = writeln!(
                    text,
                    "| {} | {} | {} | {} | {} |",
                    run.source,
                    buffers("base"),
                    buffers("tenants"),
                    buffers("reach"),
                    if run.failed { "fails" } else { "passes" }
                );
            }
        }
        if !self.notes.is_empty() {
            text.push_str("\n## Notes\n\n");
            for note in &self.notes {
                let _ = writeln!(text, "- {note}");
            }
        }
        if !self.smith.is_empty() {
            text.push_str("\n## SQLsmith\n\n| persona | seed | generated | unparsed | within | hits | dropped |\n|---|---|---|---|---|---|---|\n");
            for run in &self.smith {
                let dropped: usize = run.dropped.values().sum();
                let _ = writeln!(
                    text,
                    "| {} | {} | {} | {} | {} | {} | {dropped} |",
                    run.persona, run.seed, run.generated, run.unparsed, run.within, run.hits
                );
            }
        }
        stores(&mut text, &self.fga);
        timings(&mut text, &self.timings);
        text
    }
}

/// Appends the table of `loads` to `text`, nothing when the run loaded no
/// store.
fn stores(text: &mut String, loads: &[Load]) {
    if loads.is_empty() {
        return;
    }
    text.push_str("\n## OpenFGA stores\n\nMilliseconds per stage, tuple query rows and distinct tuples written.\n\n| pass | translation | model | extraction | upload | rows | tuples | conditional |\n|---|---|---|---|---|---|---|---|\n");
    for load in loads {
        let tuples: usize = load.tuples.values().sum();
        let _ = writeln!(
            text,
            "| {} | {:.0} | {:.0} | {:.0} | {:.0} | {} | {tuples} | {} |",
            load.pass,
            load.translation_ms,
            load.installation_ms,
            load.extraction_ms,
            load.upload_ms,
            load.rows,
            load.conditional
        );
    }
}

/// Appends the table of `timings` to `text`, nothing when the run timed no
/// answer.
fn timings(text: &mut String, timings: &[Timing]) {
    if timings.is_empty() {
        return;
    }
    text.push_str("\n## Answer latency\n\nMilliseconds per round trip over the timed samples. The probe of a write evaluates its policies over the rows it reads and produces.\n\n| query | pass | answer | RLS median | RLS p95 | probe median | probe p95 |\n|---|---|---|---|---|---|---|\n");
    for timing in timings {
        let (median, p95) = statistics(timing.rls.as_ref());
        let (probe_median, probe_p95) = match &timing.probe {
            None => (String::new(), String::new()),
            Some(Probed::Timed(latency)) => statistics(latency.as_ref()),
            Some(Probed::Disagrees(probed)) => {
                (format!("answers {}", answer(probed)), String::new())
            }
            Some(Probed::Unpaired(why)) => (format!("unpaired, {why}"), String::new()),
        };
        let _ = writeln!(
            text,
            "| {} | {} | {} | {median} | {p95} | {probe_median} | {probe_p95} |",
            timing.source,
            timing.pass,
            answer(&timing.outcome)
        );
    }
}

fn answer(outcome: &Outcome) -> String {
    match outcome {
        Outcome::Rows(rows) => format!("{rows} rows"),
        Outcome::Refused(sqlstate) => format!("refused {sqlstate}"),
        Outcome::TimedOut => "timed out".to_owned(),
    }
}

/// The median and 95th percentile of `latency`, `-` where the statement
/// timed out.
fn statistics(latency: Option<&Latency>) -> (String, String) {
    latency.map_or_else(
        || ("-".to_owned(), "-".to_owned()),
        |latency| {
            (
                format!("{:.2}", latency.median_ms),
                format!("{:.2}", latency.p95_ms),
            )
        },
    )
}

fn create(path: &Path) -> Result<(), Error> {
    fs::create_dir_all(path).map_err(|source| Error::File {
        path: path.to_owned(),
        source,
    })
}

fn write(path: &Path, contents: &str) -> Result<(), Error> {
    fs::write(path, contents).map_err(|source| Error::File {
        path: path.to_owned(),
        source,
    })
}
