//! The `OpenFGA` side of a run. The model is translated from the live catalog
//! of a pass's database under connetto-schema's confidence A configuration,
//! and the tuples that database states load into a store of its own.

use std::{
    collections::{BTreeMap, BTreeSet},
    time::Instant,
};

use connetto_schema_lint::{
    requests,
    translation::{registry, translator},
};
use diesel::{Connection as _, PgConnection};
use openfga_client::{
    client::{
        CreateStoreRequest, OpenFgaClient, OpenFgaServiceClient, RelationshipCondition, TupleKey,
    },
    tonic::transport::Channel,
};
use pg_diesel::{PgDieselDatabase, database::PgDieselDatabaseBuilder};
use postgres::Client;
use rls2fga::{
    generator::tuple_generator::{TupleCondition, TupleRow},
    translator::Outputs,
    types::Record,
};
use serde::Serialize;
use tokio::{runtime::Runtime, task::JoinSet};

use crate::{
    database::{Server, literal},
    error::Error,
    generate::Pass,
};

/// The schemas holding the tables, policies and helpers the model is
/// translated from.
const SCHEMAS: [&str; 3] = ["public", "authz", "authz_write"];

/// The tuples one write carries, `OpenFGA`'s default `max-tuples-per-write`.
const TUPLES_PER_WRITE: usize = 100;

/// The writes in flight at once while a store loads.
const WRITES_IN_FLIGHT: usize = 16;

/// The model `rls2fga` translates from the live catalog of `database` on the
/// server `url` names, which carries no database of its own.
///
/// # Errors
///
/// Returns the error connecting, reading the catalog or planning the model,
/// and [`Error::Untranslated`] when the translation answers other than
/// `PostgreSQL` does anywhere.
fn translate(url: &str, database: &str) -> Result<Outputs, Error> {
    let mut connection =
        PgConnection::establish(&format!("{}/{database}", url.trim_end_matches('/')))?;
    let catalog: PgDieselDatabase = PgDieselDatabaseBuilder::default()
        .connection(&mut connection)
        .catalog(database)
        .schemas(SCHEMAS)
        .try_into()?;
    translator(requests(), registry(&catalog))
        .translate(&catalog)?
        .outputs()
        .map_err(|refused| Error::Untranslated {
            database: database.to_owned(),
            notes: refused.notes().iter().map(ToString::to_string).collect(),
        })
}

/// A running `OpenFGA` and the runtime its client is driven on.
pub struct Service {
    runtime: Runtime,
    client: OpenFgaServiceClient<Channel>,
}

/// A store holding one pass's model and tuples.
pub struct Store {
    pub client: OpenFgaClient<Channel>,
    /// The translation the model and tuples come from.
    pub outputs: Outputs,
    pub load: Load,
}

/// What loading one store cost and what it holds.
#[derive(Clone, Debug, Default, Serialize)]
pub struct Load {
    /// The pass whose database the store mirrors.
    pub pass: String,
    /// Milliseconds reading the catalog and translating it.
    pub translation_ms: f64,
    /// Milliseconds writing the authorization model.
    pub installation_ms: f64,
    /// Milliseconds running the tuple queries and decoding their rows.
    pub extraction_ms: f64,
    /// Milliseconds writing every tuple.
    pub upload_ms: f64,
    /// The rows the tuple queries returned, duplicates included.
    pub rows: usize,
    /// The distinct tuples written, by object type and relation.
    pub tuples: BTreeMap<String, usize>,
    /// The distinct tuples carrying a condition.
    pub conditional: usize,
}

impl Service {
    /// Connects to the gRPC endpoint `url`.
    ///
    /// # Errors
    ///
    /// Returns the error starting the runtime or connecting.
    pub fn connect(url: &str) -> Result<Self, Error> {
        let runtime = tokio::runtime::Builder::new_multi_thread()
            .enable_all()
            .build()
            .map_err(Error::Runtime)?;
        let client = runtime
            .block_on(OpenFgaServiceClient::connect(url.to_owned()))
            .map_err(|source| Error::OpenfgaConnect(Box::new(source)))?;
        Ok(Self { runtime, client })
    }

    /// Translates the database of `pass` on `server`, creates a store named
    /// after that database, writes the model, and loads the tuples the
    /// database states.
    ///
    /// # Errors
    ///
    /// Returns the first error translating, creating the store, writing the
    /// model, extracting a tuple or writing tuples.
    pub fn load(&self, server: &Server, pass: Pass) -> Result<Store, Error> {
        let database = server.database(pass);
        let started = Instant::now();
        let outputs = translate(&server.url, &database)?;
        let translation_ms = milliseconds(started);
        let mut service = self.client.clone();
        let store = self
            .runtime
            .block_on(service.create_store(CreateStoreRequest {
                name: database.clone(),
            }))
            .map_err(|status| Error::Openfga(Box::new(status)))?
            .into_inner()
            .id;
        let started = Instant::now();
        let model = self
            .runtime
            .block_on(rls2fga::client::write_authorization_model(
                &mut service,
                &store,
                &outputs.json_model(),
            ))
            .map_err(|source| Error::WriteModel(Box::new(source)))?;
        let installation_ms = milliseconds(started);
        let started = Instant::now();
        let (rows, records) = extract(&outputs, &mut server.connect(&database)?.client)?;
        let extraction_ms = milliseconds(started);
        let mut load = Load {
            pass: pass.name().to_owned(),
            translation_ms,
            installation_ms,
            extraction_ms,
            rows,
            ..Load::default()
        };
        let mut tuples = Vec::with_capacity(records.len());
        for record in &records {
            let type_name = record
                .object
                .split_once(':')
                .map_or("", |(type_name, _)| type_name);
            *load
                .tuples
                .entry(format!("{type_name}#{}", record.relation.as_str()))
                .or_default() += 1;
            load.conditional += usize::from(record.context.is_some());
            tuples.push(tuple(record)?);
        }
        let client = service.into_client(&store, &model);
        let started = Instant::now();
        self.runtime.block_on(upload(&client, tuples))?;
        load.upload_ms = milliseconds(started);
        Ok(Store {
            client,
            outputs,
            load,
        })
    }
}

/// The rows every tuple query of `outputs` returns on `database`, and the
/// distinct records they spell, under the session settings the queries were
/// written for.
fn extract(outputs: &Outputs, database: &mut Client) -> Result<(usize, BTreeSet<Record>), Error> {
    let mut transaction = database.build_transaction().read_only(true).start()?;
    transaction.batch_execute(
        "SET LOCAL TIME ZONE 'UTC'; SET LOCAL DateStyle = 'ISO, MDY'; SET LOCAL bytea_output = 'hex'",
    )?;
    if let Some(locale) = outputs
        .tuple_queries()
        .iter()
        .find_map(|query| query.monetary_locale.as_deref())
    {
        transaction.batch_execute(&format!("SET LOCAL lc_monetary = {}", literal(locale)))?;
    }
    let mut rows = 0;
    let mut records = BTreeSet::new();
    for query in outputs
        .tuple_queries()
        .iter()
        .filter(|query| query.skipped.is_none())
    {
        let projection = if query.condition.is_some() {
            "object::text, relation::text, subject::text, condition::text, context::text"
        } else {
            "object::text, relation::text, subject::text"
        };
        let statement = format!(
            "SELECT {projection} FROM ({}) tuple",
            query.sql.trim().trim_end_matches(';')
        );
        for row in transaction.query(&statement, &[])? {
            rows += 1;
            let condition = query.condition.as_ref().map(|_| TupleCondition {
                name: row.get(3),
                context: row.get(4),
            });
            let tuple_row = TupleRow {
                object: row.get(0),
                relation: row.get(1),
                subject: row.get(2),
                condition,
            };
            let record =
                outputs
                    .record_from_tuple_row(tuple_row)
                    .map_err(|source| Error::TupleRow {
                        query: query.comment.clone(),
                        row: format!("{tuple_row:?}"),
                        reason: format!("{source:?}"),
                    })?;
            records.insert(record);
        }
    }
    transaction.commit()?;
    Ok((rows, records))
}

/// `record` as the tuple `OpenFGA` stores, its condition context unchanged.
fn tuple(record: &Record) -> Result<TupleKey, Error> {
    Ok(TupleKey {
        user: record.subject.clone(),
        relation: record.relation.as_str().to_owned(),
        object: record.object.clone(),
        condition: match &record.context {
            Some(context) => Some(RelationshipCondition {
                name: context.condition.as_str().to_owned(),
                context: Some(serde_json::from_value(serde_json::to_value(
                    &context.values,
                )?)?),
            }),
            None => None,
        },
    })
}

/// Writes `tuples` in batches of [`TUPLES_PER_WRITE`], with
/// [`WRITES_IN_FLIGHT`] batches in flight.
async fn upload(client: &OpenFgaClient<Channel>, tuples: Vec<TupleKey>) -> Result<(), Error> {
    let mut lanes: Vec<Vec<Vec<TupleKey>>> = vec![Vec::new(); WRITES_IN_FLIGHT];
    let mut remaining = tuples.into_iter();
    for lane in (0..WRITES_IN_FLIGHT).cycle() {
        let batch: Vec<TupleKey> = remaining.by_ref().take(TUPLES_PER_WRITE).collect();
        if batch.is_empty() {
            break;
        }
        lanes[lane].push(batch);
    }
    let mut writers = JoinSet::new();
    for lane in lanes {
        let client = client.clone();
        writers.spawn(async move {
            for batch in lane {
                client.write(batch, None).await?;
            }
            Ok::<(), openfga_client::error::Error>(())
        });
    }
    while let Some(written) = writers.join_next().await {
        written
            .map_err(Error::Join)?
            .map_err(|source| Error::Tuples(Box::new(source)))?;
    }
    Ok(())
}

/// Milliseconds since `started`.
fn milliseconds(started: Instant) -> f64 {
    started.elapsed().as_secs_f64() * 1000.0
}
