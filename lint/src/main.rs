//! Runs `SQLippy` over the connetto-schema core, alone and with the connetto
//! layer, and fails on any finding the library configuration does not excuse.

use std::process::ExitCode;

use connetto_schema_lint::{
    constrainer, deployment, layer_constrainer, layer_deployment,
    sqlippy::prelude::{Constrainer, DefaultConstrainer, Deployment, ParserDB},
    sqlparser::dialect::PostgreSqlDialect,
};
use connetto_schema_source::{bootstrap, layer_bootstrap, layer_slices, slices};

/// Prints the findings over `cluster` and `slices`, returning how many there are.
fn lint(
    name: &str,
    cluster: &str,
    slices: &str,
    deployment: fn(&ParserDB) -> Deployment,
    constrainer: fn(Deployment) -> DefaultConstrainer<ParserDB>,
) -> usize {
    let cluster_database =
        ParserDB::parse(&PostgreSqlDialect {}, cluster).expect("cluster bootstrap parses");
    let schema = cluster.to_owned()
        + &connetto_schema_lint::reader_bootstrap()
        + slices
        + &connetto_schema_lint::reader_revokes();
    let database = ParserDB::parse(&PostgreSqlDialect {}, &schema).expect("schema parses");
    let findings = constrainer(deployment(&cluster_database)).diagnostics(&database);
    for finding in &findings {
        println!("{name}: {finding}");
    }
    if findings.is_empty() {
        println!("SQLippy reports nothing on the {name}");
    } else {
        println!("{} SQLippy findings on the {name}", findings.len());
    }
    findings.len()
}

fn main() -> ExitCode {
    let bootstrap = bootstrap().expect("cluster bootstrap");
    let core = slices().expect("schema slices");
    let findings = lint("core", &bootstrap, &core, deployment, constrainer)
        + lint(
            "core with the connetto layer",
            &(bootstrap.clone() + &layer_bootstrap().expect("layer bootstrap")),
            &(core.clone() + &layer_slices().expect("layer slices")),
            layer_deployment,
            layer_constrainer,
        );
    if findings == 0 {
        ExitCode::SUCCESS
    } else {
        ExitCode::FAILURE
    }
}
