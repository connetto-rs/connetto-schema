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
    #[error(transparent)]
    Sql(#[from] sqlparser::parser::ParserError),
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
    #[error("{statement} answered {first} once and {later} later")]
    UnstableAnswer {
        statement: String,
        first: String,
        later: String,
    },
}
