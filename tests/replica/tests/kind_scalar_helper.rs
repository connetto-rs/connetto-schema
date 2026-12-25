use connetto_schema_replica::with_database;
use pg2sqlite::{
    postgres::Server,
    prelude::{Pg2Sqlite, Pg2SqliteOptions, SessionVariableMapping, UuidRepresentation},
};
use sql_traits::structs::{Deployment, SessionSetting, SettingValue};
use sqlparser::ast::DataType;

/// A private set helper reads the caller through a scalar helper taking the
/// caller kind it was handed.
#[test]
fn caller_read_through_kind_scalar_helper() {
    let arms = [
        (
            "direct gate",
            "(SELECT private.caller_id()) IS NOT NULL",
            "true",
        ),
        (
            "kind helper gate",
            "(SELECT private.user_id(caller_kind)) IS NOT NULL",
            "true",
        ),
        (
            "direct comparison",
            "true",
            "scope.owner_id = (SELECT private.caller_id())",
        ),
        (
            "kind helper comparison",
            "true",
            "scope.owner_id = (SELECT private.user_id(caller_kind))",
        ),
    ];
    let mut refusals = Vec::new();
    for (name, gate, comparison) in arms {
        let source = format!(
            "CREATE ROLE schema_reader NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE helper_owner NOLOGIN BYPASSRLS;
GRANT authenticated TO schema_reader WITH INHERIT FALSE, SET TRUE;
CREATE TABLE scopes (id INTEGER PRIMARY KEY, owner_id UUID, public BOOLEAN NOT NULL);
CREATE TABLE documents (id INTEGER PRIMARY KEY REFERENCES scopes(id));
ALTER TABLE documents ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON scopes, documents TO authenticated;
GRANT SELECT ON scopes TO helper_owner;
CREATE SCHEMA private;
GRANT USAGE ON SCHEMA private TO helper_owner;
CREATE FUNCTION private.caller_id() RETURNS UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT NULLIF(current_setting('app.user_id', true), '')::uuid
$$;
CREATE FUNCTION private.user_id(caller_kind TEXT) RETURNS UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT CASE WHEN caller_kind IN ('authenticated', 'delegated') THEN private.caller_id() END
$$;
CREATE FUNCTION private.allowed_scopes(caller_kind TEXT) RETURNS TABLE (id INTEGER)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT scope.id FROM public.scopes scope
  WHERE caller_kind = 'authenticated' AND {gate} AND {comparison}
$$;
ALTER FUNCTION private.caller_id() OWNER TO helper_owner;
ALTER FUNCTION private.user_id(TEXT) OWNER TO helper_owner;
ALTER FUNCTION private.allowed_scopes(TEXT) OWNER TO helper_owner;
REVOKE EXECUTE ON FUNCTION private.allowed_scopes(TEXT) FROM PUBLIC;
CREATE FUNCTION allowed_scopes() RETURNS TABLE (id INTEGER)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM private.allowed_scopes(current_setting('role'))
$$;
ALTER FUNCTION allowed_scopes() OWNER TO helper_owner;
CREATE POLICY documents_read ON documents FOR SELECT TO authenticated
  USING (id IN (SELECT * FROM allowed_scopes()));
"
        );
        let caller = SessionSetting::value("app.user_id", SettingValue::Caller(DataType::Uuid))
            .expect("caller setting")
            .may_be_unset();
        let deployment = Deployment::new("schema_reader", ["authenticated"], [caller])
            .expect("declared caller kind");
        let options = Pg2SqliteOptions::default()
            .with_rls_audit_table_name("rls_violations")
            .with_rls_exemption_function("replica_rls_exempt")
            .with_uuid_representation(UuidRepresentation::Blob)
            .with_session_variable(SessionVariableMapping::new("app.user_id", "app_user_id"))
            .with_deployment(deployment)
            .with_runtime_role_function("replica_acting_role");
        let batch = Pg2Sqlite::default()
            .sql(&source)
            .expect("helper source parses");
        let outcome = with_database(|database| {
            let mut connection = database.connect().expect("the database accepts");
            batch
                .on_server(&mut Server::new(&mut connection, ["public", "private"]))
                .translate_with_report(&options)
        })
        .expect("a cluster comes free");
        match outcome {
            Ok(_) => println!("{name}: translates"),
            Err(refusal) => {
                println!("{name}: {refusal:?}");
                refusals.push(name);
            }
        }
    }
    assert!(refusals.is_empty(), "refused: {refusals:?}");
}
