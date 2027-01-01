//! The command line of the performance check, shared with the schemas built on
//! this one.

use std::{
    path::PathBuf,
    process::ExitCode,
    time::{Duration, SystemTime, UNIX_EPOCH},
};

use crate::{
    database::Server,
    error::Error,
    generate::{Extension, Sizes},
    revision::Base,
    run::{Phase, Settings, compare, run},
    smith::Smith,
};

const USAGE: &str =
    "usage: connetto-schema-perf --url <postgres url> [--prefix perf] [--template schema_template]
  [--seed <n>] [--sizes full|smoke] [--report <dir>] [--queries <dir>]...
  [--phase known|smith|all] [--smith-command <words>] [--smith-server <libpq words>]
  [--smith-max-queries <n>] [--smith-seconds <n>] [--comparison-timeout-ms <n>]
  [--known-timeout-ms <n>] [--attribution-budget-ms <n>]
  [--large-table-rows <n>] [--reduce-budget <n>]
  [--helper-schema <name>]...
  [--base-template <database> [--base-queries <dir>]... [--slower-ratio <n>] [--slower-floor-ms <n>]]
--base-template compares the known queries with those of a base revision and never runs SQLsmith.";

struct Arguments {
    settings: Settings,
    report: PathBuf,
    base: Option<Base>,
}

/// Runs the check the process arguments describe on the rows of `extension`,
/// with the query directories `queries` unless `--queries` names others.
///
/// Exits with 0 when it reports nothing, 1 when it reports a finding and 2
/// when it cannot run. With `--base-template` it reports only what the schema
/// adds to that template.
pub fn main(extension: &dyn Extension, queries: &[PathBuf]) -> ExitCode {
    match arguments(queries).and_then(|arguments| check(&arguments, extension)) {
        Ok(true) => ExitCode::SUCCESS,
        Ok(false) => ExitCode::FAILURE,
        Err(error) => fail(&error),
    }
}

/// Runs the check, writes its report and returns whether it found nothing.
fn check(arguments: &Arguments, extension: &dyn Extension) -> Result<bool, Error> {
    let Arguments {
        settings,
        report,
        base,
    } = arguments;
    if let Some(base) = base {
        let result = compare(settings, base, extension)?;
        let directory = result.write(report)?;
        println!(
            "against {}: {} findings, {} broken known queries, {} slower, {} changed answers, {} measurements cut off and not compared, report in {}",
            result.base,
            result.added.len(),
            result.broken.len(),
            result.slower.len(),
            result.changed.len(),
            result.uncompared().count(),
            directory.display()
        );
        return Ok(result.is_clean());
    }
    let result = run(settings, extension)?;
    let directory = result.write(report)?;
    println!(
        "{} findings, {} broken known queries, report in {}",
        result.findings.len(),
        result.broken.len(),
        directory.display()
    );
    Ok(result.findings.is_empty() && result.broken.is_empty())
}

fn fail(error: &Error) -> ExitCode {
    eprintln!("error: {error}");
    let mut source = std::error::Error::source(error);
    while let Some(cause) = source {
        eprintln!("  caused by: {cause}");
        source = cause.source();
    }
    ExitCode::from(2)
}

#[expect(clippy::too_many_lines, reason = "one match arm per flag")]
fn arguments(default_queries: &[PathBuf]) -> Result<Arguments, Error> {
    let mut url = None;
    let mut prefix = "perf".to_owned();
    let mut template = "schema_template".to_owned();
    let mut seed = None;
    let mut sizes = Sizes::full();
    let mut report = PathBuf::from("reports");
    let mut queries = Vec::new();
    let mut phase = None;
    let mut helper_schemas = Vec::new();
    let mut base_template = None;
    let mut base_queries = Vec::new();
    let mut ratio = 1.2;
    let mut floor_ms = 5.0;
    let mut smith = Smith {
        prefix: Vec::new(),
        server: "host=127.0.0.1 port=5432".to_owned(),
        max_queries: 1000,
        seconds: 600,
    };
    let mut comparison_timeout = Duration::from_secs(1);
    let mut known_timeout = Duration::from_secs(60);
    let mut attribution_budget = Duration::from_secs(600);
    let mut large_table_rows = 10_000.0;
    let mut reduce_budget = 300;
    let mut words = std::env::args().skip(1);
    while let Some(flag) = words.next() {
        let mut value = || {
            words
                .next()
                .ok_or_else(|| Error::Argument(format!("{flag} needs a value\n{USAGE}")))
        };
        match flag.as_str() {
            "--url" => url = Some(value()?),
            "--prefix" => prefix = value()?,
            "--template" => template = value()?,
            "--seed" => seed = Some(number(&flag, &value()?)?),
            "--sizes" => {
                sizes = match value()?.as_str() {
                    "full" => Sizes::full(),
                    "smoke" => Sizes::smoke(),
                    other => {
                        return Err(Error::Argument(format!(
                            "--sizes takes full or smoke, not {other}"
                        )));
                    }
                }
            }
            "--report" => report = PathBuf::from(value()?),
            "--queries" => queries.push(PathBuf::from(value()?)),
            "--phase" => {
                phase = match value()?.as_str() {
                    "known" => Some(Phase::Known),
                    "smith" => Some(Phase::Smith),
                    "all" => Some(Phase::All),
                    other => {
                        return Err(Error::Argument(format!(
                            "--phase takes known, smith or all, not {other}"
                        )));
                    }
                }
            }
            "--helper-schema" => helper_schemas.push(value()?),
            "--base-template" => base_template = Some(value()?),
            "--base-queries" => base_queries.push(PathBuf::from(value()?)),
            "--slower-ratio" => ratio = number(&flag, &value()?)?,
            "--slower-floor-ms" => floor_ms = number(&flag, &value()?)?,
            "--smith-command" => {
                smith.prefix = value()?.split_whitespace().map(str::to_owned).collect();
            }
            "--smith-server" => smith.server = value()?,
            "--smith-max-queries" => smith.max_queries = number(&flag, &value()?)?,
            "--smith-seconds" => smith.seconds = number(&flag, &value()?)?,
            "--comparison-timeout-ms" => {
                comparison_timeout = Duration::from_millis(number(&flag, &value()?)?);
            }
            "--known-timeout-ms" => {
                known_timeout = Duration::from_millis(number(&flag, &value()?)?);
            }
            "--attribution-budget-ms" => {
                attribution_budget = Duration::from_millis(number(&flag, &value()?)?);
            }
            "--large-table-rows" => large_table_rows = number(&flag, &value()?)?,
            "--reduce-budget" => reduce_budget = number(&flag, &value()?)?,
            _ => return Err(Error::Argument(format!("unknown argument {flag}\n{USAGE}"))),
        }
    }
    let url = url.ok_or_else(|| Error::Argument(format!("--url is required\n{USAGE}")))?;
    if queries.is_empty() {
        queries.extend_from_slice(default_queries);
    }
    sizes.validate()?;
    if base_template.is_some() && !matches!(phase, None | Some(Phase::Known)) {
        return Err(Error::Argument(format!(
            "--base-template compares only --phase known\n{USAGE}"
        )));
    }
    let base = base_template.map(|template| Base {
        template,
        queries: if base_queries.is_empty() {
            queries.clone()
        } else {
            base_queries
        },
        ratio,
        floor_ms,
    });
    let seed = seed.unwrap_or_else(|| {
        SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .map_or(0, |elapsed| elapsed.as_secs())
    });
    println!("seed {seed}");
    let settings = Settings {
        server: Server {
            url,
            prefix,
            template,
        },
        seed,
        sizes,
        smith,
        comparison_timeout,
        known_timeout,
        phase: phase.unwrap_or(Phase::All),
        queries,
        helper_schemas,
        large_table_rows,
        attribution_budget,
        reduce_budget,
        prepare: String::new(),
    };
    Ok(Arguments {
        settings,
        report,
        base,
    })
}

fn number<T: std::str::FromStr>(flag: &str, text: &str) -> Result<T, Error> {
    text.parse()
        .map_err(|_| Error::Argument(format!("{flag} takes a number, not {text}")))
}
