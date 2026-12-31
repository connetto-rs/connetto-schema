//! Runs the performance check on connetto-schema alone.

use std::{path::PathBuf, process::ExitCode};

use connetto_schema_perf::{cli, generate::Core};

fn main() -> ExitCode {
    let queries = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("queries");
    cli::main(&Core, &[queries])
}
