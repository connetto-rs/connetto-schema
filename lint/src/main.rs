//! Runs `SQLippy` over the connetto-schema core, alone and with the connetto
//! layer, each applied on a leased `PostgreSQL` 18 cluster and read back
//! through `pg_diesel`, and fails on any finding the library configuration
//! does not excuse.

use std::{num::NonZeroUsize, process::ExitCode};

use connetto_schema_lint::{
    SCHEMAS, constrainer, deployment, layer_constrainer, layer_deployment,
    pg_diesel::{
        PgDieselDatabase,
        test_support::{ClusterSource, Pool, TestDbError},
    },
    reader_bootstrap, reader_revokes,
    sqlippy::prelude::{Constrainer, DefaultConstrainer},
};
use connetto_schema_source::{bootstrap, layer_bootstrap, layer_slices, slices};

/// Prints the findings `constrainer` reports on `database`, returning how
/// many there are.
fn report(
    name: &str,
    database: &PgDieselDatabase,
    constrainer: &DefaultConstrainer<PgDieselDatabase>,
) -> usize {
    let findings = constrainer.diagnostics(database);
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

fn main() -> Result<ExitCode, TestDbError> {
    let pool = Pool::new(
        ClusterSource::from_env(),
        std::env::temp_dir(),
        NonZeroUsize::MIN,
    );
    let lease = pool.lease()?;
    let cluster = lease.create_database()?;
    cluster.apply(&(bootstrap().expect("cluster bootstrap") + &reader_bootstrap()))?;
    let core = lease.create_database()?;
    core.apply(&(slices().expect("schema slices") + &reader_revokes()))?;
    let core_findings = report(
        "core",
        &core.read(SCHEMAS)?,
        &constrainer(deployment(&cluster.read(SCHEMAS)?)),
    );
    cluster.apply(&layer_bootstrap().expect("layer bootstrap"))?;
    let layer = lease.create_database_from(&core)?;
    layer.apply(&layer_slices().expect("layer slices"))?;
    let layer_findings = report(
        "core with the connetto layer",
        &layer.read(SCHEMAS)?,
        &layer_constrainer(layer_deployment(&cluster.read(SCHEMAS)?)),
    );
    lease.close()?;
    Ok(if core_findings + layer_findings == 0 {
        ExitCode::SUCCESS
    } else {
        ExitCode::FAILURE
    })
}
