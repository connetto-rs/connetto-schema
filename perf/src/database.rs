//! Connections and the databases a run loads, through the `postgres` driver
//! since every statement is known only at run time.

use std::{
    fmt::Write as _,
    io::Write as _,
    sync::Arc,
    time::{Duration, Instant},
};

use parking_lot::Mutex;
use postgres::{Client, Config, NoTls};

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

    /// The name of the comparator database.
    #[must_use]
    pub fn comparator(&self) -> String {
        format!("{}_comparator", self.prefix)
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

    /// Runs `measure` in a disposable physical copy of `template`.
    ///
    /// # Errors
    ///
    /// Returns an error creating, measuring or removing the copy.
    pub fn isolated<T>(
        &self,
        template: &str,
        measure: impl FnOnce(Connection) -> Result<T, Error>,
    ) -> Result<T, Error> {
        let mut database =
            self.measurement_copy(template, format!("{}_measurement", self.prefix))?;
        let measured = measure(self.connect(database.name())?);
        database.remove()?;
        measured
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
            write(&mut connection.client, &generator, pass, extension)?;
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

/// Loads `pass` with the audit triggers off, records its personas and
/// anchors, and freezes and analyzes the database.
fn write(
    client: &mut Client,
    generator: &Generator,
    pass: Pass,
    extension: &dyn Extension,
) -> Result<(), Error> {
    let triggers: Vec<(String, String)> = client
        .query(
            "SELECT trigger.tgrelid::regclass::text, quote_ident(trigger.tgname)
             FROM pg_trigger trigger JOIN pg_proc function ON function.oid = trigger.tgfoid
             WHERE function.proname IN ('record_audit_event', 'record_resource_update_audit_events', 'record_platform_audit_event') AND NOT trigger.tgisinternal",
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
    let (personas, anchors) = progress::timed(
        format_args!("generated and loaded the {} data", pass.name()),
        || generator.write(pass, extension, &mut |batch| copy(client, &batch)),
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
    client.batch_execute(&toggle("ENABLE"))?;
    record(client, &personas, &anchors)?;
    progress::timed(
        format_args!("froze and analyzed the {} data", pass.name()),
        || client.batch_execute("VACUUM (FREEZE, ANALYZE)"),
    )?;
    disable_maintenance(client)?;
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

fn copy(client: &mut Client, batch: &Batch) -> Result<(), Error> {
    let mut transaction = client.transaction()?;
    for (statement, rows, _) in batch.copies() {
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
    Ok(())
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
