//! Runs `SQLippy` over the connetto-schema slices and fails on any finding the
//! library configuration does not excuse.

use std::process::ExitCode;

use connetto_schema_lint::{
    constrainer, deployment,
    sqlippy::prelude::{Constrainer, ParserDB},
    sqlparser::dialect::PostgreSqlDialect,
};
use connetto_schema_source::{bootstrap, slices};

fn main() -> ExitCode {
    let bootstrap = bootstrap().expect("cluster bootstrap");
    let cluster =
        ParserDB::parse::<PostgreSqlDialect>(&bootstrap).expect("cluster bootstrap parses");
    let schema = bootstrap
        + &connetto_schema_lint::reader_bootstrap()
        + &slices().expect("schema slices")
        + &connetto_schema_lint::reader_revokes();
    let database = ParserDB::parse::<PostgreSqlDialect>(&schema).expect("schema parses");
    let findings = constrainer(deployment(&cluster)).diagnostics(&database);
    for finding in &findings {
        println!("{finding}");
    }
    if findings.is_empty() {
        println!("SQLippy reports nothing");
        ExitCode::SUCCESS
    } else {
        println!("{} SQLippy findings", findings.len());
        ExitCode::FAILURE
    }
}
