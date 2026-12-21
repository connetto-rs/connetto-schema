//! One run of the check, from loading the databases to the report.

use std::{
    collections::{BTreeMap, BTreeSet, btree_map::Entry},
    fmt::Write as _,
    path::PathBuf,
    process::Command,
    time::{Duration, Instant},
};

use crate::{
    assess::{self, ArrayCheck, Failure, Limits, Observation},
    compare::{self, Outcome, Pair, Volatile},
    database::{self, MeasurementDatabase, Server},
    error::Error,
    generate::{Extension, Pass, Persona, Sizes},
    measure::{Build, CANCELLED, Measurement, Options, Run, Session},
    plan, progress,
    queries::{self, Class, Query, Variant},
    reach::{Catalog, Command as PolicyCommand, Unit},
    report::{Finding, KnownRun, Report, SmithRun},
    smith::{self, Smith},
    sql,
    timing::{self, Timing},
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
    /// Relations with at least this many rows must not be scanned
    /// sequentially by point reads and writes.
    pub large_table_rows: f32,
    /// Oracle calls a reduction may spend.
    pub reduce_budget: usize,
    /// Statements run on the base database before loading, which tests use
    /// to set a policy or helper back to a slow form.
    pub prepare: String,
}

/// The frozen datasets, personas and reach snapshots of a run.
struct Databases<'a> {
    settings: &'a Settings,
    personas: BTreeMap<Pass, Vec<Persona>>,
    catalogs: BTreeMap<Pass, Catalog>,
    /// The copy of each pass that measurements share until a write leaves
    /// dead tuples in it, since every measurement rolls back.
    copies: BTreeMap<Pass, MeasurementDatabase>,
}

impl Databases<'_> {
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
            let server = &self.settings.server;
            let database = server.database(pass);
            let catalog = progress::timed(
                format_args!("snapshotted the reach of {database}"),
                || -> Result<Catalog, Error> {
                    let mut connection = server.connect(&database)?;
                    let client = &mut connection.client;
                    let catalog = Catalog::read(client)?;
                    catalog.snapshot(client, personas)?;
                    client.batch_execute("VACUUM (FREEZE, ANALYZE)")?;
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

    fn measure(
        &mut self,
        pass: Pass,
        query: &Query,
        statement: &str,
        options: &Options<'_>,
    ) -> Result<Run, Error> {
        self.isolated(pass, query, |session, persona| {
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
        self.isolated(pass, query, |session, persona| {
            session.run(persona, statement, options)
        })
    }

    /// Runs `measure` as the persona of `query` in the shared copy of `pass`,
    /// which a write query then removes.
    fn isolated(
        &mut self,
        pass: Pass,
        query: &Query,
        measure: impl FnOnce(&mut Session, &Persona) -> Result<Run, Error>,
    ) -> Result<Run, Error> {
        self.catalog(pass)?;
        let server = &self.settings.server;
        let copying = Instant::now();
        let copy = match self.copies.entry(pass) {
            Entry::Occupied(occupied) => occupied.into_mut(),
            Entry::Vacant(vacant) => vacant.insert(server.measurement_copy(
                &server.database(pass),
                format!("{}_measurement_{}", server.prefix, pass.name()),
            )?),
        };
        let copied = copying.elapsed().as_secs_f64();
        let measuring = Instant::now();
        let connection = server.connect(copy.name())?;
        let measured = Session::new(connection)
            .and_then(|mut session| measure(&mut session, self.persona(pass, &query.persona)?));
        let ran = measuring.elapsed().as_secs_f64();
        let dropping = Instant::now();
        if query.class.writes()
            && let Some(mut copy) = self.copies.remove(&pass)
        {
            copy.remove()?;
        }
        progress::line(format_args!(
            "measured {} on {}: copy {copied:.2}s, measurement {ran:.2}s, drop {:.2}s",
            query.name,
            pass.name(),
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

    /// Runs one known query in one variant on `passes`, after the setup each
    /// pass is given and the warm-up statement `warm`, and with every policy
    /// and view in snapshot form when `baseline` asks for it.
    #[expect(
        clippy::too_many_arguments,
        reason = "each argument is one independent part of the run"
    )]
    fn observe(
        &mut self,
        query: &Query,
        variant: Variant,
        statement: &str,
        warm: Option<&str>,
        passes: &[Pass],
        setups: &BTreeMap<Pass, Vec<String>>,
        baseline: bool,
    ) -> Result<Observation, Error> {
        let mut observation = Observation {
            class: Some(query.class),
            variant: Some(variant),
            ..Observation::default()
        };
        let timeout = Some(self.settings.known_timeout);
        for pass in passes {
            let setup = setups.get(pass).map_or(&[][..], Vec::as_slice);
            let counted = self.measure(
                *pass,
                query,
                statement,
                &Options {
                    setup,
                    timeout,
                    warm,
                    ..Options::default()
                },
            )?;
            refuse_errors(query, variant, *pass, &counted.measurement, true)?;
            if counted.measurement.cancelled() {
                observation.runs.insert(*pass, counted.measurement);
                continue;
            }
            let built = self.run_once(
                *pass,
                query,
                statement,
                &Options {
                    setup,
                    timeout,
                    builds: true,
                    nested: warm.is_some(),
                    warm,
                },
            )?;
            observation.runs.insert(*pass, counted.measurement);
            observation.builds.insert(*pass, built.builds);
            observation.nested.insert(
                *pass,
                built
                    .nested
                    .iter()
                    .filter_map(|notice| logged_plan(notice))
                    .collect(),
            );
            if baseline {
                let catalog = self.catalog(*pass)?;
                let swapped = catalog.swap(&catalog.units());
                let options = Options {
                    setup: &swapped,
                    timeout,
                    warm,
                    ..Options::default()
                };
                let inherent = self.measure(*pass, query, statement, &options)?;
                refuse_errors(query, variant, *pass, &inherent.measurement, false)?;
                observation.baselines.insert(*pass, inherent.measurement);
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
/// its unreachable variant expects, or a cancellation when `cancellable`.
///
/// An unreachable variant is refused by a policy with `42501`, or with
/// `23503` by the triggers that check a written key names a row of the
/// writer's organization.
fn refuse_errors(
    query: &Query,
    variant: Variant,
    pass: Pass,
    measurement: &Measurement,
    cancellable: bool,
) -> Result<(), Error> {
    match &measurement.error {
        Some((sqlstate, message))
            if !((variant == Variant::Unreachable
                && (sqlstate == "42501" || sqlstate == "23503"))
                || (cancellable && sqlstate == CANCELLED)) =>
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
    let server = &settings.server;
    server.load(settings.seed, settings.sizes, &settings.prepare, extension)?;
    let base = server.database(Pass::Base);
    let mut report = Report {
        commit: commit(),
        seed: settings.seed,
        ..Report::default()
    };
    let mut databases = Databases {
        settings,
        personas: BTreeMap::new(),
        catalogs: BTreeMap::new(),
        copies: BTreeMap::new(),
    };
    let comparator = server.comparator();
    if settings.phase != Phase::Known {
        progress::timed(
            format_args!("built {comparator}"),
            || -> Result<(), Error> {
                // The comparator copies the base database, which no session may hold open meanwhile.
                {
                    let mut connection = server.connect(&base)?;
                    let personas = database::personas(&mut connection.client)?;
                    let catalog = Catalog::read(&mut connection.client)?;
                    catalog.snapshot(&mut connection.client, &personas)?;
                    databases.catalogs.insert(Pass::Base, catalog);
                }
                server.create(&comparator, &base)?;
                let mut connection = server.connect(&comparator)?;
                let mut transaction = connection.client.transaction()?;
                let catalog = &databases.catalogs[&Pass::Base];
                for statement in catalog.swap(&catalog.units()) {
                    transaction.batch_execute(&statement)?;
                }
                transaction.commit()?;
                Ok(())
            },
        )?;
    }
    for pass in Pass::ALL {
        let mut connection = server.connect(&server.database(pass))?;
        databases
            .personas
            .insert(pass, database::personas(&mut connection.client)?);
        if pass == Pass::Base {
            report.major = connection
                .client
                .query_one(
                    "SELECT current_setting('server_version_num')::integer / 10000",
                    &[],
                )?
                .get(0);
        }
    }
    if settings.phase != Phase::Smith {
        progress::timed("measured the known queries", || {
            known(&mut databases, &mut report)
        })?;
        databases.remove_copies()?;
        progress::timed("timed the known answers", || {
            time_answers(&mut databases, &mut report)
        })?;
    }
    if settings.phase != Phase::Known {
        let mut pair = Pair {
            real: Session::new(server.connect(&base)?)?,
            comparator: Session::new(server.connect(&comparator)?)?,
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
    for pass in Pass::ALL {
        let mut connection = server.connect(&server.database(pass))?;
        let sampled: bool = connection.client.query_one(
            "SELECT EXISTS (
               SELECT FROM pg_class relation
               JOIN pg_namespace namespace ON namespace.oid = relation.relnamespace
               WHERE relation.relkind = 'r'
                 AND namespace.nspname NOT IN ('pg_catalog', 'information_schema', 'pg_toast')
                 AND relation.reltuples > 300 * (
                   SELECT max(coalesce(nullif(attribute.attstattarget, -1), current_setting('default_statistics_target')::integer))
                   FROM pg_attribute attribute
                   WHERE attribute.attrelid = relation.oid AND attribute.attnum > 0 AND NOT attribute.attisdropped
                 )
             )",
            &[],
        )?.get(0);
        if sampled {
            report.notes.push(
                "`ANALYZE` samples tables larger than 300 times their statistics target, so finding identities may vary between runs.".to_owned(),
            );
            break;
        }
    }
    Ok(report)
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

/// Times every known query in every variant on every pass, in one disposable
/// copy of each pass's database, reads before writes so that the dead rows a
/// rolled-back write leaves cannot slow a read.
fn time_answers(databases: &mut Databases<'_>, report: &mut Report) -> Result<(), Error> {
    let settings = databases.settings;
    let mut queries = queries::read_all(&settings.queries)?;
    queries.sort_by_key(|query| query.class.writes());
    let anchors = database::anchors(
        &mut settings
            .server
            .connect(&settings.server.database(Pass::Base))?
            .client,
    )?;
    for pass in Pass::ALL {
        databases.catalog(pass)?;
        let personas = &databases.personas[&pass];
        let server = &settings.server;
        let timed = server.isolated(&server.database(pass), |mut connection| {
            let mut timed = Vec::new();
            for query in &queries {
                let persona = personas
                    .iter()
                    .find(|persona| persona.name == query.persona)
                    .ok_or_else(|| Error::MissingPersona(query.persona.clone()))?;
                for variant in query.variants() {
                    let statement = query.statement(*variant, &anchors)?;
                    let (outcome, rls) = timing::rls(
                        &mut connection.client,
                        persona,
                        &statement,
                        settings.known_timeout,
                    )?;
                    timed.push(Timing {
                        source: format!("{} ({})", query.name, variant.name()),
                        persona: query.persona.clone(),
                        class: query.class,
                        pass: pass.name().to_owned(),
                        outcome,
                        rls,
                    });
                }
            }
            Ok(timed)
        })?;
        report.timings.extend(timed);
    }
    Ok(())
}

/// Measures known queries against each database's table sizes.
fn known(databases: &mut Databases<'_>, report: &mut Report) -> Result<(), Error> {
    let settings = databases.settings;
    let queries = queries::read_all(&settings.queries)?;
    let mut large_by_pass = BTreeMap::new();
    for pass in Pass::ALL {
        let mut connection = settings.server.connect(&settings.server.database(pass))?;
        let large: BTreeSet<String> = connection
            .client
            .query(
                "SELECT format('%I.%I', namespace.nspname, class.relname) FROM pg_class class
                   JOIN pg_namespace namespace ON namespace.oid = class.relnamespace
                 WHERE class.relkind IN ('r', 'p') AND class.reltuples >= $1",
                &[&settings.large_table_rows],
            )?
            .iter()
            .map(|row| row.get(0))
            .collect();
        large_by_pass.insert(pass, large);
    }
    let anchors = {
        let mut connection = settings
            .server
            .connect(&settings.server.database(Pass::Base))?;
        database::anchors(&mut connection.client)?
    };
    let limits = Limits {
        factor: u64::from(settings.sizes.factor),
        large: large_by_pass[&Pass::Base].clone(),
        large_by_pass,
        array_checks: array_checks(databases.catalog(Pass::Base)?),
    };
    for (index, query) in queries.iter().enumerate() {
        let mut admitted: Option<Observation> = None;
        let warm = query.warm_statement(&anchors)?;
        for variant in query.variants() {
            let source = format!("known query {} ({})", query.name, variant.name());
            progress::line(format_args!("{source}, {} of {}", index + 1, queries.len()));
            let statement = query.statement(*variant, &anchors)?;
            let observation = match databases.observe(
                query,
                *variant,
                &statement,
                warm.as_deref(),
                &Pass::ALL,
                &BTreeMap::new(),
                true,
            ) {
                Ok(observation) => observation,
                Err(error @ Error::QueryFailed { .. }) => {
                    report.broken.push(error.to_string());
                    continue;
                }
                Err(error) => return Err(error),
            };
            let (mut failures, notes) = assess::assess(&observation, &limits);
            report
                .notes
                .extend(notes.into_iter().map(|note| format!("{source}: {note}")));
            let completed =
                |observation: &Observation| !observation.runs.values().any(Measurement::cancelled);
            let compared = admitted.as_ref().filter(|reachable| {
                query.class == Class::PointRead
                    && *variant == Variant::Unreachable
                    && completed(reachable)
                    && completed(&observation)
            });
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
            });
            if !failures.is_empty() {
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
            }
            if query.class == Class::PointRead && *variant == Variant::Reachable {
                admitted = Some(observation);
            }
        }
    }
    Ok(())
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

/// Builds the finding of a known query, naming on each broken assertion the
/// policies and views whose snapshot form alone clears it.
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
    let mut scanned = BTreeSet::new();
    for pass in &passes {
        if let Some(plan) = observation.runs.get(pass).and_then(|run| run.plan.as_ref()) {
            scanned.extend(plan::scanned(plan));
        }
    }
    for pass in &passes {
        databases.catalog(*pass)?;
    }
    let units: Vec<Unit> = databases.catalogs[&Pass::Base]
        .units()
        .into_iter()
        .filter(|unit| scanned.contains(databases.catalogs[&Pass::Base].relation(unit)))
        .collect();
    let mut blamed = Vec::new();
    for unit in units {
        let setups: BTreeMap<Pass, Vec<String>> = passes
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
            &passes,
            &setups,
            false,
        )?;
        swapped.baselines.clone_from(&observation.baselines);
        let (mut remaining, _) = assess::assess(&swapped, limits);
        if let Some(admitted) = measured.admitted {
            remaining.extend(assess::refusal(admitted, &swapped));
        }
        let name = databases.catalogs[&Pass::Base].name(&unit);
        let mut clears = false;
        for failure in &mut failures {
            if !remaining.iter().any(|left| left.matches(failure)) {
                failure.cleared_by.push(name.clone());
                clears = true;
            }
        }
        if clears {
            blamed.push(unit);
        }
    }
    let nested = databases.run_once(
        worst,
        measured.query,
        measured.statement,
        &Options {
            nested: true,
            timeout: Some(databases.settings.known_timeout),
            warm: measured.warm,
            ..Options::default()
        },
    )?;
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
        node: worst_plan.as_ref().and_then(plan::heaviest_scan),
        notes: plan_changes(observation, &passes),
        plans,
        nested: nested.nested,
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
            match localize_random(pair, persona, catalog, &statement, &original, seed)? {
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
    let mut blamed = Vec::new();
    for unit in catalog
        .units()
        .into_iter()
        .filter(|unit| scanned.contains(catalog.relation(unit)))
    {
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
                false
            )
            .is_ok()
        );
    }

    /// A reachable write refused by key is a broken query.
    #[test]
    fn a_reachable_write_refused_by_key_fails() {
        let measurement = failed_with("23503");
        assert!(
            refuse_errors(
                &write_query(),
                Variant::Reachable,
                Pass::Base,
                &measurement,
                false
            )
            .is_err()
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
                false
            )
            .is_err()
        );
    }
}
