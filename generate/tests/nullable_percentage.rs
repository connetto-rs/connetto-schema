use sql_traits::prelude::ParserDB;
use sqlparser::dialect::PostgreSqlDialect;
use synql::prelude::SynQL;

#[test]
fn nullable_percentage_check_generates() {
    let source = "CREATE TABLE consents (id INTEGER PRIMARY KEY, allowance_percent INTEGER CHECK (allowance_percent BETWEEN 0 AND 100));";
    let database = ParserDB::parse::<PostgreSqlDialect>(source).expect("source parses");
    let target =
        std::path::PathBuf::from(std::env::var_os("CARGO_TARGET_DIR").expect("scratch target"))
            .join(format!("nullable-percentage-{}", std::process::id()));
    let generator: SynQL<ParserDB> = SynQL::new(&database, &target)
        .name("nullable-percentage")
        .sql(source)
        .license("MIT")
        .clear_existing()
        .generate_workspace_toml()
        .single_crate()
        .into();
    generator.generate().expect("nullable percentage generates");
}
