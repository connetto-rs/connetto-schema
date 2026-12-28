use connetto_schema_lint::{READABLE_ROWS, SETS_WITHIN};
use connetto_schema_replica::{SELECTION, with_database};
use diesel::{RunQueryDsl, connection::SimpleConnection, dsl::sql, sql_types::Bool};

const MIXED_GRANTS: &str = r"
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
CREATE TEMP TABLE mixed_grants (organization UUID, folder UUID, organization_role authz.role, by_audience BOOLEAN, folder_role authz.role);
INSERT INTO mixed_grants VALUES
  ('20000000-0000-7000-8000-000000000001', '40000000-0000-7000-8000-000000000001', 'reader', false, 'writer'),
  ('20000000-0000-7000-8000-000000000002', '40000000-0000-7000-8000-000000000002', 'writer', false, 'admin'),
  ('20000000-0000-7000-8000-000000000003', '40000000-0000-7000-8000-000000000003', 'reader', true, 'reader'),
  ('20000000-0000-7000-8000-000000000004', '40000000-0000-7000-8000-000000000004', 'writer', true, 'writer');
GRANT SELECT ON mixed_grants TO authenticated;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of(authz.caller_id()), organization) FROM mixed_grants;
SELECT pg_temp.create_child_resource(folder, 'folder', pg_temp.namespace_of(authz.caller_id()), organization) FROM mixed_grants;
RESET ROLE;
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
  SELECT resource.namespace_id, resource.id, resource.kind, resource.organization_namespace_id, resource.organization_id,
    '10000000-0000-7000-8000-000000000002', CASE resource.kind WHEN 'folder' THEN mixed.folder_role ELSE mixed.organization_role END
  FROM mixed_grants mixed JOIN resources resource ON resource.id = mixed.folder
    OR (resource.id = mixed.organization AND NOT mixed.by_audience);
INSERT INTO grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id,
    grantee_namespace_id, grantee_id, grantee_kind, role)
  SELECT resource.namespace_id, resource.id, resource.kind, resource.organization_namespace_id, resource.organization_id,
    everyone.namespace_id, everyone.id, everyone.kind, mixed.organization_role
  FROM mixed_grants mixed JOIN resources resource ON resource.id = mixed.organization AND mixed.by_audience
  JOIN grantees everyone ON everyone.kind = 'everyone';
";

/// Every declared pair and readable row holds for a caller whose grants on a folder and on its organization differ in role or in audience.
#[test]
fn declarations_hold_under_mixed_grants() {
    let fixture = std::fs::read_to_string(connetto_schema_source::root().join("tests/fixture.sql"))
        .expect("fixture reads");
    let broken = with_database(|database| {
        database.apply(&SELECTION.source()).expect("source applies");
        let mut connection = database.connect().expect("the database accepts");
        connection
            .batch_execute("SET search_path = public")
            .and_then(|()| connection.batch_execute(&fixture))
            .and_then(|()| connection.batch_execute(MIXED_GRANTS))
            .expect("grants apply");
        // A definer function owned by the superuser reads past row-level security while the caller's role stays set.
        for (index, (table, condition)) in READABLE_ROWS.iter().enumerate() {
            connection
                .batch_execute(&format!(
                    "CREATE FUNCTION pg_temp.declared_{index}() RETURNS TABLE (namespace_id UUID, id UUID) \
                     LANGUAGE sql STABLE SECURITY DEFINER AS $$ SELECT namespace_id, id FROM public.{table} WHERE {condition} $$; \
                     GRANT EXECUTE ON FUNCTION pg_temp.declared_{index}() TO authenticated"
                ))
                .expect("the condition compiles");
        }
        connection
            .batch_execute(
                "SELECT pg_temp.act('10000000-0000-7000-8000-000000000002'); SET ROLE authenticated",
            )
            .expect("the caller acts");
        let mut holds = |query: &str| {
            sql::<Bool>(query)
                .get_result::<bool>(&mut connection)
                .expect("the sets read")
        };
        let mut broken = Vec::new();
        for (narrower, wider) in SETS_WITHIN {
            if !holds(&format!(
                "SELECT NOT EXISTS (SELECT * FROM {narrower} EXCEPT SELECT * FROM {wider})"
            )) {
                broken.push(format!("{narrower} is not within {wider}"));
            }
        }
        for (index, (table, condition)) in READABLE_ROWS.iter().enumerate() {
            let declared = format!("SELECT * FROM pg_temp.declared_{index}()");
            assert!(
                holds(&format!("SELECT EXISTS ({declared})")),
                "no row of {table} meets {condition}"
            );
            if !holds(&format!(
                "SELECT NOT EXISTS ({declared} EXCEPT SELECT namespace_id, id FROM {table})"
            )) {
                broken.push(format!("{table} hides rows meeting {condition}"));
            }
        }
        broken
    })
    .expect("a cluster comes free");
    assert!(broken.is_empty(), "{}", broken.join("\n"));
}
