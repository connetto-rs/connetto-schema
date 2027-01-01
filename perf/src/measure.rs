//! Runs one statement as a persona inside a rolled-back transaction and
//! reads what it cost from the transaction's own statistics counters, which
//! count every tuple the statement, its policies, its helpers and its
//! triggers touched, exactly.

use std::{
    collections::{BTreeMap, BTreeSet},
    fmt::Write as _,
    time::{Duration, Instant},
};

use serde::{Deserialize, Serialize};

use crate::{
    database::{Connection, literal, quote},
    error::Error,
    generate::Persona,
};

/// The SQLSTATE of a statement cancelled at its timeout.
pub const CANCELLED: &str = "57014";

/// What one run of a statement cost.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Measurement {
    /// The SQLSTATE and message the statement failed with.
    pub error: Option<(String, String)>,
    /// Tuples touched per relation, sequential reads plus index entries read.
    pub tuples: BTreeMap<String, u64>,
    /// Tuples read by sequential scans per relation.
    pub sequential_tuples: BTreeMap<String, u64>,
    /// Sequential scans per relation.
    pub sequential_scans: BTreeMap<String, u64>,
    /// Calls per function of the helper schemas.
    pub calls: BTreeMap<String, u64>,
    /// The `EXPLAIN (ANALYZE, FORMAT JSON)` plan of the statement.
    pub plan: Option<serde_json::Value>,
    /// The time of the warm-up statement, the statement and the checks
    /// deferred to its commit.
    #[serde(skip)]
    pub elapsed: Duration,
}

impl Measurement {
    /// Tuples touched over every relation.
    #[must_use]
    pub fn total(&self) -> u64 {
        self.tuples.values().sum()
    }

    /// Whether the statement was cancelled at its timeout.
    #[must_use]
    pub fn cancelled(&self) -> bool {
        self.error
            .as_ref()
            .is_some_and(|(code, _)| code == CANCELLED)
    }
}

/// One evaluation of a set-returning helper.
#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
pub struct Build {
    pub function: String,
    pub arguments: Vec<String>,
    pub rows: u64,
}

impl Build {
    /// The helper call, `authz.organization_kinds_with(admin)`.
    #[must_use]
    pub fn call(&self) -> String {
        format!("{}({})", self.function, self.arguments.join(", "))
    }
}

/// How to run a statement.
#[derive(Clone, Debug, Default)]
pub struct Options<'a> {
    /// Statements run as the superuser before the persona's, such as a policy
    /// swapped to its snapshot form.
    pub setup: &'a [String],
    /// Records every helper evaluation through wrappers that report it.
    pub builds: bool,
    /// Records the plans of every nested statement through `auto_explain`.
    pub nested: bool,
    /// Cancels the warm-up and the measured statement after this long each.
    pub timeout: Option<Duration>,
    /// Cancels them at this moment when it comes before `timeout`.
    pub deadline: Option<Instant>,
    /// A statement the persona runs uncounted before the measured one.
    pub warm: Option<&'a str>,
}

impl Options<'_> {
    /// The statement setting the time the next statement may take.
    fn cut_off(&self) -> String {
        let left = self
            .deadline
            .map(|deadline| deadline.saturating_duration_since(Instant::now()))
            // Zero would let the statement run without end.
            .map(|left| left.max(Duration::from_millis(1)));
        let milliseconds = self
            .timeout
            .filter(|timeout| !timeout.is_zero())
            .into_iter()
            .chain(left)
            .min()
            .map_or(0, |limit| limit.as_millis());
        format!("SET LOCAL statement_timeout = {milliseconds}")
    }
}

/// The SQLSTATE and message of an error the server raised.
fn raised(error: &postgres::Error) -> Option<(String, String)> {
    let database = error.as_db_error()?;
    Some((
        database.code().code().to_owned(),
        database.message().to_owned(),
    ))
}

/// What a run returned besides the measurement.
#[derive(Clone, Debug, Default)]
pub struct Run {
    pub measurement: Measurement,
    pub builds: Vec<Build>,
    pub nested: Vec<String>,
}

/// The helper schemas of connetto-schema.
const HELPER_SCHEMAS: [&str; 3] = ["authz", "authz_private", "authz_write"];

/// A connection measuring statements, with the wrapper definitions of its
/// database prepared once.
pub struct Session {
    pub connection: Connection,
    helper_schemas: Vec<String>,
    wrappers: Option<String>,
}

const SNAPSHOT_TUPLES: &str = "
SELECT format('%I.%I', namespace.nspname, class.relname),
  pg_stat_get_xact_numscans(class.oid),
  pg_stat_get_xact_tuples_returned(class.oid)
    + coalesce((SELECT sum(pg_stat_get_xact_tuples_returned(item.indexrelid))::bigint FROM pg_index item
      WHERE item.indrelid = class.oid), 0),
  pg_stat_get_xact_tuples_returned(class.oid)
FROM pg_class class JOIN pg_namespace namespace ON namespace.oid = class.relnamespace
WHERE class.relkind IN ('r', 'p', 'm')
  AND namespace.nspname NOT IN ('pg_catalog', 'information_schema', 'pg_toast', 'reach', 'perf')";

const SNAPSHOT_CALLS: &str = "
SELECT format('%I.%I(%s)', namespace.nspname, function.proname, replace(oidvectortypes(function.proargtypes), ', ', ',')),
  coalesce(pg_stat_get_xact_function_calls(function.oid), 0)
FROM pg_proc function JOIN pg_namespace namespace ON namespace.oid = function.pronamespace
WHERE namespace.nspname = ANY ($1)
  AND NOT EXISTS (SELECT FROM pg_depend member
    WHERE member.classid = 'pg_proc'::regclass AND member.objid = function.oid AND member.deptype = 'e')";

type Snapshot = (BTreeMap<String, (u64, u64, u64)>, BTreeMap<String, u64>);

impl Session {
    /// A session on `connection`, counting the calls and builds of the helpers
    /// in the schemas of connetto-schema and in `further_schemas`.
    ///
    /// # Errors
    ///
    /// Returns the error loading `auto_explain`.
    pub fn new(mut connection: Connection, further_schemas: &[String]) -> Result<Self, Error> {
        connection.client.batch_execute("LOAD 'auto_explain'")?;
        let helper_schemas: BTreeSet<String> = HELPER_SCHEMAS
            .into_iter()
            .map(str::to_owned)
            .chain(further_schemas.iter().cloned())
            .collect();
        Ok(Self {
            connection,
            helper_schemas: helper_schemas.into_iter().collect(),
            wrappers: None,
        })
    }

    /// Runs `statement` as `persona` three times and returns the third run,
    /// once catalog caches and hint bits have settled.
    ///
    /// # Errors
    ///
    /// Returns an error of the server other than one the statement raised.
    pub fn settled(
        &mut self,
        persona: &Persona,
        statement: &str,
        options: &Options<'_>,
    ) -> Result<Run, Error> {
        self.run(persona, statement, options)?;
        self.run(persona, statement, options)?;
        self.run(persona, statement, options)
    }

    /// Runs `statement` once as `persona` inside a transaction it rolls back.
    ///
    /// # Errors
    ///
    /// Returns an error of the server other than one the statement raised.
    pub fn run(
        &mut self,
        persona: &Persona,
        statement: &str,
        options: &Options<'_>,
    ) -> Result<Run, Error> {
        if options.builds {
            self.prepare_wrappers()?;
        }
        let wrappers = if options.builds {
            self.wrappers.as_deref()
        } else {
            None
        };
        self.connection.take_notices();
        let client = &mut self.connection.client;
        let mut transaction = client.transaction()?;
        transaction.batch_execute(
            "SET LOCAL jit = off; SET LOCAL max_parallel_workers_per_gather = 0; SET LOCAL work_mem = '64MB';
             SET LOCAL track_functions = 'all'; SET LOCAL statement_timeout = 0;",
        )?;
        for setup in options.setup {
            transaction.batch_execute(setup)?;
        }
        if let Some(wrappers) = wrappers {
            transaction.batch_execute(wrappers)?;
        }
        if options.nested {
            transaction.batch_execute(
                "SET LOCAL auto_explain.log_min_duration = 0; SET LOCAL auto_explain.log_analyze = on;
                 SET LOCAL auto_explain.log_timing = off; SET LOCAL auto_explain.log_buffers = on;
                 SET LOCAL auto_explain.log_nested_statements = on; SET LOCAL auto_explain.log_format = 'json';
                 SET LOCAL auto_explain.log_level = 'notice';",
            )?;
        }
        transaction.batch_execute(&request_settings(persona))?;
        let mut warmed = Duration::ZERO;
        if let Some(warm) = options.warm {
            transaction.batch_execute(persona.set_role_statement())?;
            transaction.batch_execute(&options.cut_off())?;
            let started = Instant::now();
            let outcome = transaction.batch_execute(warm);
            warmed = started.elapsed();
            if let Err(error) = outcome {
                let failure = raised(&error).filter(|(code, _)| code == CANCELLED);
                if failure.is_none() {
                    return Err(error.into());
                }
                transaction.rollback()?;
                return Ok(Run {
                    measurement: Measurement {
                        error: failure,
                        elapsed: warmed,
                        ..Measurement::default()
                    },
                    ..Run::default()
                });
            }
            transaction.batch_execute("RESET ROLE; SET LOCAL statement_timeout = 0")?;
        }
        let before = snapshot(&mut transaction, &self.helper_schemas)?;
        transaction.batch_execute(persona.set_role_statement())?;
        transaction.batch_execute("SAVEPOINT measured")?;
        transaction.batch_execute(&options.cut_off())?;
        let started = Instant::now();
        let explained = transaction.query_one(
            &format!("EXPLAIN (ANALYZE, BUFFERS, TIMING OFF, FORMAT JSON) {statement}"),
            &[],
        );
        // Deferred constraints are checked after the statement, as a commit
        // checks them, so a grantee subtype finds the grantee row its own
        // trigger wrote.
        let outcome = explained.and_then(|row| {
            transaction
                .batch_execute("SET CONSTRAINTS ALL IMMEDIATE")
                .map(|()| row)
        });
        let elapsed = warmed + started.elapsed();
        let (plan, error) = match outcome {
            Ok(row) => (Some(row.get::<_, serde_json::Value>(0)), None),
            Err(error) => {
                let Some(failure) = raised(&error) else {
                    return Err(error.into());
                };
                transaction.batch_execute("ROLLBACK TO SAVEPOINT measured")?;
                (None, Some(failure))
            }
        };
        transaction.batch_execute("RESET ROLE; SET LOCAL statement_timeout = 0")?;
        let after = snapshot(&mut transaction, &self.helper_schemas)?;
        transaction.rollback()?;

        let measurement = Measurement {
            error,
            plan,
            elapsed,
            ..difference(&before, &after)
        };
        let mut run = Run {
            measurement,
            ..Run::default()
        };
        for notice in self.connection.take_notices() {
            if let Some(build) = notice.strip_prefix("perf-build ") {
                run.builds.push(serde_json::from_str(build)?);
            } else if options.nested {
                run.nested.push(notice);
            }
        }
        Ok(run)
    }

    /// Statements replacing every set-returning definer helper of the helper
    /// schemas with a wrapper that calls a copy of it and reports the call,
    /// its arguments and the rows it returned.
    fn prepare_wrappers(&mut self) -> Result<(), Error> {
        if self.wrappers.is_some() {
            return Ok(());
        }
        let rows = self.connection.client.query(
            "SELECT quote_ident(namespace.nspname), quote_ident(function.proname), pg_get_functiondef(function.oid),
               pg_get_function_arguments(function.oid), pg_get_function_identity_arguments(function.oid),
               pg_get_function_result(function.oid), function.proisstrict, function.prorows::bigint,
               function.pronargs::integer, quote_ident(pg_get_userbyid(function.proowner)),
               CASE function.provolatile WHEN 'i' THEN 'IMMUTABLE' WHEN 's' THEN 'STABLE' ELSE 'VOLATILE' END,
               quote_ident('perf_' || namespace.nspname)
             FROM pg_proc function JOIN pg_namespace namespace ON namespace.oid = function.pronamespace
             WHERE namespace.nspname = ANY ($1) AND function.proretset AND function.prosecdef
               AND NOT EXISTS (SELECT FROM pg_depend member
                 WHERE member.classid = 'pg_proc'::regclass AND member.objid = function.oid AND member.deptype = 'e')
             ORDER BY 1, function.proname, function.oid",
            &[&self.helper_schemas],
        )?;
        let mut wrappers = String::new();
        for schema in &self.helper_schemas {
            let _ = writeln!(
                wrappers,
                "CREATE SCHEMA {copies}; GRANT USAGE ON SCHEMA {copies} TO PUBLIC;",
                copies = quote(&format!("perf_{schema}"))
            );
        }
        for row in &rows {
            let schema: String = row.get(0);
            let name: String = row.get(1);
            let definition: String = row.get(2);
            let arguments: String = row.get(3);
            let identity: String = row.get(4);
            let result: String = row.get(5);
            let strict: bool = row.get(6);
            let estimate: i64 = row.get(7);
            let count: i32 = row.get(8);
            let owner: String = row.get(9);
            let volatility: String = row.get(10);
            let original: String = row.get(11);
            let copy = definition.replacen(
                &format!("FUNCTION {schema}."),
                &format!("FUNCTION {original}."),
                1,
            );
            let reported_name = literal(&format!("{schema}.{name}"));
            let positions: Vec<String> =
                (1..=count).map(|position| format!("${position}")).collect();
            let passed = positions.join(", ");
            let reported = positions
                .iter()
                .map(|position| format!("{position}::text"))
                .collect::<Vec<_>>()
                .join(", ");
            let _ = write!(
                wrappers,
                "{copy};
ALTER FUNCTION {original}.{name}({identity}) OWNER TO {owner};
GRANT EXECUTE ON FUNCTION {original}.{name}({identity}) TO PUBLIC;
CREATE OR REPLACE FUNCTION {schema}.{name}({arguments}) RETURNS {result} LANGUAGE plpgsql {volatility}{strict} ROWS {estimate} AS $perf$
DECLARE perf_rows bigint;
BEGIN
  RETURN QUERY SELECT * FROM {original}.{name}({passed});
  GET DIAGNOSTICS perf_rows = ROW_COUNT;
  RAISE NOTICE 'perf-build %', json_build_object('function', {reported_name}, 'arguments', json_build_array({reported}), 'rows', perf_rows);
END
$perf$;
",
                strict = if strict { " STRICT" } else { "" },
            );
        }
        self.wrappers = Some(wrappers);
        Ok(())
    }
}

/// The statements binding the request settings of `persona` to the
/// transaction.
pub(crate) fn request_settings(persona: &Persona) -> String {
    persona
        .settings
        .iter()
        .fold(String::new(), |mut statements, (name, value)| {
            let _ = write!(
                statements,
                "SELECT set_config({}, {}, true);",
                literal(name),
                literal(value)
            );
            statements
        })
}

fn snapshot(
    transaction: &mut postgres::Transaction<'_>,
    helper_schemas: &[String],
) -> Result<Snapshot, Error> {
    let tuples = transaction
        .query(SNAPSHOT_TUPLES, &[])?
        .iter()
        .map(|row| {
            (
                row.get::<_, String>(0),
                (
                    unsigned(row.get(1)),
                    unsigned(row.get(2)),
                    unsigned(row.get(3)),
                ),
            )
        })
        .collect();
    let calls = transaction
        .query(SNAPSHOT_CALLS, &[&helper_schemas])?
        .iter()
        .map(|row| (row.get::<_, String>(0), unsigned(row.get(1))))
        .collect();
    Ok((tuples, calls))
}

/// What the counters rose by between two snapshots.
fn difference(before: &Snapshot, after: &Snapshot) -> Measurement {
    let mut measurement = Measurement::default();
    for (relation, (scans, tuples, sequential)) in &after.0 {
        let (scans_before, tuples_before, sequential_before) =
            before.0.get(relation).copied().unwrap_or_default();
        if *tuples > tuples_before {
            measurement
                .tuples
                .insert(relation.clone(), tuples - tuples_before);
        }
        if *scans > scans_before {
            measurement
                .sequential_scans
                .insert(relation.clone(), scans - scans_before);
        }
        if *sequential > sequential_before {
            measurement
                .sequential_tuples
                .insert(relation.clone(), sequential - sequential_before);
        }
    }
    for (function, calls) in &after.1 {
        let calls_before = before.1.get(function).copied().unwrap_or_default();
        if *calls > calls_before {
            measurement
                .calls
                .insert(function.clone(), calls - calls_before);
        }
    }
    measurement
}

fn unsigned(count: i64) -> u64 {
    u64::try_from(count).expect("statistics counters are never negative")
}
