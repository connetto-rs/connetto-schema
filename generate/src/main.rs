//! Writes the `connetto-schema` crate of the connetto-schema tables, the core
//! and the connetto layer, into `crates/`, replacing whatever the directory
//! held.
//!
//! The crate holds every table and enum type, with the models behind its
//! default `models` feature, the `DESCRIPTION` of the schema SQL that a
//! downstream schema generates its own tables on top of, and the `CORE_SQL`
//! of the core alone, which synql has no notion of and this binary adds to
//! the crate synql writes.
//!
//! The crate is committed as this binary writes it. CI reruns this binary and
//! fails when `crates/` differs from the commit.

use connetto_schema_source::{root, schema, schema_with_layer};
use sql_traits::prelude::ParserDB;
use sqlparser::dialect::PostgreSqlDialect;
use synql::prelude::SynQL;

fn main() {
    let sql = schema_with_layer().expect("schema source");
    let database = ParserDB::parse::<PostgreSqlDialect>(&sql).expect("schema parses");
    let crates = root().join("crates");
    let synql: SynQL<ParserDB> = SynQL::new(&database, &crates)
        .name("connetto-schema")
        .sql(&sql)
        .license("MIT")
        .repository("https://github.com/connetto-rs/connetto-schema")
        .clear_existing()
        .generate_workspace_toml()
        .generate_rustfmt()
        .single_crate()
        .into();
    synql.generate().expect("synql generates the crates");

    let crate_path = crates.join("connetto-schema");
    std::fs::write(crate_path.join("core.sql"), schema().expect("core source"))
        .expect("core.sql written");
    let lib_path = crate_path.join("src/lib.rs");
    let lib = std::fs::read_to_string(&lib_path).expect("lib.rs generated");
    let description = "pub const DESCRIPTION: &str = include_str!(\"../synql.toml\");\n";
    assert!(
        lib.contains(description),
        "synql writes the DESCRIPTION constant"
    );
    let lib = lib.replacen(
        description,
        &format!("{description}pub const CORE_SQL: &str = include_str!(\"../core.sql\");\n"),
        1,
    );
    std::fs::write(lib_path, lib).expect("lib.rs written");
}
