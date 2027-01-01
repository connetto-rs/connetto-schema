//! Connections and the databases a run loads, through the `postgres` driver
//! since every statement is known only at run time.

use std::{
    borrow::Cow,
    collections::{BTreeMap, btree_map::Entry},
    fmt::Write as _,
    io::Write as _,
    sync::Arc,
    time::{Duration, Instant},
};

use parking_lot::Mutex;
use postgres::{Client, Config, NoTls, Transaction};

use crate::{
    error::Error,
    generate::{
        Anchor, Audiences, Extension, Generator, Pass, Persona, copy::Batch, organization::PAST,
    },
    progress,
};

/// One connection, keeping the notices the server sends it.
pub struct Connection {
    pub client: Client,
    notices: Arc<Mutex<Vec<String>>>,
}

impl Connection {
    /// Connects to `database` on the server `url` names.
    ///
    /// # Errors
    ///
    /// Returns the error of parsing `url` or connecting.
    pub fn open(url: &str, database: &str) -> Result<Self, Error> {
        let notices = Arc::new(Mutex::new(Vec::new()));
        let sink = Arc::clone(&notices);
        let mut config: Config = url.parse()?;
        config.dbname(database);
        config.notice_callback(move |notice| {
            sink.lock().push(notice.message().to_owned());
        });
        Ok(Self {
            client: config.connect(NoTls)?,
            notices,
        })
    }

    /// The notices received since the last call.
    pub fn take_notices(&self) -> Vec<String> {
        std::mem::take(&mut *self.notices.lock())
    }
}

/// The schema revision a load writes to, against the one the generator was
/// written for.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Revision {
    Current,
    /// The base of a comparison. Generated tables and columns the schema
    /// lacks are left out.
    Earlier,
}

/// The server a run uses and the prefix of every database it creates.
#[derive(Clone, Debug)]
pub struct Server {
    pub url: String,
    pub prefix: String,
    pub template: String,
}

impl Server {
    /// The name of the database `pass` writes.
    #[must_use]
    pub fn database(&self, pass: Pass) -> String {
        format!("{}_{}", self.prefix, pass.name())
    }

    /// The name of the copy of the database of `pass` with every policy and
    /// view in snapshot form.
    #[must_use]
    pub fn comparator(&self, pass: Pass) -> String {
        format!("{}_comparator", self.database(pass))
    }

    /// Connects to `database`.
    ///
    /// # Errors
    ///
    /// Returns the connection error.
    pub fn connect(&self, database: &str) -> Result<Connection, Error> {
        Connection::open(&self.url, database)
    }

    /// Creates `database` as a copy of `template`, dropping any earlier one.
    ///
    /// # Errors
    ///
    /// Returns the error of dropping or creating it.
    pub fn create(&self, database: &str, template: &str) -> Result<(), Error> {
        let mut connection = self.connect("postgres")?;
        create(&mut connection.client, database, template)
    }

    /// Creates `name` as a physical copy of `template`, which is removed when
    /// dropped.
    ///
    /// # Errors
    ///
    /// Returns an error connecting or creating the copy.
    pub fn measurement_copy(
        &self,
        template: &str,
        name: String,
    ) -> Result<MeasurementDatabase, Error> {
        let cleanup = format!("DROP DATABASE IF EXISTS {} WITH (FORCE)", quote(&name));
        let mut database = MeasurementDatabase {
            administrator: self.connect("postgres")?,
            name,
            cleanup,
            cleanup_attempted: false,
        };
        create(&mut database.administrator.client, &database.name, template)?;
        Ok(database)
    }

    /// Creates the base database from the schema template, runs `prepare` on
    /// it, and loads the three databases.
    ///
    /// # Errors
    ///
    /// Returns the first error creating, preparing or loading a database.
    pub fn load(
        &self,
        seed: u64,
        sizes: crate::generate::Sizes,
        prepare: &str,
        extension: &dyn Extension,
        revision: Revision,
    ) -> Result<(), Error> {
        let base = self.database(Pass::Base);
        progress::timed(format_args!("created {base}"), || {
            self.create(&base, &self.template)
        })?;
        let mut connection = self.connect(&base)?;
        connection.client.batch_execute(prepare)?;
        connection.client.batch_execute(
            "CREATE SCHEMA perf;
             CREATE TABLE perf.personas (name TEXT PRIMARY KEY, settings JSONB NOT NULL);
             CREATE TABLE perf.anchors (persona TEXT NOT NULL, name TEXT NOT NULL, reachable TEXT NOT NULL,
               unreachable TEXT NOT NULL, PRIMARY KEY (persona, name));
             REVOKE ALL ON FUNCTION pg_catalog.pg_sleep(double precision), pg_catalog.pg_sleep_for(interval),
               pg_catalog.pg_sleep_until(timestamp with time zone) FROM PUBLIC;",
        )?;
        disable_maintenance(&mut connection.client)?;
        let audiences = audiences(&mut connection.client)?;
        let generator = Generator::new(seed, sizes, audiences)?;
        drop(connection);
        for pass in Pass::ALL {
            let database = self.database(pass);
            if pass != Pass::Base {
                progress::timed(format_args!("copied {base} to {database}"), || {
                    self.create(&database, &base)
                })?;
            }
            let mut connection = self.connect(&database)?;
            write(
                &mut connection.client,
                &generator,
                pass,
                extension,
                revision,
            )?;
        }
        Ok(())
    }
}

/// A disposable physical copy of a database, removed when dropped.
pub struct MeasurementDatabase {
    administrator: Connection,
    name: String,
    cleanup: String,
    cleanup_attempted: bool,
}

impl MeasurementDatabase {
    /// The name of the copy.
    #[must_use]
    pub fn name(&self) -> &str {
        &self.name
    }

    /// Drops the copy once its sessions have exited.
    ///
    /// # Errors
    ///
    /// Returns an error waiting for the sessions or dropping the copy.
    pub fn remove(&mut self) -> Result<(), Error> {
        if !self.cleanup_attempted {
            self.cleanup_attempted = true;
            let deadline = Instant::now() + Duration::from_secs(2);
            loop {
                let active: bool = self
                    .administrator
                    .client
                    .query_one(
                        "SELECT EXISTS (SELECT FROM pg_stat_activity WHERE datname = $1)",
                        &[&self.name],
                    )?
                    .get(0);
                let remaining = deadline
                    .checked_duration_since(Instant::now())
                    .filter(|remaining| !remaining.is_zero())
                    .ok_or_else(|| Error::BackendExitTimeout {
                        database: self.name.clone(),
                    })?;
                if !active {
                    break;
                }
                // PostgreSQL exposes no SQL notification for completed backend exit.
                std::thread::sleep(remaining.min(Duration::from_millis(1)));
            }
            self.administrator.client.batch_execute(&self.cleanup)?;
        }
        Ok(())
    }
}

impl Drop for MeasurementDatabase {
    fn drop(&mut self) {
        let _ = self.remove();
    }
}

fn create(client: &mut Client, database: &str, template: &str) -> Result<(), Error> {
    if client
        .query_opt(
            "SELECT datistemplate FROM pg_database WHERE datname = $1",
            &[&database],
        )?
        .is_some_and(|row| row.get::<_, bool>(0))
    {
        client.batch_execute(&format!(
            "ALTER DATABASE {} IS_TEMPLATE false",
            quote(database)
        ))?;
    }
    client.batch_execute(&format!(
        "DROP DATABASE IF EXISTS {} WITH (FORCE)",
        quote(database)
    ))?;
    client.batch_execute(&format!(
        "CREATE DATABASE {} TEMPLATE {} STRATEGY FILE_COPY",
        quote(database),
        quote(template)
    ))?;
    Ok(())
}

fn audiences(client: &mut Client) -> Result<Audiences, Error> {
    let row = client.query_one(
        "SELECT everyone.namespace_id::text, everyone.id::text, signed_in.id::text
         FROM public.grantees everyone, public.grantees signed_in
         WHERE everyone.kind = 'everyone' AND signed_in.kind = 'signed_in'",
        &[],
    )?;
    Ok(Audiences {
        namespace: row.get(0),
        everyone: row.get(1),
        signed_in: row.get(2),
    })
}

/// Loads `pass` with the audit and edit claim triggers off, records its personas and
/// anchors, and freezes and analyzes the database.
///
/// Autovacuum is off, so the load analyzes what it wrote itself each time the
/// number of batches doubles. The triggers otherwise keep the plans made for
/// empty tables.
fn write(
    client: &mut Client,
    generator: &Generator,
    pass: Pass,
    extension: &dyn Extension,
    revision: Revision,
) -> Result<(), Error> {
    let triggers: Vec<(String, String)> = client
        .query(
            "SELECT trigger.tgrelid::regclass::text, quote_ident(trigger.tgname)
             FROM pg_trigger trigger JOIN pg_proc function ON function.oid = trigger.tgfoid
             WHERE function.pronamespace = 'authz_write'::regnamespace
               AND (function.proname LIKE 'record\\_%audit\\_event%' OR function.proname LIKE '%\\_edit\\_claim%')
               AND NOT trigger.tgisinternal",
            &[],
        )?
        .iter()
        .map(|row| (row.get(0), row.get(1)))
        .collect();
    let toggle = |state: &str| {
        triggers
            .iter()
            .fold(String::new(), |mut statements, (table, trigger)| {
                let _ = write!(statements, "ALTER TABLE {table} {state} TRIGGER {trigger};");
                statements
            })
    };
    client.batch_execute(&toggle("DISABLE"))?;
    let mut loader = Loader {
        revision,
        fits: BTreeMap::new(),
        batches: 0,
    };
    let (mut personas, mut anchors) = progress::timed(
        format_args!("generated and loaded the {} data", pass.name()),
        || {
            generator.write(revision, pass, extension, &mut |batch| {
                loader.copy(client, &batch)
            })
        },
    )?;
    let mut transaction = client.transaction()?;
    transaction.batch_execute(&format!(
        "SET LOCAL session_replication_role = replica;
         UPDATE public.organizations
           SET founded_at = TIMESTAMPTZ {past}
           WHERE founded_at IS NOT NULL;
         UPDATE public.resources
           SET archived_at = TIMESTAMPTZ {past}
           WHERE archived_at IS NOT NULL;
         UPDATE public.share_links
           SET revoked_at = TIMESTAMPTZ {past}
           WHERE revoked_at IS NOT NULL;",
        past = literal(PAST),
    ))?;
    transaction.commit()?;
    analyze(client, "ANALYZE")?;
    let (further_personas, further_anchors) =
        progress::timed(format_args!("populated the {} data", pass.name()), || {
            extension.populate(revision, pass, generator, client)
        })?;
    personas.extend(further_personas);
    anchors.extend(further_anchors);
    client.batch_execute(&toggle("ENABLE"))?;
    record(client, &personas, &anchors)?;
    progress::timed(
        format_args!("froze and analyzed the {} data", pass.name()),
        || freeze_and_analyze(client),
    )?;
    disable_maintenance(client)?;
    Ok(())
}

const ROWS_PER_TARGET: i64 = 300;
const HIGHEST_TARGET: i64 = 10_000;

/// Freezes and analyzes every table, as [`analyze`] does.
///
/// # Errors
///
/// Returns the error of the server.
pub(crate) fn freeze_and_analyze(client: &mut Client) -> Result<(), Error> {
    analyze(client, "VACUUM (FREEZE, ANALYZE)")
}

/// Runs `command`, reading every table of up to 3 million rows whole so that
/// the same rows always give the same statistics.
///
/// PostgreSQL reads 300 blocks and keeps 300 rows per unit of the highest
/// statistics target of a table. Raising the target of one column therefore
/// widens the sample while the other columns keep their detail. The target is
/// restored afterwards, so a copy of the database loads at the usual cost.
fn analyze(client: &mut Client, command: &str) -> Result<(), Error> {
    let mut raise = String::new();
    let mut restore = String::new();
    for table in client.query(
        "SELECT class.oid::regclass::text, quote_ident((array_agg(attribute.attname ORDER BY attribute.attnum))[1]),
           (array_agg(coalesce(attribute.attstattarget::integer, -1) ORDER BY attribute.attnum))[1],
           max(coalesce(nullif(attribute.attstattarget::integer, -1), current_setting('default_statistics_target')::integer))::bigint,
           pg_relation_size(class.oid) / current_setting('block_size')::bigint
         FROM pg_class class
         JOIN pg_namespace namespace ON namespace.oid = class.relnamespace
         JOIN pg_attribute attribute ON attribute.attrelid = class.oid
         WHERE class.relkind = 'r'
           AND namespace.nspname NOT IN ('pg_catalog', 'information_schema', 'pg_toast')
           AND attribute.attnum > 0 AND NOT attribute.attisdropped AND attribute.attgenerated <> 'v'
         GROUP BY class.oid",
        &[],
    )? {
        let (relation, column): (String, String) = (table.get(0), table.get(1));
        let (own, highest, blocks): (i32, i64, i64) = (table.get(2), table.get(3), table.get(4));
        let rows: i64 = client
            .query_one(&format!("SELECT count(*) FROM {relation}"), &[])?
            .get(0);
        let needed = (rows.max(blocks) + ROWS_PER_TARGET - 1) / ROWS_PER_TARGET;
        if needed > highest && needed <= HIGHEST_TARGET {
            for (statements, target) in [(&mut raise, needed), (&mut restore, own.into())] {
                let _ = write!(
                    statements,
                    "ALTER TABLE {relation} ALTER COLUMN {column} SET STATISTICS {target};"
                );
            }
        }
    }
    client.batch_execute(&raise)?;
    client.batch_execute(command)?;
    client.batch_execute(&restore)?;
    Ok(())
}

/// The tables too large for [`analyze`] to read whole.
///
/// # Errors
///
/// Returns the error of the server.
pub(crate) fn sampled(client: &mut Client) -> Result<Vec<String>, Error> {
    Ok(client
        .query(
            "SELECT format('%I.%I', namespace.nspname, class.relname)
             FROM pg_class class
             JOIN pg_namespace namespace ON namespace.oid = class.relnamespace
             WHERE class.relkind = 'r'
               AND namespace.nspname NOT IN ('pg_catalog', 'information_schema', 'pg_toast')
               AND greatest(class.reltuples, class.relpages) > $1::bigint
             ORDER BY 1",
            &[&(ROWS_PER_TARGET * HIGHEST_TARGET)],
        )?
        .iter()
        .map(|row| row.get(0))
        .collect())
}

/// Gives each [`sampled`] table of `target` the statistics `source` holds of
/// the same values, and returns the names of those it could not share.
///
/// # Errors
///
/// Returns the error of either server.
pub(crate) fn share_statistics(
    source: &mut Client,
    target: &mut Client,
) -> Result<Vec<String>, Error> {
    let version: i32 = target
        .query_one("SELECT current_setting('server_version_num')::integer", &[])?
        .get(0);
    let mut apart = Vec::new();
    for table in sampled(target)? {
        let held = Statistic::read(target, &table)?;
        // PostgreSQL restores statistics from version 18.
        let mut shared = if version < 180_000 {
            Vec::new()
        } else {
            Statistic::read(source, &table)?
        };
        shared.retain(|statistic| held.contains(statistic));
        let equal = if shared.is_empty() {
            Vec::new()
        } else {
            let before = fingerprints(source, &table, &shared)?;
            let after = fingerprints(target, &table, &shared)?;
            // The first fingerprint is the row count, which every statistic depends on.
            let rows = before[0] == after[0];
            before[1..]
                .iter()
                .zip(&after[1..])
                .map(|(before, after)| rows && before == after)
                .collect()
        };
        let mut transaction = target.transaction()?;
        let mut restored = Vec::new();
        for (statistic, equal) in shared.iter().zip(equal) {
            if equal && statistic.restore(source, &mut transaction)? {
                restored.push(statistic);
            }
        }
        if version >= 180_000 {
            restore_sizes(source, &mut transaction, &table)?;
        }
        transaction.commit()?;
        apart.extend(
            held.iter()
                .filter(|statistic| !restored.contains(statistic))
                .map(|statistic| format!("{}.{}", statistic.relation, statistic.column)),
        );
        for row in target.query(
            "SELECT format('%I.%I', namespace.nspname, extended.stxname)
             FROM pg_statistic_ext extended
             JOIN pg_namespace namespace ON namespace.oid = extended.stxnamespace
             WHERE extended.stxrelid = to_regclass($1) ORDER BY 1",
            &[&table],
        )? {
            apart.push(row.get(0));
        }
    }
    Ok(apart)
}

/// What the planner knows of a column, or of an expression an index computes.
#[derive(PartialEq, Eq)]
struct Statistic {
    /// The table or index that holds it.
    relation: String,
    column: String,
    data_type: String,
    /// The value in terms of a row of the table.
    expression: String,
    /// The rows it covers.
    predicate: String,
}

impl Statistic {
    /// The statistics of `table` and its indexes, none when it is missing.
    fn read(client: &mut Client, table: &str) -> Result<Vec<Self>, Error> {
        Ok(client
            .query(
                "SELECT format('%I.%I', namespace.nspname, class.relname), quote_ident(attribute.attname),
                   format_type(attribute.atttypid, attribute.atttypmod),
                   CASE WHEN item.indexrelid IS NULL THEN quote_ident(attribute.attname)
                     ELSE pg_get_indexdef(class.oid, attribute.attnum, false) END,
                   coalesce(pg_get_expr(item.indpred, item.indrelid), 'true')
                 FROM pg_class class
                 JOIN pg_namespace namespace ON namespace.oid = class.relnamespace
                 LEFT JOIN pg_index item ON item.indexrelid = class.oid
                 JOIN pg_attribute attribute ON attribute.attrelid = class.oid
                 WHERE to_regclass($1) IN (class.oid, item.indrelid)
                   AND attribute.attnum > 0 AND NOT attribute.attisdropped AND attribute.attgenerated <> 'v'
                   AND (item.indexrelid IS NULL OR item.indkey[attribute.attnum - 1] = 0)
                 ORDER BY 1, 2",
                &[&table],
            )?
            .iter()
            .map(|row| Self {
                relation: row.get(0),
                column: row.get(1),
                data_type: row.get(2),
                expression: row.get(3),
                predicate: row.get(4),
            })
            .collect())
    }

    /// Replaces this statistic in `target` with that of `source`, and returns
    /// whether the server took all of it.
    fn restore(&self, source: &mut Client, target: &mut Transaction<'_>) -> Result<bool, Error> {
        let statements = source.query_opt(
            "SELECT format('SELECT pg_clear_attribute_stats(%L, %L, %L, false)', schemaname, tablename, attname),
               format('SELECT pg_restore_attribute_stats(
                 ''schemaname'', %L, ''relname'', %L, ''attname'', %L, ''inherited'', false,
                 ''null_frac'', %L::real, ''avg_width'', %L::integer, ''n_distinct'', %L::real,
                 ''most_common_vals'', %L::text, ''most_common_freqs'', %L::real[],
                 ''histogram_bounds'', %L::text, ''correlation'', %L::real,
                 ''most_common_elems'', %L::text, ''most_common_elem_freqs'', %L::real[],
                 ''elem_count_histogram'', %L::real[], ''range_length_histogram'', %L::text,
                 ''range_empty_frac'', %L::real, ''range_bounds_histogram'', %L::text)',
                 schemaname, tablename, attname, null_frac, avg_width, n_distinct,
                 most_common_vals, most_common_freqs, histogram_bounds, correlation,
                 most_common_elems, most_common_elem_freqs, elem_count_histogram,
                 range_length_histogram, range_empty_frac, range_bounds_histogram)
             FROM pg_stats
             WHERE format('%I.%I', schemaname, tablename) = $1 AND quote_ident(attname) = $2 AND NOT inherited",
            &[&self.relation, &self.column],
        )?;
        let Some(statements) = statements else {
            return Ok(false);
        };
        let mut savepoint = target.transaction()?;
        savepoint.batch_execute(statements.get(0))?;
        let whole = savepoint
            .query_one(statements.get::<_, &str>(1), &[])?
            .get(0);
        if whole {
            savepoint.commit()?;
        } else {
            savepoint.rollback()?;
        }
        Ok(whole)
    }
}

/// The row count of `table`, then a digest of the values each of `statistics`
/// describes, in any order of the rows.
fn fingerprints(
    client: &mut Client,
    table: &str,
    statistics: &[Statistic],
) -> Result<Vec<Option<String>>, Error> {
    let mut query = "SELECT count(*)::text".to_owned();
    for statistic in statistics {
        let _ = write!(
            query,
            ", sum(hashtextextended(({})::text, 0)::numeric) FILTER (WHERE {})::text",
            statistic.expression, statistic.predicate
        );
    }
    let _ = write!(query, " FROM {table}");
    let row = client.query_one(&query, &[])?;
    Ok((0..row.len()).map(|position| row.get(position)).collect())
}

/// Gives `table` and its indexes the row and page estimates of `source` where
/// both files have the same size.
fn restore_sizes(
    source: &mut Client,
    target: &mut Transaction<'_>,
    table: &str,
) -> Result<(), Error> {
    for row in source.query(
        "SELECT format('%I.%I', namespace.nspname, class.relname), pg_relation_size(class.oid),
           format('SELECT pg_restore_relation_stats(
             ''schemaname'', %L, ''relname'', %L, ''relpages'', %L::integer, ''reltuples'', %L::real,
             ''relallvisible'', %L::integer, ''relallfrozen'', %L::integer)',
             namespace.nspname, class.relname, class.relpages, class.reltuples,
             class.relallvisible, class.relallfrozen)
         FROM pg_class class
         JOIN pg_namespace namespace ON namespace.oid = class.relnamespace
         LEFT JOIN pg_index item ON item.indexrelid = class.oid
         WHERE to_regclass($1) IN (class.oid, item.indrelid)",
        &[&table],
    )? {
        let (relation, size): (String, i64) = (row.get(0), row.get(1));
        let held: Option<i64> = target
            .query_one("SELECT pg_relation_size(to_regclass($1))", &[&relation])?
            .get(0);
        if held == Some(size) {
            target.batch_execute(row.get(2))?;
        }
    }
    Ok(())
}

fn disable_maintenance(client: &mut Client) -> Result<(), Error> {
    client.batch_execute(
        "DO $maintenance$ DECLARE relation regclass; BEGIN
           FOR relation IN
             SELECT class.oid::regclass FROM pg_class class
             JOIN pg_namespace namespace ON namespace.oid = class.relnamespace
             WHERE class.relkind = 'r'
               AND namespace.nspname NOT IN ('pg_catalog', 'information_schema', 'pg_toast')
           LOOP
             EXECUTE format('ALTER TABLE %s SET (autovacuum_enabled = false)', relation);
           END LOOP;
         END $maintenance$",
    )?;
    Ok(())
}

/// What of a `COPY` a schema has room for.
enum Fit {
    Whole,
    Columns {
        statement: String,
        positions: Vec<usize>,
    },
    Nothing,
}

impl Fit {
    /// Compares the columns `statement` lists with those of its table.
    fn read(client: &mut Client, statement: &str) -> Result<Self, Error> {
        let Some((table, columns)) = statement
            .strip_prefix("COPY ")
            .and_then(|rest| rest.split_once('('))
            .and_then(|(table, rest)| Some((table.trim(), rest.split_once(')')?.0)))
        else {
            return Ok(Self::Whole);
        };
        let columns: Vec<&str> = columns.split(',').map(str::trim).collect();
        let present: Vec<String> = client
            .query(
                "SELECT quote_ident(attname) FROM pg_attribute
                 WHERE attrelid = to_regclass($1) AND attnum > 0 AND NOT attisdropped",
                &[&table],
            )?
            .iter()
            .map(|row| row.get(0))
            .collect();
        let positions: Vec<usize> = (0..columns.len())
            .filter(|&position| present.iter().any(|column| column == columns[position]))
            .collect();
        if positions.is_empty() {
            progress::line(format_args!("left out {table}, which the schema lacks"));
            return Ok(Self::Nothing);
        }
        if positions.len() == columns.len() {
            return Ok(Self::Whole);
        }
        let kept: Vec<&str> = positions
            .iter()
            .map(|&position| columns[position])
            .collect();
        progress::line(format_args!("loads only {} of {table}", kept.join(", ")));
        Ok(Self::Columns {
            statement: format!("COPY {table} ({}) FROM STDIN", kept.join(", ")),
            positions,
        })
    }
}

/// Copies the batches of one pass.
struct Loader {
    revision: Revision,
    fits: BTreeMap<&'static str, Fit>,
    batches: u32,
}

impl Loader {
    fn copy(&mut self, client: &mut Client, batch: &Batch) -> Result<(), Error> {
        if self.revision == Revision::Earlier {
            for (statement, _, _) in batch.copies() {
                if let Entry::Vacant(vacant) = self.fits.entry(statement) {
                    vacant.insert(Fit::read(client, statement)?);
                }
            }
        }
        let mut transaction = client.transaction()?;
        for (statement, rows, _) in batch.copies() {
            let (statement, rows) = match self.fits.get(statement) {
                None | Some(Fit::Whole) => (statement, Cow::Borrowed(rows)),
                Some(Fit::Nothing) => continue,
                Some(Fit::Columns {
                    statement,
                    positions,
                }) => (statement.as_str(), Cow::Owned(columns(rows, positions))),
            };
            let mut writer = transaction.copy_in(statement)?;
            writer
                .write_all(rows.as_bytes())
                .map_err(|source| Error::Command {
                    command: statement.to_owned(),
                    source,
                })?;
            writer.finish()?;
        }
        transaction.commit()?;
        self.batches += 1;
        if self.batches.is_power_of_two() {
            client.batch_execute("ANALYZE")?;
        }
        Ok(())
    }
}

/// The columns at `positions` of `COPY` text, whose values hold no bare tab.
fn columns(rows: &str, positions: &[usize]) -> String {
    let mut kept = String::with_capacity(rows.len());
    for line in rows.lines() {
        let values: Vec<&str> = line.split('\t').collect();
        for (index, &position) in positions.iter().enumerate() {
            if index > 0 {
                kept.push('\t');
            }
            kept.push_str(values[position]);
        }
        kept.push('\n');
    }
    kept
}

fn record(client: &mut Client, personas: &[Persona], anchors: &[Anchor]) -> Result<(), Error> {
    let mut transaction = client.transaction()?;
    transaction.batch_execute("DELETE FROM perf.personas; DELETE FROM perf.anchors")?;
    for persona in personas {
        let settings: serde_json::Map<String, serde_json::Value> = persona
            .settings
            .iter()
            .map(|(name, value)| (name.clone(), serde_json::Value::String(value.clone())))
            .collect();
        transaction.execute(
            "INSERT INTO perf.personas (name, settings) VALUES ($1, $2::text::jsonb)",
            &[
                &persona.name,
                &serde_json::Value::Object(settings).to_string(),
            ],
        )?;
    }
    for anchor in anchors {
        transaction.execute(
            "INSERT INTO perf.anchors (persona, name, reachable, unreachable) VALUES ($1, $2, $3, $4)",
            &[&anchor.persona, &anchor.name, &anchor.reachable, &anchor.unreachable],
        )?;
    }
    transaction.commit()?;
    Ok(())
}

/// The personas recorded in a loaded database, with every request setting
/// the schema reads present, empty when the persona leaves it unset.
///
/// # Errors
///
/// Returns the error reading `perf.personas`.
pub fn personas(client: &mut Client) -> Result<Vec<Persona>, Error> {
    const SETTINGS: [&str; 8] = [
        "app.user_id",
        "app.installation_namespace_id",
        "app.installation_id",
        "app.link_ids",
        "app.verified_email",
        "app.app_namespace_id",
        "app.app_id",
        "app.bot_list",
    ];
    let mut personas = Vec::new();
    for row in client.query(
        "SELECT name, settings::text FROM perf.personas ORDER BY name",
        &[],
    )? {
        let name: String = row.get(0);
        let recorded: serde_json::Map<String, serde_json::Value> =
            serde_json::from_str(row.get(1))?;
        let mut settings: Vec<(String, String)> = SETTINGS
            .iter()
            .map(|setting| {
                let value = recorded
                    .get(*setting)
                    .and_then(serde_json::Value::as_str)
                    .unwrap_or_default();
                ((*setting).to_owned(), value.to_owned())
            })
            .collect();
        settings.push(("perf.persona".to_owned(), name.clone()));
        personas.push(Persona { name, settings });
    }
    Ok(personas)
}

/// The anchors recorded in a loaded database.
///
/// # Errors
///
/// Returns the error reading `perf.anchors`.
pub fn anchors(client: &mut Client) -> Result<Vec<Anchor>, Error> {
    Ok(client
        .query(
            "SELECT persona, name, reachable, unreachable FROM perf.anchors",
            &[],
        )?
        .iter()
        .map(|row| Anchor {
            persona: row.get(0),
            name: row.get(1),
            reachable: row.get(2),
            unreachable: row.get(3),
        })
        .collect())
}

/// `name` as a quoted SQL identifier.
#[must_use]
pub fn quote(name: &str) -> String {
    format!("\"{}\"", name.replace('"', "\"\""))
}

/// `value` as a quoted SQL string literal.
#[must_use]
pub fn literal(value: &str) -> String {
    format!("'{}'", value.replace('\'', "''"))
}
