//! Writes the `connetto-schema` crate of the connetto-schema tables, the core
//! and the connetto layer, into `crates/`, replacing whatever the directory
//! held.
//!
//! The crate holds every table and enum type, with the models behind its
//! default `models` feature, the `DESCRIPTION` of the schema SQL that a
//! downstream schema generates its own tables on top of, the `CORE_SQL` of
//! the core alone, and the `PUBLISHED_TABLES` of the connetto layer's
//! publication. synql has no notion of the last two, so this binary adds them
//! to the crate synql writes.
//!
//! The crate is committed as this binary writes it. CI reruns this binary and
//! fails when `crates/` differs from the commit.

use connetto_schema_source::{layer_install, root, schema, schema_with_layer};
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
    let install = layer_install().expect("layer install source");
    let mut published = String::new();
    for table in published_tables(&install) {
        published.push_str("    \"");
        published.push_str(table);
        published.push_str("\",\n");
    }
    let lib = lib.replacen(
        description,
        &format!(
            "{description}pub const CORE_SQL: &str = include_str!(\"../core.sql\");\npub const PUBLISHED_TABLES: &[&str] = &[\n{published}];\n"
        ),
        1,
    );
    std::fs::write(lib_path, lib).expect("lib.rs written");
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
