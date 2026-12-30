//! Writes the synql crates of the connetto-schema tables into `crates/`,
//! replacing whatever the directory held.
//!
//! `connetto-schema` holds the core and `connetto-schema-sync` the
//! connetto layer, generated on top of the core. Each holds its tables and
//! enum types, with the models behind its default `models` feature, the
//! `DESCRIPTION` a downstream schema generates its own tables on top of,
//! and the `SQL` it applies on top of its base. `connetto-schema-sync`
//! also holds the `PUBLISHED_TABLES` of the connetto layer's publication,
//! which synql has no notion of, so this binary adds it to the crate synql
//! writes.
//!
//! Both are read through `pg_diesel` from a `PostgreSQL` 18 cluster leased
//! from `pg_diesel`'s test support, the core from a database holding the
//! core and the layer from a copy of it with the layer applied on top.
//! `PG_DIESEL_TESTDB_BIN` and `PG_DIESEL_TESTDB_IMAGE` select another
//! cluster.
//!
//! The crates are committed as this binary writes them. CI reruns this
//! binary and fails when `crates/` differs from the commit.

use std::num::NonZeroUsize;

use connetto_schema_source::{layer_bootstrap, layer_install, layer_slices, root, schema};
use pg_diesel::{
    PgDieselDatabase,
    test_support::{ClusterSource, Pool, TestDbError},
};
use synql::prelude::{BaseWorkspace, SynQL};

const REPOSITORY: &str = "https://github.com/connetto-rs/connetto-schema";

const SCHEMAS: [&str; 4] = ["public", "authz", "authz_private", "authz_write"];

fn main() -> Result<(), TestDbError> {
    let crates = root().join("crates");
    let core = schema().expect("core source");
    let layer = layer_bootstrap().expect("layer roles") + &layer_slices().expect("layer slices");

    let pool = Pool::new(
        ClusterSource::from_env(),
        std::env::temp_dir(),
        NonZeroUsize::MIN,
    );
    let lease = pool.lease()?;
    let core_cluster_database = lease.create_database()?;
    core_cluster_database.apply(&core)?;
    let core_database = core_cluster_database.read(SCHEMAS)?;
    let layer_cluster_database = lease.create_database_from(&core_cluster_database)?;
    layer_cluster_database.apply(&layer)?;
    let server_database = layer_cluster_database.read(SCHEMAS)?;
    lease.close()?;

    let synql: SynQL<PgDieselDatabase> = SynQL::new(&core_database, &crates)
        .name("connetto-schema")
        .sql(&core)
        .license("MIT")
        .repository(REPOSITORY)
        .clear_existing()
        .generate_workspace_toml()
        .generate_rustfmt()
        .single_crate()
        .into();
    synql.generate().expect("synql generates the core crate");

    let description = std::fs::read_to_string(crates.join("connetto-schema/synql.toml"))
        .expect("core description");
    let base = BaseWorkspace::from_description(&description, &[&core])
        .expect("core description parses")
        .path(".");
    let synql: SynQL<PgDieselDatabase> = SynQL::new(&server_database, &crates)
        .name("connetto-schema-sync")
        .sql(&layer)
        .base(base)
        .license("MIT")
        .repository(REPOSITORY)
        .extend_workspace_toml()
        .single_crate()
        .into();
    synql.generate().expect("synql generates the server crate");

    let lib_path = crates.join("connetto-schema-sync/src/lib.rs");
    let lib = std::fs::read_to_string(&lib_path).expect("lib.rs generated");
    let sql_constant = "pub const SQL: &str = include_str!(\"../synql.sql\");\n";
    assert!(lib.contains(sql_constant), "synql writes the SQL constant");
    let install = layer_install().expect("layer install source");
    let mut published = String::new();
    for table in published_tables(&install) {
        published.push_str("    \"");
        published.push_str(table);
        published.push_str("\",\n");
    }
    let lib = lib.replacen(
        sql_constant,
        &format!("{sql_constant}pub const PUBLISHED_TABLES: &[&str] = &[\n{published}];\n"),
        1,
    );
    std::fs::write(lib_path, lib).expect("lib.rs written");
    Ok(())
}

/// The tables listed by the `CREATE PUBLICATION` statement in `install`, in its order.
///
/// # Panics
///
/// Panics if `install` creates no publication over a table list, or if a
/// listed table is not a schema-qualified name.
fn published_tables(install: &str) -> Vec<&str> {
    let (_, statement) = install
        .split_once("CREATE PUBLICATION ")
        .expect("install.sql creates the publication");
    let (_, list) = statement
        .split_once(" FOR TABLE")
        .expect("the publication lists its tables");
    let (list, _) = list
        .split_once(';')
        .expect("the publication statement ends");
    let tables: Vec<&str> = list.split(',').map(str::trim).collect();
    let identifier = |name: &str| {
        !name.is_empty()
            && name
                .bytes()
                .all(|byte| byte.is_ascii_lowercase() || byte.is_ascii_digit() || byte == b'_')
    };
    for table in &tables {
        assert!(
            table
                .split_once('.')
                .is_some_and(|(schema, name)| identifier(schema) && identifier(name)),
            "{table} is not a schema-qualified table name"
        );
    }
    tables
}

#[cfg(test)]
mod tests {
    use super::published_tables;

    #[test]
    fn publication_tables_keep_their_order_across_lines() {
        let install = "ALTER TABLE public.b REPLICA IDENTITY FULL;\nCREATE PUBLICATION :\"publication\" FOR TABLE\n  public.b, public.a,\n  public.c;\nSELECT 1;\n";
        assert_eq!(
            published_tables(install),
            ["public.b", "public.a", "public.c"]
        );
    }

    #[test]
    #[should_panic(expected = "schema-qualified")]
    fn unqualified_table_is_refused() {
        published_tables("CREATE PUBLICATION p FOR TABLE public.a, b;");
    }
}
