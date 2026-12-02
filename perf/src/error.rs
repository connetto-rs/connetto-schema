//! Errors of the check itself, as opposed to the findings it reports.

use std::{io, path::PathBuf};

#[derive(Debug, thiserror::Error)]
pub enum Error {
    #[error(transparent)]
    Postgres(#[from] postgres::Error),
    #[error("timed out waiting for backends of database {database} to exit")]
    BackendExitTimeout { database: String },
    #[error("reading or writing {path}")]
    File {
        path: PathBuf,
        #[source]
        source: io::Error,
    },
    #[error("running {command}")]
    Command {
        command: String,
        #[source]
        source: io::Error,
    },
    #[error(transparent)]
    Json(#[from] serde_json::Error),
    #[error(
        "the sizes need at least {needed} organizations for the persona layout, not {organizations}"
    )]
    TooFewOrganizations { needed: u32, organizations: u32 },
    #[error("the sizes need {field} of at least {minimum}")]
    TooSmall { field: &'static str, minimum: u64 },
    #[error("{path}: {message}")]
    QueryFile { path: PathBuf, message: String },
    #[error("persona {persona} has no anchor {anchor}")]
    MissingAnchor { persona: String, anchor: String },
    #[error("no persona named {0}")]
    MissingPersona(String),
    #[error("known query {name} failed in {database} with {sqlstate}: {message}")]
    QueryFailed {
        name: String,
        database: String,
        sqlstate: String,
        message: String,
    },
    #[error("{relation} has no primary key and no key a comparator can snapshot")]
    NoKey { relation: String },
    #[error(
        "policy {policy} on {relation} reads its own table, which a snapshot taken with its row security off would not see"
    )]
    SelfReference { policy: String, relation: String },
    #[error("argument {0}")]
    Argument(String),
    #[error("SQLsmith exited with {0}")]
    Smith(std::process::ExitStatus),
    #[error("connecting diesel to read the catalog")]
    CatalogConnect(#[from] diesel::ConnectionError),
    #[error("reading the catalog")]
    Catalog(#[from] pg_diesel::database::PgDatabaseBuildError),
    #[error("rls2fga cannot plan the model")]
    Planning(#[from] rls2fga::translator::PlanningError),
    #[error("rls2fga answers other than PostgreSQL on {database}: {}", notes.join("; "))]
    Untranslated {
        database: String,
        notes: Vec<String>,
    },
    #[error("starting the OpenFGA client runtime")]
    Runtime(#[source] io::Error),
    #[error("connecting to OpenFGA")]
    OpenfgaConnect(#[source] Box<openfga_client::tonic::transport::Error>),
    #[error("OpenFGA refused a request")]
    Openfga(#[source] Box<openfga_client::tonic::Status>),
    #[error("writing the authorization model")]
    WriteModel(#[source] Box<rls2fga::client::WriteModelError>),
    #[error("a row of the tuple query {query} spells no tuple, {reason}, {row}")]
    TupleRow {
        query: String,
        row: String,
        reason: String,
    },
    #[error("writing tuples")]
    Tuples(#[source] Box<openfga_client::error::Error>),
    #[error("{statement} answered {first} once and {later} later")]
    UnstableAnswer {
        statement: String,
        first: String,
        later: String,
    },
    #[error("an OpenFGA writer task failed")]
    Join(#[source] tokio::task::JoinError),
}
