use connetto_schema_replica::with_database;
use pg2sqlite::{
    postgres::Server,
    prelude::{Pg2Sqlite, Pg2SqliteOptions},
};
use sql_traits::structs::Deployment;

#[test]
fn selected_role_flows_through_set_returning_wrapper() {
    let source = r"
CREATE ROLE schema_reader NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE helper_owner NOLOGIN BYPASSRLS;
GRANT authenticated TO schema_reader WITH INHERIT FALSE, SET TRUE;
CREATE TABLE scopes (id INTEGER PRIMARY KEY);
CREATE TABLE documents (id INTEGER PRIMARY KEY REFERENCES scopes(id));
ALTER TABLE documents ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON scopes, documents TO authenticated;
GRANT SELECT ON scopes TO helper_owner;
CREATE SCHEMA private;
GRANT USAGE ON SCHEMA private TO helper_owner;
CREATE FUNCTION private.allowed_scopes(caller_kind TEXT) RETURNS TABLE (id INTEGER)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT scope.id FROM public.scopes scope WHERE caller_kind = 'authenticated'
$$;
ALTER FUNCTION private.allowed_scopes(TEXT) OWNER TO helper_owner;
REVOKE EXECUTE ON FUNCTION private.allowed_scopes(TEXT) FROM PUBLIC;
CREATE FUNCTION allowed_scopes() RETURNS TABLE (id INTEGER)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM private.allowed_scopes(current_setting('role'))
$$;
ALTER FUNCTION allowed_scopes() OWNER TO helper_owner;
CREATE POLICY documents_read ON documents FOR SELECT TO authenticated
  USING (id IN (SELECT * FROM allowed_scopes()));
";
    let deployment =
        Deployment::new("schema_reader", ["authenticated"], []).expect("declared caller kind");
    let options = Pg2SqliteOptions::default()
        .with_rls_audit_table_name("rls_violations")
        .with_rls_exemption_function("replica_rls_exempt")
        .with_deployment(deployment)
        .with_runtime_role_function("replica_acting_role");
    let batch = Pg2Sqlite::default()
        .sql(source)
        .expect("wrapper source parses");
    with_database(|database| {
        let mut connection = database.connect().expect("the database accepts");
        batch
            .on_server(&mut Server::new(&mut connection, ["public", "private"]))
            .translate_with_report(&options)
    })
    .expect("a cluster comes free")
    .expect("selected role flows through set wrapper");
}
