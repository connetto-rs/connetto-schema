use sql_traits::prelude::ParserDB;
use sqlparser::dialect::PostgreSqlDialect;
use synql::prelude::SynQL;

#[test]
fn constant_scope_foreign_key_generates() {
    let source = "CREATE TABLE device_enrolments (id BYTEA PRIMARY KEY, unrestricted BOOLEAN NOT NULL DEFAULT false, UNIQUE (id, unrestricted)); CREATE TABLE device_enrolment_scopes (enrolment_id BYTEA NOT NULL, table_name TEXT NOT NULL, verb TEXT NOT NULL, enrolment_unrestricted BOOLEAN NOT NULL GENERATED ALWAYS AS (false) STORED, PRIMARY KEY (enrolment_id, table_name, verb), FOREIGN KEY (enrolment_id, enrolment_unrestricted) REFERENCES device_enrolments(id, unrestricted) ON DELETE CASCADE ON UPDATE RESTRICT);";
    let database = ParserDB::parse::<PostgreSqlDialect>(source).expect("source parses");
    let target =
        std::path::PathBuf::from(std::env::var_os("CARGO_TARGET_DIR").expect("worktree target"))
            .join(format!("device-scope-{}", std::process::id()));
    let generator: SynQL<ParserDB> = SynQL::new(&database, &target)
        .name("device-scope")
        .sql(source)
        .license("MIT")
        .clear_existing()
        .generate_workspace_toml()
        .single_crate()
        .into();
    generator
        .generate()
        .expect("constant scope foreign key generates");
}
