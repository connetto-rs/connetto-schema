use connetto_schema_replica::with_database;
use pg2sqlite::{
    postgres::Server,
    prelude::{Pg2Sqlite, Pg2SqliteOptions},
};
use sql_traits::structs::Deployment;

/// The selected caller kind survives an owner-rights helper.
#[test]
fn role_setting_in_owner_rights_helper() {
    for reading in ["current_setting('role')", "current_setting('role', true)"] {
        let source = format!(
            "CREATE ROLE schema_reader NOLOGIN;\n\
             CREATE ROLE authenticated NOLOGIN;\n\
             CREATE ROLE helper_owner NOLOGIN BYPASSRLS;\n\
             GRANT authenticated TO schema_reader WITH INHERIT FALSE, SET TRUE;\n\
             CREATE TABLE documents (id INTEGER PRIMARY KEY);\n\
             ALTER TABLE documents ENABLE ROW LEVEL SECURITY;\n\
             GRANT SELECT ON documents TO authenticated;\n\
             CREATE FUNCTION caller_kind() RETURNS TEXT LANGUAGE sql STABLE SECURITY DEFINER\n\
             SET search_path = pg_catalog, pg_temp AS $$ SELECT {reading} $$;\n\
             ALTER FUNCTION caller_kind() OWNER TO helper_owner;\n\
             CREATE POLICY documents_read ON documents FOR SELECT TO authenticated\n\
             USING ((SELECT caller_kind()) = 'authenticated');"
        );
        let requests =
            Deployment::new("schema_reader", ["authenticated"], []).expect("declared caller kind");
        let options = Pg2SqliteOptions::default()
            .with_rls_audit_table_name("rls_violations")
            .with_rls_exemption_function("replica_rls_exempt")
            .with_deployment(requests)
            .with_runtime_role_function("replica_acting_role");
        let batch = Pg2Sqlite::default()
            .sql(&source)
            .expect("role setting source parses");
        with_database(|database| {
            let mut connection = database.connect().expect("the database accepts");
            batch
                .on_server(&mut Server::new(&mut connection, ["public"]))
                .translate_with_report(&options)
        })
        .expect("a cluster comes free")
        .expect("role setting resolves to the selected kind");
    }
}
