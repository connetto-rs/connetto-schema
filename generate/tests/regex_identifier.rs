use sql_traits::prelude::ParserDB;
use sqlparser::dialect::PostgreSqlDialect;
use synql::prelude::SynQL;

#[test]
fn bounded_identifier_regex_check_generates() {
    let source = "CREATE TABLE entries (id INTEGER PRIMARY KEY, table_name TEXT NOT NULL CHECK ((table_name ~ '^[a-z_][a-z0-9_]*$') AND length(table_name) <= 63));";
    let database = ParserDB::parse::<PostgreSqlDialect>(source).expect("source parses");
    let target =
        std::path::PathBuf::from(std::env::var_os("CARGO_TARGET_DIR").expect("scratch target"))
            .join(format!("regex-identifier-{}", std::process::id()));
    let generator: SynQL<ParserDB> = SynQL::new(&database, &target)
        .name("regex-identifier")
        .sql(source)
        .license("MIT")
        .clear_existing()
        .generate_workspace_toml()
        .single_crate()
        .into();
    generator.generate().expect("identifier regex generates");
}
