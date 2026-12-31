//! Errors of the check itself, as opposed to the findings it reports.

use std::{io, path::PathBuf};

/// What a query file gets wrong.
#[derive(Debug, PartialEq, Eq, thiserror::Error)]
pub enum QueryFileError {
    #[error("unknown class {0}")]
    UnknownClass(String),
    #[error("a limit is a whole number of milliseconds such as `250 ms`, not `{0}`")]
    Limit(String),
    #[error("no statement")]
    NoStatement,
    #[error("no `-- persona:` line")]
    NoPersona,
    #[error("no `-- class:` line")]
    NoClass,
    #[error("unclosed placeholder")]
    UnclosedPlaceholder,
}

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
    #[error("reading the known query {path}")]
    QueryFile {
        path: PathBuf,
        #[source]
        source: QueryFileError,
    },
    #[error("no helper schema named {0}")]
    MissingSchema(String),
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
