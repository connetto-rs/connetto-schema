//! One run of the check, from loading the databases to the report.

use std::{
    collections::{BTreeMap, BTreeSet, btree_map::Entry},
    fmt::Write as _,
    path::PathBuf,
    process::Command,
    time::{Duration, Instant},
};

use crate::{
    assess::{self, ArrayCheck, Assertion, Failure, Limits, Observation, Stage},
    compare::{self, Outcome, Pair, Volatile},
    database::{self, MeasurementDatabase, Revision, Server},
    error::Error,
    generate::{Anchor, Extension, Pass, Persona, Sizes},
    measure::{Build, CANCELLED, Measurement, Options, Run, Session},
    plan, progress,
    queries::{self, Class, Query, Variant},
    reach::{Catalog, Command as PolicyCommand, Unit},
    report::{Broken, Finding, KnownRun, Report, SmithRun, Unfinished},
    revision::{Base, Comparison},
    smith::{self, Smith},
    sql,
    timing::{self, Answer, Cell, Timing},
};

/// Which halves of the check run.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Phase {
    Known,
    Smith,
    All,
}

/// Everything a run needs.
#[derive(Clone, Debug)]
pub struct Settings {
    pub server: Server,
    pub seed: u64,
    pub sizes: Sizes,
    pub smith: Smith,
    pub comparison_timeout: Duration,
    pub known_timeout: Duration,
    pub phase: Phase,
    pub queries: Vec<PathBuf>,
    /// The schemas a downstream schema keeps helpers in, besides those of
    /// connetto-schema.
    pub helper_schemas: Vec<String>,
    /// Relations with at least this many rows must not be scanned
    /// sequentially by point reads and writes.
    pub large_table_rows: f32,
    /// The time the search for the policies and views behind one finding may
    /// take.
    pub attribution_budget: Duration,
    /// Oracle calls a reduction may spend.
    pub reduce_budget: usize,
    /// Statements run on the base database before loading, which tests use
    /// to set a policy or helper back to a slow form.
    pub prepare: String,
}

/// The form of a pass a statement runs on.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
enum Form {
    Real,
    /// Every policy and view reads its snapshot.
    Comparator,
}

/// A policy or view put in snapshot form to attribute a finding.
struct Swap {
    /// The statements that put it in snapshot form on each pass.
    setups: BTreeMap<Pass, Vec<String>>,
    /// When the attribution has to stop.
    deadline: Instant,
}

/// The frozen datasets, personas and reach snapshots of one schema revision.
struct Databases<'a> {
    settings: &'a Settings,
    server: Server,
    personas: BTreeMap<Pass, Vec<Persona>>,
    anchors: Vec<Anchor>,
    catalogs: BTreeMap<Pass, Catalog>,
    comparators: BTreeSet<Pass>,
    /// The copy of each pass and form that measurements share until a write
    /// leaves dead tuples in it, since every measurement rolls back.
    copies: BTreeMap<(Pass, Form), MeasurementDatabase>,
    /// The side whose statistics of tables too large to read whole are shared.
    statistics: Option<Server>,
    /// The statistics of such tables the sides do not share.
    sampled: Vec<String>,
}

impl<'a> Databases<'a> {
    /// Loads the databases of the template `server` names.
    fn load(
        settings: &'a Settings,
        server: Server,
        prepare: &str,
        extension: &dyn Extension,
        revision: Revision,
    ) -> Result<Self, Error> {
        server.load(settings.seed, settings.sizes, prepare, extension, revision)?;
        let mut personas = BTreeMap::new();
        for pass in Pass::ALL {
            let mut connection = server.connect(&server.database(pass))?;
            personas.insert(pass, database::personas(&mut connection.client)?);
        }
        let anchors = database::anchors(&mut server.connect(&server.database(Pass::Base))?.client)?;
        Ok(Self {
            settings,
            server,
            personas,
            anchors,
            catalogs: BTreeMap::new(),
            comparators: BTreeSet::new(),
            copies: BTreeMap::new(),
            statistics: None,
            sampled: Vec::new(),
        })
    }

    /// Fails on a further helper schema the revision lacks.
    fn require_helper_schemas(&self) -> Result<(), Error> {
        let mut connection = self.server.connect(&self.server.database(Pass::Base))?;
        let missing = connection.client.query_opt(
            "SELECT name FROM unnest($1::text[]) name
             WHERE NOT EXISTS (SELECT FROM pg_namespace WHERE nspname = name) LIMIT 1",
            &[&self.settings.helper_schemas],
        )?;
        missing.map_or(Ok(()), |row| Err(Error::MissingSchema(row.get(0))))
    }

    /// An empty report on the revision `commit` names.
    fn report(&self, commit: String) -> Result<Report, Error> {
        let mut connection = self.server.connect(&self.server.database(Pass::Base))?;
        let major = connection
            .client
            .query_one(
                "SELECT current_setting('server_version_num')::integer / 10000",
                &[],
            )?
            .get(0);
        Ok(Report {
            commit,
            seed: self.settings.seed,
            major,
            ..Report::default()
        })
    }
    fn persona(&self, pass: Pass, name: &str) -> Result<&Persona, Error> {
        self.personas[&pass]
            .iter()
            .find(|persona| persona.name == name)
            .ok_or_else(|| Error::MissingPersona(name.to_owned()))
    }

    /// The catalog of `pass`, snapshotting its reach on first use.
    fn catalog(&mut self, pass: Pass) -> Result<&Catalog, Error> {
        if !self.catalogs.contains_key(&pass) {
            let personas = &self.personas[&pass];
            let server = &self.server;
            let database = server.database(pass);
            let statistics = self.statistics.as_ref();
            let sampled = &mut self.sampled;
            let catalog = progress::timed(
                format_args!("snapshotted the reach of {database}"),
                || -> Result<Catalog, Error> {
                    let mut connection = server.connect(&database)?;
                    let client = &mut connection.client;
                    let catalog = Catalog::read(client)?;
                    // A policy whose subplan outgrows a hash still has to finish here to be measured.
                    client.batch_execute("SET work_mem = '512MB'")?;
                    catalog.snapshot(client, personas)?;
                    database::freeze_and_analyze(client)?;
                    if let Some(source) = statistics {
                        let mut source = source.connect(&source.database(pass))?;
                        sampled.extend(
                            database::share_statistics(&mut source.client, client)?
                                .into_iter()
                                .map(|name| format!("{name} on {}", pass.name())),
                        );
                    }
                    client.batch_execute(&format!(
                        "ALTER DATABASE {} IS_TEMPLATE true",
                        database::quote(&database)
                    ))?;
                    Ok(catalog)
                },
            )?;
            self.catalogs.insert(pass, catalog);
        }
        Ok(&self.catalogs[&pass])
    }

    /// The database of `pass` in `form`, built on first use.
    fn database(&mut self, pass: Pass, form: Form) -> Result<String, Error> {
        self.catalog(pass)?;
        let database = self.server.database(pass);
        if form == Form::Real {
            return Ok(database);
        }
        let comparator = self.server.comparator(pass);
        if !self.comparators.contains(&pass) {
            let catalog = &self.catalogs[&pass];
            let server = &self.server;
            progress::timed(
                format_args!("built {comparator}"),
                || -> Result<(), Error> {
                    server.create(&comparator, &database)?;
                    let mut connection = server.connect(&comparator)?;
                    let mut transaction = connection.client.transaction()?;
                    for statement in catalog.swap(&catalog.units()) {
                        transaction.batch_execute(&statement)?;
                    }
                    transaction.commit()?;
                    Ok(())
                },
            )?;
            self.comparators.insert(pass);
        }
        Ok(comparator)
    }

    fn measure(
        &mut self,
        pass: Pass,
        form: Form,
        query: &Query,
        statement: &str,
        options: &Options<'_>,
    ) -> Result<Run, Error> {
        self.isolated(pass, form, query, |session, persona| {
            session.settled(persona, statement, options)
        })
    }

    fn run_once(
        &mut self,
        pass: Pass,
        query: &Query,
        statement: &str,
        options: &Options<'_>,
    ) -> Result<Run, Error> {
        self.isolated(pass, Form::Real, query, |session, persona| {
            session.run(persona, statement, options)
        })
    }

    /// Runs `measure` as the persona of `query` in the shared copy of `pass`
    /// in `form`, which a write query then removes.
    fn isolated(
        &mut self,
        pass: Pass,
        form: Form,
        query: &Query,
        measure: impl FnOnce(&mut Session, &Persona) -> Result<Run, Error>,
    ) -> Result<Run, Error> {
        let database = self.database(pass, form)?;
        let server = &self.server;
        let copying = Instant::now();
        let copy = match self.copies.entry((pass, form)) {
            Entry::Occupied(occupied) => occupied.into_mut(),
            Entry::Vacant(vacant) => vacant
                .insert(server.measurement_copy(&database, format!("{database}_measurement"))?),
        };
        let copied = copying.elapsed().as_secs_f64();
        let measuring = Instant::now();
        let connection = server.connect(copy.name())?;
        let measured = Session::new(connection, &self.settings.helper_schemas)
            .and_then(|mut session| measure(&mut session, self.persona(pass, &query.persona)?));
        let ran = measuring.elapsed().as_secs_f64();
        let dropping = Instant::now();
        if query.class.writes()
            && let Some(mut copy) = self.copies.remove(&(pass, form))
        {
            copy.remove()?;
        }
        progress::line(format_args!(
            "measured {} on {}{}: copy {copied:.2}s, measurement {ran:.2}s, drop {:.2}s",
            query.name,
            pass.name(),
            match form {
                Form::Real => "",
                Form::Comparator => " in snapshot form",
            },
            dropping.elapsed().as_secs_f64()
        ));
        measured
    }

    /// Drops the shared copies.
    fn remove_copies(&mut self) -> Result<(), Error> {
        for mut copy in std::mem::take(&mut self.copies).into_values() {
            copy.remove()?;
        }
        Ok(())
    }

    /// Runs one known query in one variant on `passes`, after the warm-up
    /// statement `warm`. It runs under `swap` when one is given, and otherwise
    /// also with every policy and view in snapshot form. A pass ends at its
    /// first measurement cut off.
    fn observe(
        &mut self,
        query: &Query,
        variant: Variant,
        statement: &str,
        warm: Option<&str>,
        passes: &[Pass],
        swap: Option<&Swap>,
    ) -> Result<Observation, Error> {
        let mut observation = Observation {
            class: Some(query.class),
            variant: Some(variant),
            ..Observation::default()
        };
        for pass in passes {
            let options = Options {
                setup: swap
                    .and_then(|swap| swap.setups.get(pass))
                    .map_or(&[][..], Vec::as_slice),
                timeout: Some(self.settings.known_timeout),
                deadline: swap.map(|swap| swap.deadline),
                warm,
                ..Options::default()
            };
            let counted = self
                .measure(*pass, Form::Real, query, statement, &options)?
                .measurement;
            refuse_errors(query, variant, *pass, &counted)?;
            let cut_off = observation.stages.record(*pass, Stage::Statement, &counted);
            observation.runs.insert(*pass, counted);
            if cut_off {
                continue;
            }
            let built = self.run_once(
                *pass,
                query,
                statement,
                &Options {
                    builds: true,
                    nested: warm.is_some(),
                    ..options.clone()
                },
            )?;
            if observation
                .stages
                .record(*pass, Stage::HelperBuilds, &built.measurement)
            {
                continue;
            }
            observation.builds.insert(*pass, built.builds);
            observation.nested.insert(
                *pass,
                built
                    .nested
                    .iter()
                    .filter_map(|notice| logged_plan(notice))
                    .collect(),
            );
            if swap.is_none() {
                let inherent = self
                    .measure(*pass, Form::Comparator, query, statement, &options)?
                    .measurement;
                refuse_errors(query, variant, *pass, &inherent)?;
                observation
                    .stages
                    .record(*pass, Stage::SnapshotForm, &inherent);
                observation.baselines.insert(*pass, inherent);
            }
        }
        Ok(observation)
    }
}

/// The plan of an `auto_explain` notice, which follows its duration line.
fn logged_plan(notice: &str) -> Option<serde_json::Value> {
    serde_json::from_str(&notice[notice.find('{')?..]).ok()
}

/// Fails a run of a known query that raised an error other than a refusal
/// its unreachable variant expects, or a cancellation at the known timeout.
///
/// An unreachable variant is refused by a policy with `42501`, or with
/// `23503` by the triggers that check a written key names a row of the
/// writer's organization.
fn refuse_errors(
    query: &Query,
    variant: Variant,
    pass: Pass,
    measurement: &Measurement,
) -> Result<(), Error> {
    match &measurement.error {
        Some((sqlstate, message))
            if !((variant == Variant::Unreachable
                && (sqlstate == "42501" || sqlstate == "23503"))
                || sqlstate == CANCELLED) =>
        {
            Err(Error::QueryFailed {
                name: format!("{} ({})", query.name, variant.name()),
                database: pass.name().to_owned(),
                sqlstate: sqlstate.clone(),
                message: message.clone(),
            })
        }
        _ => Ok(()),
    }
}

/// Runs the check and returns its report.
///
/// # Errors
///
/// Returns an error of the check itself, never a finding.
pub fn run(settings: &Settings, extension: &dyn Extension) -> Result<Report, Error> {
    let queries = queries::read_all(&settings.queries)?;
    let mut databases = Databases::load(
        settings,
        settings.server.clone(),
        &settings.prepare,
        extension,
        Revision::Current,
    )?;
    databases.require_helper_schemas()?;
    let mut side = Side {
        report: databases.report(commit())?,
        queries,
        databases: &mut databases,
    };
    if settings.phase != Phase::Smith {
        progress::timed("measured the known queries", || {
            known(&mut side, &|_, _| true)
        })?;
        progress::timed("timed the known answers", || {
            time_answers(settings, std::slice::from_mut(&mut side))
        })?;
    }
    let mut report = side.report;
    if settings.phase != Phase::Known {
        let base = databases.database(Pass::Base, Form::Real)?;
        let comparator = databases.database(Pass::Base, Form::Comparator)?;
        let server = &databases.server;
        let helpers = &settings.helper_schemas;
        let mut pair = Pair {
            real: Session::new(server.connect(&base)?, helpers)?,
            comparator: Session::new(server.connect(&comparator)?, helpers)?,
            timeout: settings.comparison_timeout,
        };
        random(
            settings,
            &databases.personas[&Pass::Base],
            &databases.catalogs[&Pass::Base],
            &mut pair,
            &mut report,
        )?;
    }
    note_sampling(&databases.server, &mut report)?;
    Ok(report)
}

/// Runs the known queries on the revision and on `base`, and returns what the
/// revision adds.
///
/// The SQLsmith half never runs, since the statements it generates follow the
/// schema.
///
/// # Errors
///
/// Returns an error of the check itself, never a finding.
pub fn compare(
    settings: &Settings,
    base: &Base,
    extension: &dyn Extension,
) -> Result<Comparison, Error> {
    let queries = queries::read_all(&settings.queries)?;
    let mut base_queries = queries::read_all(&base.queries)?;
    let mut current = Databases::load(
        settings,
        settings.server.clone(),
        &settings.prepare,
        extension,
        Revision::Current,
    )?;
    current.require_helper_schemas()?;
    let server = Server {
        prefix: format!("{}_compared", settings.server.prefix),
        template: base.template.clone(),
        url: settings.server.url.clone(),
    };
    let mut earlier = Databases::load(settings, server, "", extension, Revision::Earlier)?;
    // The limits of the revision decide on both sides, so that a limit it
    // introduces or tightens is one the base may already break.
    base_queries.retain_mut(|before| {
        let Some(query) = queries.iter().find(|query| query.name == before.name) else {
            return false;
        };
        before.limit = query.limit;
        draws_known_anchors(before, &earlier.anchors)
    });
    let mut revision = Side {
        report: current.report(commit())?,
        queries,
        databases: &mut current,
    };
    let mut before = Side {
        report: earlier.report(base.template.clone())?,
        queries: base_queries,
        databases: &mut earlier,
    };
    progress::timed("measured the known queries on the base revision", || {
        known(&mut before, &|_, _| false)
    })?;
    // The revision takes its statistics from these, so they have to be final.
    for pass in Pass::ALL {
        before.databases.catalog(pass)?;
    }
    revision.databases.statistics = Some(before.databases.server.clone());
    progress::timed("measured the known queries", || {
        known(&mut revision, &|source, failure| {
            base.adds(&before.report, source, failure)
        })
    })?;
    let mut sides = [revision, before];
    progress::timed("timed the known answers in turns", || {
        time_answers(settings, &mut sides)
    })?;
    for side in &mut sides {
        note_sampling(&side.databases.server, &mut side.report)?;
    }
    let [revision, before] = sides;
    Ok(Comparison {
        sampled: std::mem::take(&mut revision.databases.sampled),
        ..Comparison::new(revision.report, before.report, base)
    })
}

/// Whether `query` names only anchors the generator writes.
fn draws_known_anchors(query: &Query, anchors: &[Anchor]) -> bool {
    query.warm_statement(anchors).is_ok()
        && query
            .variants()
            .iter()
            .all(|variant| query.statement(*variant, anchors).is_ok())
}

/// Notes in `report` whether `ANALYZE` sampled a table of the run.
fn note_sampling(server: &Server, report: &mut Report) -> Result<(), Error> {
    for pass in Pass::ALL {
        let mut connection = server.connect(&server.database(pass))?;
        if !database::sampled(&mut connection.client)?.is_empty() {
            report.notes.push(
                "`ANALYZE` samples tables larger than 3 million rows, so finding identities may vary between runs.".to_owned(),
            );
            break;
        }
    }
    Ok(())
}

fn commit() -> String {
    Command::new("git")
        .args(["rev-parse", "--short", "HEAD"])
        .output()
        .ok()
        .filter(|output| output.status.success())
        .map_or_else(
            || "unknown".to_owned(),
            |output| String::from_utf8_lossy(&output.stdout).trim().to_owned(),
        )
}

/// One schema revision with the queries it answers and what they gave.
struct Side<'a, 'b> {
    databases: &'a mut Databases<'b>,
    queries: Vec<Query>,
    report: Report,
}

/// The name a report gives `query` in `variant`.
fn source(query: &Query, variant: Variant) -> String {
    format!("known query {} ({})", query.name, variant.name())
}

/// Times every known query of the first side in every variant on every pass,
/// in turns with the sides that also answer it, each in one disposable copy
/// of its database. Reads run before writes so that the dead rows a
/// rolled-back write leaves cannot slow a read.
fn time_answers(settings: &Settings, sides: &mut [Side<'_, '_>]) -> Result<(), Error> {
    let mut order: Vec<(String, bool)> = sides[0]
        .queries
        .iter()
        .map(|query| (query.name.clone(), query.class.writes()))
        .collect();
    order.sort_by_key(|(_, writes)| *writes);
    for side in &mut *sides {
        side.databases.remove_copies()?;
    }
    for pass in Pass::ALL {
        let mut copies = Vec::new();
        let mut connections = Vec::new();
        for side in &mut *sides {
            let database = side.databases.database(pass, Form::Real)?;
            let server = &side.databases.server;
            let copy = server.measurement_copy(&database, format!("{database}_timing"))?;
            connections.push(server.connect(copy.name())?);
            copies.push(copy);
        }
        for (name, _) in &order {
            for variant in [Variant::Reachable, Variant::Unreachable, Variant::Single] {
                time_answer(settings, sides, &mut connections, pass, name, variant)?;
            }
        }
        drop(connections);
        for mut copy in copies {
            copy.remove()?;
        }
    }
    Ok(())
}

/// Times the query `name` in `variant` on the sides that answer it, and adds
/// the limit it breaks to their findings.
fn time_answer(
    settings: &Settings,
    sides: &mut [Side<'_, '_>],
    connections: &mut [database::Connection],
    pass: Pass,
    name: &str,
    variant: Variant,
) -> Result<(), Error> {
    let mut answering = Vec::new();
    let mut statements = Vec::new();
    for (at, side) in sides.iter().enumerate() {
        let Some(query) = side.queries.iter().find(|query| {
            query.name == name
                && query.variants().contains(&variant)
                && !side.report.is_broken(&source(query, variant))
        }) else {
            continue;
        };
        answering.push((at, query));
        statements.push(query.statement(variant, &side.databases.anchors)?);
    }
    let mut cells = Vec::new();
    let mut free = connections.iter_mut().enumerate();
    for ((at, query), statement) in answering.iter().zip(&statements) {
        let (_, connection) = free
            .find(|(position, _)| position == at)
            .expect("every side has a connection");
        cells.push(Cell {
            client: &mut connection.client,
            persona: sides[*at].databases.persona(pass, &query.persona)?,
            statement,
        });
    }
    let answers = timing::rls(&mut cells, settings.known_timeout)?;
    let timed: Vec<_> = answering
        .into_iter()
        .zip(statements)
        .zip(answers)
        .map(|(((at, query), statement), answer)| {
            let failed = limit_failure(query, pass, &answer).map(|failure| Finding {
                source: source(query, variant),
                persona: query.persona.clone(),
                statement,
                failures: vec![failure],
                ..Finding::default()
            });
            let timing = Timing {
                source: format!("{} ({})", query.name, variant.name()),
                persona: query.persona.clone(),
                class: query.class,
                pass: pass.name().to_owned(),
                outcome: answer.outcome,
                rls: answer.rls,
                deferred: answer.deferred,
                planning_ms: answer.planning_ms,
                timed_out_ms: answer.timed_out_ms,
            };
            (at, timing, failed)
        })
        .collect();
    for (at, timing, failed) in timed {
        let report = &mut sides[at].report;
        report.timings.push(timing);
        if let Some(finding) = failed {
            report.fail(finding);
        }
    }
    Ok(())
}

/// The failure of a query whose median round trip is above its limit.
fn limit_failure(query: &Query, pass: Pass, answer: &Answer) -> Option<Failure> {
    let limit = query.limit?;
    let took = match &answer.rls {
        Some(latency) if latency.median_ms <= limit.as_secs_f64() * 1000.0 => return None,
        Some(latency) => format!("took a median of {:.2} ms", latency.median_ms),
        None => "timed out".to_owned(),
    };
    let planning = answer.planning_ms.map_or_else(String::new, |planning| {
        format!(", with a median planning time of {planning:.2} ms")
    });
    Some(Failure::new(
        Assertion::WithinLimit,
        pass,
        "round trip",
        format!(
            "the round trip {took} on {} against a limit of {} ms{planning}",
            pass.name(),
            limit.as_millis()
        ),
    ))
}

/// Measures the known queries of `side` against each database's table sizes,
/// localizing the failures `localizes` accepts. No single policy or view can
/// clear a snapshot form that did not finish, since it holds none of them.
fn known(side: &mut Side<'_, '_>, localizes: &dyn Fn(&str, &Failure) -> bool) -> Result<(), Error> {
    let Side {
        databases,
        queries,
        report,
    } = side;
    let settings = databases.settings;
    let large_by_pass = large_relations(&databases.server, settings.large_table_rows)?;
    let limits = Limits {
        factor: u64::from(settings.sizes.factor),
        large: large_by_pass[&Pass::Base].clone(),
        large_by_pass,
        array_checks: array_checks(databases.catalog(Pass::Base)?),
    };
    for (index, query) in queries.iter().enumerate() {
        let mut admitted: Option<Observation> = None;
        let warm = query.warm_statement(&databases.anchors)?;
        for variant in query.variants() {
            let source = source(query, *variant);
            progress::line(format_args!("{source}, {} of {}", index + 1, queries.len()));
            let statement = query.statement(*variant, &databases.anchors)?;
            let observation = match databases.observe(
                query,
                *variant,
                &statement,
                warm.as_deref(),
                &Pass::ALL,
                None,
            ) {
                Ok(observation) => observation,
                Err(error @ Error::QueryFailed { .. }) => {
                    report.broken.push(Broken {
                        source,
                        message: error.to_string(),
                    });
                    continue;
                }
                Err(error) => return Err(error),
            };
            let (mut failures, notes) = assess::assess(&observation, &limits);
            report
                .notes
                .extend(notes.into_iter().map(|note| format!("{source}: {note}")));
            let counterpart = admitted
                .as_ref()
                .filter(|_| query.class == Class::PointRead && *variant == Variant::Unreachable);
            let compared = counterpart
                .filter(|reachable| !reachable.stages.cut_off() && !observation.stages.cut_off());
            if let Some(reachable) = compared {
                failures.extend(assess::refusal(reachable, &observation));
            }
            report.known.push(KnownRun {
                source: source.clone(),
                buffers: observation
                    .runs
                    .iter()
                    .filter_map(|(pass, run)| {
                        let buffers = run.plan.as_ref().and_then(plan::buffers)?;
                        Some((pass.name().to_owned(), buffers))
                    })
                    .collect(),
                failed: !failures.is_empty(),
                stages: observation.stages.clone(),
                refusal_unjudged: counterpart.is_some() && compared.is_none(),
            });
            if failures.iter().any(|failure| {
                failure
                    .cut_off
                    .is_none_or(|time| time.stage != Stage::SnapshotForm)
                    && localizes(&source, failure)
            }) {
                let measured = Measured {
                    query,
                    variant: *variant,
                    source,
                    statement: &statement,
                    warm: warm.as_deref(),
                    observation: &observation,
                    admitted: compared,
                };
                let finding = localize_known(databases, &measured, failures, &limits)?;
                report.findings.push(finding);
            } else if !failures.is_empty() {
                report.findings.push(Finding {
                    source,
                    persona: query.persona.clone(),
                    statement,
                    failures,
                    ..Finding::default()
                });
            }
            if query.class == Class::PointRead && *variant == Variant::Reachable {
                admitted = Some(observation);
            }
        }
    }
    Ok(())
}

/// The relations of each pass with at least `rows` rows.
fn large_relations(server: &Server, rows: f32) -> Result<BTreeMap<Pass, BTreeSet<String>>, Error> {
    let mut large = BTreeMap::new();
    for pass in Pass::ALL {
        let mut connection = server.connect(&server.database(pass))?;
        let relations = connection
            .client
            .query(
                "SELECT format('%I.%I', namespace.nspname, class.relname) FROM pg_class class
                   JOIN pg_namespace namespace ON namespace.oid = class.relnamespace
                 WHERE class.relkind IN ('r', 'p') AND class.reltuples >= $1",
                &[&rows],
            )?
            .iter()
            .map(|row| row.get(0))
            .collect();
        large.insert(pass, relations);
    }
    Ok(large)
}

/// The insert and update checks of `catalog`'s policies that compare the
/// written row with a subquery's array element by element.
fn array_checks(catalog: &Catalog) -> Vec<ArrayCheck> {
    let mut checks = Vec::new();
    for table in &catalog.tables {
        for policy in &table.policies {
            if !policy
                .check
                .as_deref()
                .is_some_and(|check| check.contains("ANY (ARRAY("))
            {
                continue;
            }
            for command in &policy.commands {
                let operation = match command {
                    PolicyCommand::Insert => "Insert",
                    PolicyCommand::Update => "Update",
                    PolicyCommand::Select | PolicyCommand::Delete => continue,
                };
                checks.push(ArrayCheck {
                    table: table.name.clone(),
                    operation,
                    policy: policy.name.clone(),
                });
            }
        }
    }
    checks
}

/// One known query in one variant with what it measured.
struct Measured<'a> {
    query: &'a Query,
    variant: Variant,
    source: String,
    statement: &'a str,
    /// The statement run uncounted before the measured one.
    warm: Option<&'a str>,
    observation: &'a Observation,
    /// The admitted variant a refused point read is compared with.
    admitted: Option<&'a Observation>,
}

/// Names on each of `failures` the policies and views whose snapshot form
/// alone clears it. Returns those that clear any, and how far it came when
/// `deadline` passed first.
fn attribute(
    databases: &mut Databases<'_>,
    measured: &Measured<'_>,
    passes: &[Pass],
    failures: &mut [Failure],
    limits: &Limits,
    deadline: Instant,
) -> Result<(Vec<Unit>, Option<Unfinished>), Error> {
    let observation = measured.observation;
    let mut scanned = BTreeSet::new();
    for pass in passes {
        if let Some(plan) = observation.runs.get(pass).and_then(|run| run.plan.as_ref()) {
            scanned.extend(plan::scanned(plan));
        }
    }
    let units: Vec<Unit> = databases.catalogs[&Pass::Base]
        .units()
        .into_iter()
        .filter(|unit| scanned.contains(databases.catalogs[&Pass::Base].relation(unit)))
        .collect();
    let candidates = units.len();
    let mut blamed = Vec::new();
    for (position, unit) in units.into_iter().enumerate() {
        let setups = passes
            .iter()
            .map(|pass| {
                (
                    *pass,
                    databases.catalogs[pass].swap(std::slice::from_ref(&unit)),
                )
            })
            .collect();
        let mut swapped = databases.observe(
            measured.query,
            measured.variant,
            measured.statement,
            measured.warm,
            passes,
            Some(&Swap { setups, deadline }),
        )?;
        // The deadline may have cut this observation short.
        if Instant::now() >= deadline {
            let unfinished = Unfinished {
                measured: position,
                candidates,
            };
            return Ok((blamed, Some(unfinished)));
        }
        swapped.baselines.clone_from(&observation.baselines);
        let (mut remaining, _) = assess::assess(&swapped, limits);
        if let Some(admitted) = measured.admitted {
            remaining.extend(assess::refusal(admitted, &swapped));
        }
        let name = databases.catalogs[&Pass::Base].name(&unit);
        let mut clears = false;
        for failure in &mut *failures {
            let cleared = match failure.cut_off {
                Some(time) => swapped
                    .stages
                    .of(time.pass, time.stage)
                    .is_some_and(|swapped| !swapped.cut_off),
                None => {
                    !swapped.stages.cut_off() && !remaining.iter().any(|left| left.matches(failure))
                }
            };
            if cleared {
                failure.cleared_by.push(name.clone());
                clears = true;
            }
        }
        if clears {
            blamed.push(unit);
        }
    }
    Ok((blamed, None))
}

/// Builds the finding of a known query, attributing its failures as far as
/// the attribution budget allows.
fn localize_known(
    databases: &mut Databases<'_>,
    measured: &Measured<'_>,
    mut failures: Vec<Failure>,
    limits: &Limits,
) -> Result<Finding, Error> {
    let observation = measured.observation;
    let worst = failures
        .iter()
        .map(|failure| failure.pass)
        .max()
        .expect("a finding has a failure");
    let mut passes: Vec<Pass> = failures.iter().map(|failure| failure.pass).collect();
    passes.push(Pass::Base);
    passes.sort();
    passes.dedup();
    for pass in &passes {
        databases.catalog(*pass)?;
    }
    let deadline = Instant::now() + databases.settings.attribution_budget;
    let (blamed, unfinished) = attribute(
        databases,
        measured,
        &passes,
        &mut failures,
        limits,
        deadline,
    )?;
    let nested = if unfinished.is_some() {
        Vec::new()
    } else {
        databases
            .run_once(
                worst,
                measured.query,
                measured.statement,
                &Options {
                    nested: true,
                    timeout: Some(databases.settings.known_timeout),
                    deadline: Some(deadline),
                    warm: measured.warm,
                    ..Options::default()
                },
            )?
            .nested
    };
    let worst_plan = observation
        .runs
        .get(&worst)
        .and_then(|run| run.plan.clone());
    let mut plans = Vec::new();
    for pass in &passes {
        if let Some(plan) = observation.runs.get(pass).and_then(|run| run.plan.clone()) {
            plans.push((pass.name().to_owned(), plan));
        }
    }
    let catalog = &databases.catalogs[&Pass::Base];
    let builds = observation
        .builds
        .get(&worst)
        .map_or(&[][..], Vec::as_slice);
    Ok(Finding {
        source: measured.source.clone(),
        persona: measured.query.persona.clone(),
        statement: measured.statement.to_owned(),
        failures,
        helper: largest_build(builds, catalog, &blamed),
        blamed: blamed.iter().map(|unit| catalog.name(unit)).collect(),
        unfinished,
        node: worst_plan.as_ref().and_then(plan::heaviest_scan),
        notes: plan_changes(observation, &passes),
        plans,
        nested,
        ..Finding::default()
    })
}

/// A note for every database among `passes` whose plan differs in shape from
/// the base plan.
fn plan_changes(observation: &Observation, passes: &[Pass]) -> Vec<String> {
    let shape = |pass: &Pass| {
        observation
            .runs
            .get(pass)
            .and_then(|run| run.plan.as_ref())
            .map(plan::shape)
    };
    let Some(base) = shape(&Pass::Base) else {
        return Vec::new();
    };
    passes
        .iter()
        .filter(|pass| shape(pass).is_some_and(|grown| grown != base))
        .map(|pass| format!("the plan on {} differs from the base plan", pass.name()))
        .collect()
}

/// The largest helper result among `builds`, from the helpers the blamed
/// units call directly when any of them ran.
fn largest_build(builds: &[Build], catalog: &Catalog, blamed: &[Unit]) -> Option<String> {
    let direct: Vec<&Build> = builds
        .iter()
        .filter(|build| {
            blamed
                .iter()
                .any(|unit| catalog.calls(unit, &build.function))
        })
        .collect();
    let candidates = if direct.is_empty() {
        builds.iter().collect()
    } else {
        direct
    };
    candidates
        .into_iter()
        .max_by_key(|build| build.rows)
        .map(|build| format!("{} returning {} rows", build.call(), build.rows))
}

fn random(
    settings: &Settings,
    personas: &[Persona],
    catalog: &Catalog,
    pair: &mut Pair,
    report: &mut Report,
) -> Result<(), Error> {
    let base = settings.server.database(Pass::Base);
    smith::prepare(&mut pair.real.connection.client, &base, personas)?;
    let volatile = Volatile::read(&mut pair.real.connection.client)?;
    let mut reported = BTreeSet::new();
    for (offset, persona) in (0_u64..).zip(personas) {
        let seed = settings.seed.wrapping_add(offset);
        progress::line(format_args!(
            "SQLsmith as {} with seed {seed}",
            persona.name
        ));
        let statements = progress::timed("generated the SQLsmith statements", || {
            settings.smith.run(&base, persona, seed)
        })?;
        let comparing = Instant::now();
        let mut run = SmithRun {
            persona: persona.name.clone(),
            seed,
            generated: statements.len(),
            ..SmithRun::default()
        };
        let mut tuple_hits = Vec::new();
        let mut found = Vec::new();
        for statement in &statements {
            // Unparsed text may sample tables or call volatile functions, neither of which can be checked.
            let Some(text) = sql::comparable(statement) else {
                run.unparsed += 1;
                continue;
            };
            if let Some(function) = volatile.called(&text) {
                *run.dropped.entry(format!("calls {function}")).or_default() += 1;
                continue;
            }
            match pair.compare(persona, &text, &[])? {
                Outcome::Dropped(reason) => {
                    let kind = reason.split(':').next().unwrap_or_default().to_owned();
                    *run.dropped.entry(kind).or_default() += 1;
                }
                Outcome::Within => run.within += 1,
                Outcome::Hit { .. } => tuple_hits.push((text.clone(), text)),
                original @ (Outcome::Slower { .. } | Outcome::BothCancelled) => {
                    let reduced = settings.smith.reduce(
                        &base,
                        persona,
                        &text,
                        settings.comparison_timeout,
                    )?;
                    match pair.compare(persona, &reduced, &[])? {
                        Outcome::Hit { .. } => tuple_hits.push((reduced, text)),
                        Outcome::Slower { .. } => found.push((reduced, text)),
                        _ if matches!(original, Outcome::Slower { .. }) => {
                            found.push((text.clone(), text));
                        }
                        _ => {
                            *run.dropped
                                .entry("cancelled on both sides once reduced".to_owned())
                                .or_default() += 1;
                        }
                    }
                }
            }
        }
        run.hits = tuple_hits.len() + found.len();
        for (hit, original) in tuple_hits {
            let reduced = sql::reduce(&hit, settings.reduce_budget, |candidate| {
                Ok(matches!(
                    pair.compare(persona, candidate, &[])?,
                    Outcome::Hit { .. }
                ))
            })?;
            found.push((reduced, original));
        }
        for (statement, original) in found {
            if !reported.insert((persona.name.clone(), statement.clone())) {
                continue;
            }
            match localize_random(
                settings, pair, persona, catalog, &statement, &original, seed,
            )? {
                Some(finding) => report.findings.push(finding),
                None => {
                    *run.dropped
                        .entry("under the ratio when localized".to_owned())
                        .or_default() += 1;
                }
            }
        }
        progress::line(format_args!(
            "compared the SQLsmith statements as {} in {:.2}s",
            persona.name,
            comparing.elapsed().as_secs_f64()
        ));
        run.statements = statements;
        report.smith.push(run);
    }
    Ok(())
}

/// Builds the finding of a SQLsmith hit, or `None` when the statement no
/// longer reaches the ratio on this run.
fn localize_random(
    settings: &Settings,
    pair: &mut Pair,
    persona: &Persona,
    catalog: &Catalog,
    statement: &str,
    original: &str,
    seed: u64,
) -> Result<Option<Finding>, Error> {
    let reaches =
        |outcome: &Outcome| matches!(outcome, Outcome::Hit { .. } | Outcome::Slower { .. });
    let (comparison, scanned, node, plans) = match pair.compare(persona, statement, &[])? {
        Outcome::Hit { real, comparator } => {
            let mut comparison = format!(
                "{} tuples touched against {} on the comparator",
                real.total(),
                comparator.total()
            );
            for (relation, tuples, against) in compare::dearer_relations(&real, &comparator) {
                let _ = write!(comparison, ", {relation} {tuples} against {against}");
            }
            let scanned = real.plan.as_ref().map_or_else(BTreeSet::new, plan::scanned);
            let node = real.plan.as_ref().and_then(plan::heaviest_scan);
            let plans = [("real", &real.plan), ("comparator", &comparator.plan)]
                .into_iter()
                .filter_map(|(label, plan)| Some((label.to_owned(), plan.clone()?)))
                .collect();
            (comparison, scanned, node, plans)
        }
        Outcome::Slower {
            real,
            comparator,
            scanned,
        } => (
            format!("{real:?} against {comparator:?} on the comparator, medians of three runs"),
            scanned,
            None,
            Vec::new(),
        ),
        _ => return Ok(None),
    };
    let units: Vec<Unit> = catalog
        .units()
        .into_iter()
        .filter(|unit| scanned.contains(catalog.relation(unit)))
        .collect();
    let candidates = units.len();
    let deadline = Instant::now() + settings.attribution_budget;
    let mut unfinished = None;
    let mut blamed = Vec::new();
    for (measured, unit) in units.into_iter().enumerate() {
        if Instant::now() >= deadline {
            unfinished = Some(Unfinished {
                measured,
                candidates,
            });
            break;
        }
        let swapped = pair.compare(
            persona,
            statement,
            &catalog.swap(std::slice::from_ref(&unit)),
        )?;
        if !reaches(&swapped) {
            blamed.push(unit);
        }
    }
    let options = Options {
        timeout: Some(pair.timeout),
        ..Options::default()
    };
    let built = pair.real.run(
        persona,
        statement,
        &Options {
            builds: true,
            ..options.clone()
        },
    )?;
    let nested = pair.real.run(
        persona,
        statement,
        &Options {
            nested: true,
            ..options
        },
    )?;
    Ok(Some(Finding {
        source: format!("SQLsmith seed {seed}"),
        persona: persona.name.clone(),
        statement: statement.to_owned(),
        original: (statement != original).then(|| original.to_owned()),
        comparison: Some(comparison),
        helper: largest_build(&built.builds, catalog, &blamed),
        blamed: blamed.iter().map(|unit| catalog.name(unit)).collect(),
        unfinished,
        node,
        plans,
        nested: nested.nested,
        ..Finding::default()
    }))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn write_query() -> Query {
        Query {
            name: "broad_admin_share_resource".to_owned(),
            persona: "broad_admin".to_owned(),
            class: Class::SingleRowWrite,
            template: String::new(),
            warm: None,
            limit: None,
        }
    }

    fn failed_with(sqlstate: &str) -> Measurement {
        Measurement {
            error: Some((sqlstate.to_owned(), "refused".to_owned())),
            ..Measurement::default()
        }
    }

    /// An unreachable write the schema refuses by key is the refusal it expects.
    #[test]
    fn an_unreachable_write_refused_by_key_passes() {
        let measurement = failed_with("23503");
        assert!(
            refuse_errors(
                &write_query(),
                Variant::Unreachable,
                Pass::Base,
                &measurement,
            )
            .is_ok()
        );
    }

    /// A reachable write refused by key is a broken query.
    #[test]
    fn a_reachable_write_refused_by_key_fails() {
        let measurement = failed_with("23503");
        assert!(
            refuse_errors(&write_query(), Variant::Reachable, Pass::Base, &measurement,).is_err()
        );
    }

    /// An unreachable write failing on anything but a refusal is a broken query.
    #[test]
    fn an_unreachable_write_failing_otherwise_fails() {
        let measurement = failed_with("23505");
        assert!(
            refuse_errors(
                &write_query(),
                Variant::Unreachable,
                Pass::Base,
                &measurement,
            )
            .is_err()
        );
    }
}
