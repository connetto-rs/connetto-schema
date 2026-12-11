//! Writes the synql crates of the connetto-schema tables into `crates/`,
//! replacing whatever the directory held.
//!
//! `crates/core` holds the `connetto-schema` crate of the core tables and
//! enum types, and `crates/layer` the `connetto-schema-layer` crate of the
//! connetto layer, generated on top of the core and depending on its crate.
//! Each carries its models behind its default `models` feature and the
//! `DESCRIPTION` of its SQL that a downstream schema generates its own
//! tables on top of.
//!
//! The crates are committed as synql writes them. CI reruns this binary and
//! fails when `crates/` differs from the commit.

use std::{path::Path, str::FromStr};

use connetto_schema_source::{layer_bootstrap, layer_slices, root, schema};
use sql_traits::prelude::ParserDB;
use sqlparser::dialect::PostgreSqlDialect;
use synql::prelude::{BaseWorkspace, SynQL};

fn main() {
    let crates = root().join("crates");
    if crates.exists() {
        std::fs::remove_dir_all(&crates).expect("crates/ removed");
    }

    let core_sql = schema().expect("core source");
    let core_path = crates.join("core");
    generate(&core_sql, &core_sql, "connetto-schema", &core_path, None);

    let layer_sql =
        layer_bootstrap().expect("layer roles") + &layer_slices().expect("layer source");
    let core_description = std::fs::read_to_string(core_path.join("connetto-schema/synql.toml"))
        .expect("core description written");
    let core = BaseWorkspace::from_str(&core_description)
        .expect("core description parses")
        .path("../core");
    generate(
        &(core_sql + &layer_sql),
        &layer_sql,
        "connetto-schema-layer",
        &crates.join("layer"),
        Some(core),
    );
}

/// Writes the single-crate workspace `name` into `path`, whose tables are
/// those of `schema` that `base` does not hold and whose description
/// records `sql`, the part of `schema` applied on top of `base`.
fn generate(schema: &str, sql: &str, name: &str, path: &Path, base: Option<BaseWorkspace>) {
    let database = ParserDB::parse::<PostgreSqlDialect>(schema).expect("schema parses");
    let mut builder = SynQL::new(&database, path)
        .name(name)
        .sql(sql)
        .license("MIT")
        .repository("https://github.com/connetto-rs/connetto-schema")
        .generate_workspace_toml()
        .generate_rustfmt()
        .single_crate();
    if let Some(base) = base {
        builder = builder.base(base);
    }
    let synql: SynQL<ParserDB> = builder.into();
    synql.generate().expect("synql generates the crate");
}
