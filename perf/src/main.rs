//! Runs the performance check against a server whose `schema_template`
//! holds the schema, and exits with 1 when it reports a finding.

use std::{
    path::PathBuf,
    process::ExitCode,
    time::{Duration, SystemTime, UNIX_EPOCH},
};

use connetto_schema_perf::{
    database::Server,
    error::Error,
    generate::{Core, Sizes},
    run::{Phase, Settings, run},
    smith::Smith,
};

const USAGE: &str =
    "usage: connetto-schema-perf --url <postgres url> [--prefix perf] [--template schema_template]
  [--seed <n>] [--sizes full|smoke] [--report <dir>] [--queries <dir>]...
  [--phase known|smith|all] [--smith-command <words>] [--smith-server <libpq words>]
  [--smith-max-queries <n>] [--smith-seconds <n>] [--comparison-timeout-ms <n>]
  [--known-timeout-ms <n>] [--large-table-rows <n>] [--reduce-budget <n>]
  [--openfga <grpc url>]";

fn main() -> ExitCode {
    match arguments().and_then(|(settings, report)| Ok((run(&settings, &Core)?, report))) {
        Ok((result, root)) => match result.write(&root) {
            Ok(directory) => {
                println!(
                    "{} findings, {} broken known queries, report in {}",
                    result.findings.len(),
                    result.broken.len(),
                    directory.display()
                );
                if result.findings.is_empty() && result.broken.is_empty() {
                    ExitCode::SUCCESS
                } else {
                    ExitCode::FAILURE
                }
            }
            Err(error) => fail(&error),
        },
        Err(error) => fail(&error),
    }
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
fn arguments() -> Result<(Settings, PathBuf), Error> {
    let mut url = None;
    let mut prefix = "perf".to_owned();
    let mut template = "schema_template".to_owned();
    let mut seed = None;
    let mut sizes = Sizes::full();
    let mut report = PathBuf::from("reports");
    let mut queries = Vec::new();
    let mut phase = Phase::All;
    let mut smith = Smith {
        prefix: Vec::new(),
        server: "host=127.0.0.1 port=5432".to_owned(),
        max_queries: 1000,
        seconds: 600,
    };
    let mut comparison_timeout = Duration::from_secs(1);
    let mut known_timeout = Duration::from_secs(60);
    let mut large_table_rows = 10_000.0;
    let mut reduce_budget = 300;
    let mut openfga = None;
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
                    "known" => Phase::Known,
                    "smith" => Phase::Smith,
                    "all" => Phase::All,
                    other => {
                        return Err(Error::Argument(format!(
                            "--phase takes known, smith or all, not {other}"
                        )));
                    }
                }
            }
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
            "--large-table-rows" => large_table_rows = number(&flag, &value()?)?,
            "--reduce-budget" => reduce_budget = number(&flag, &value()?)?,
            "--openfga" => openfga = Some(value()?),
            _ => return Err(Error::Argument(format!("unknown argument {flag}\n{USAGE}"))),
        }
    }
    let url = url.ok_or_else(|| Error::Argument(format!("--url is required\n{USAGE}")))?;
    if queries.is_empty() {
        queries.push(PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("queries"));
    }
    sizes.validate()?;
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
        phase,
        queries,
        large_table_rows,
        reduce_budget,
        prepare: String::new(),
        openfga,
    };
    Ok((settings, report))
}

fn number<T: std::str::FromStr>(flag: &str, text: &str) -> Result<T, Error> {
    text.parse()
        .map_err(|_| Error::Argument(format!("{flag} takes a number, not {text}")))
}
