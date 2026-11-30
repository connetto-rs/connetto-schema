//! Connections and the databases a run loads, through the `postgres` driver
//! since every statement is known only at run time.

use std::{fmt::Write as _, io::Write as _, sync::Arc};

use parking_lot::Mutex;
use postgres::{Client, Config, NoTls};

use crate::{
    error::Error,
    generate::{Anchor, Audiences, Extension, Generator, Pass, Persona, copy::Batch},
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
        let mut postgres = self.connect("postgres")?;
        postgres.client.batch_execute(&format!(
            "DROP DATABASE IF EXISTS {} WITH (FORCE)",
            quote(database)
        ))?;
        postgres.client.batch_execute(&format!(
            "CREATE DATABASE {} TEMPLATE {}",
            quote(database),
            quote(template)
        ))?;
        Ok(())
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
        self.create(&base, &self.template)?;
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
        let audiences = audiences(&mut connection.client)?;
        let generator = Generator::new(seed, sizes, audiences)?;
        drop(connection);
        for pass in Pass::ALL {
            let database = self.database(pass);
            if pass != Pass::Base {
                self.create(&database, &base)?;
            }
            let mut connection = self.connect(&database)?;
            write(&mut connection.client, &generator, pass, extension)?;
        }
        Ok(())
    }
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
             WHERE function.proname IN ('record_audit_event', 'record_platform_audit_event') AND NOT trigger.tgisinternal",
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
    let (personas, anchors) =
        generator.write(pass, extension, &mut |batch| copy(client, &batch))?;
    client.batch_execute(&toggle("ENABLE"))?;
    record(client, &personas, &anchors)?;
    client.batch_execute("VACUUM (FREEZE, ANALYZE)")?;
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
    const SETTINGS: [&str; 6] = [
        "app.user_id",
        "app.installation_namespace_id",
        "app.installation_id",
        "app.link_ids",
        "app.original_actor_id",
        "app.verified_email",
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
