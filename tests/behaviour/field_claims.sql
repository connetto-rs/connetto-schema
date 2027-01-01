\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT no_plan();

-- User 1 founds the organization, user 2 writes and user 3 reads its project, user 4 founds another organization.
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000003', '10000000-0000-7000-8000-000000000004');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000004');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000004'), '20000000-0000-7000-8000-000000000004');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002'), pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000003');
SELECT pg_temp.create_child_resource('40000000-0000-7000-8000-000000000001', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_ownable('50000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_ownable('50000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001');
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'writer'),
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000003', 'reader');
RESET ROLE;
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '70000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'editor');
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
  SELECT namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
  SELECT namespace_id, '80000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role)
  SELECT namespace_id, id, organization_namespace_id, organization_id, kinds.kind, kinds.max_role
  FROM app_installations CROSS JOIN (VALUES ('organization'::authz.resource_kind, 'reader'::authz.role), ('project', 'writer'), ('ownable', 'writer')) kinds (kind, max_role);
INSERT INTO grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role)
  SELECT namespace_id, '40000000-0000-7000-8000-000000000001', 'project', organization_namespace_id, organization_id, namespace_id, id, 'installation', 'writer'
  FROM app_installations;
INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id)
  SELECT '10000000-0000-7000-8000-000000000002', namespace_id, id, organization_namespace_id, organization_id FROM app_installations;
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '60000000-0000-7000-8000-000000000001', 'fork', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000002');
SET CONSTRAINTS ALL IMMEDIATE;
-- An application table with one co-edited column. Its rows are checked by the trigger the generator writes.
INSERT INTO claimable_tables (table_schema, table_name, namespace_column, id_column) VALUES ('public', 'notes', 'owner_namespace_id', 'owner_id');
INSERT INTO co_edited_columns (table_schema, table_name, column_name) VALUES ('public', 'notes', 'body');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT lives_ok($query$
  INSERT INTO field_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, table_schema, table_name, column_name, row_namespace_id, row_id)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000002', NULL, NULL, 'public', 'notes', 'body', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'd0000000-0000-7000-8000-000000000001')
$query$, 'a writer claims a field');
SELECT is((SELECT expires_at - started_at FROM field_claims WHERE id = 'b0000000-0000-7000-8000-000000000001'), interval '60 seconds', 'the database sets a lease of 60 seconds');
SELECT lives_ok($query$
  INSERT INTO field_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, table_schema, table_name, column_name, row_namespace_id, row_id, started_at, expires_at)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000009', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000002', 'ownable', '10000000-0000-7000-8000-000000000002', 'public', 'notes', 'body', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'd0000000-0000-7000-8000-000000000009', 'infinity', 'infinity')
$query$, 'a client may send the times of a claim');
SELECT is((SELECT (started_at, expires_at) FROM field_claims WHERE id = 'b0000000-0000-7000-8000-000000000009'), (now(), now() + interval '60 seconds'), 'the database replaces the times a client sends');
DELETE FROM field_claims WHERE id = 'b0000000-0000-7000-8000-000000000009';
SELECT lives_ok($query$
  INSERT INTO field_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, table_schema, table_name, column_name, row_namespace_id, row_id)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000002', NULL, NULL, 'public', 'notes', 'body', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'd0000000-0000-7000-8000-000000000002')
$query$, 'a writer claims the same column of another row');
SELECT lives_ok($query$
  INSERT INTO field_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, table_schema, table_name, column_name, row_namespace_id, row_id)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000003', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '60000000-0000-7000-8000-000000000001', 'fork', '10000000-0000-7000-8000-000000000002', NULL, NULL, 'public', 'notes', 'body', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'd0000000-0000-7000-8000-000000000001')
$query$, 'the creator of a fork claims a field of it');
SELECT throws_ok($query$
  INSERT INTO field_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, table_schema, table_name, column_name, row_namespace_id, row_id)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000004', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000002', NULL, NULL, 'public', 'notes', 'body', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'd0000000-0000-7000-8000-000000000001')
$query$, '23505', NULL, 'an editor holds one claim on a field');
SELECT throws_ok($query$
  INSERT INTO field_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, table_schema, table_name, column_name, row_namespace_id, row_id)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000004', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000001', NULL, NULL, 'public', 'notes', 'body', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'd0000000-0000-7000-8000-000000000003')
$query$, '42501', NULL, 'a writer cannot claim as another user');
SELECT throws_ok($query$
  INSERT INTO field_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, table_schema, table_name, column_name, row_namespace_id, row_id)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000004', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', 'public', 'notes', 'body', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'd0000000-0000-7000-8000-000000000003')
$query$, '42501', NULL, 'a user cannot claim as an installation');
SELECT throws_ok($query$
  INSERT INTO field_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, table_schema, table_name, column_name, row_namespace_id, row_id)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000004', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000002', NULL, NULL, 'public', 'notes', 'title', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'd0000000-0000-7000-8000-000000000003')
$query$, '23503', NULL, 'a claim cannot name a column that is not co-edited');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT lives_ok($query$
  INSERT INTO field_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, table_schema, table_name, column_name, row_namespace_id, row_id)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000005', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000001', NULL, NULL, 'public', 'notes', 'body', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'd0000000-0000-7000-8000-000000000001')
$query$, 'another editor claims the same field');
SELECT is((SELECT count(*) FROM field_claims WHERE resource_id = '50000000-0000-7000-8000-000000000001' AND row_id = 'd0000000-0000-7000-8000-000000000001'), 2::BIGINT, 'editors see each other on a field');
SELECT is_empty($query$DELETE FROM field_claims WHERE id = 'b0000000-0000-7000-8000-000000000001' RETURNING 1$query$, 'an admin cannot release the claim of another');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000003');
SET ROLE authenticated;
SELECT throws_ok($query$
  INSERT INTO field_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, table_schema, table_name, column_name, row_namespace_id, row_id)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000006', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000003', NULL, NULL, 'public', 'notes', 'body', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'd0000000-0000-7000-8000-000000000001')
$query$, '42501', NULL, 'a reader cannot claim a field');
SELECT is((SELECT count(*) FROM field_claims), 3::BIGINT, 'a reader of a project sees the claims on its ownables and none on a fork');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000004');
SET ROLE authenticated;
SELECT is_empty('SELECT 1 FROM field_claims', 'a user of another organization sees no claim');

RESET ROLE;
SET session_replication_role = replica;
UPDATE field_claims SET expires_at = now() - interval '1 second' WHERE id IN ('b0000000-0000-7000-8000-000000000001', 'b0000000-0000-7000-8000-000000000005');
SET session_replication_role = origin;

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT is_empty($query$UPDATE field_claims SET expires_at = now() WHERE id = 'b0000000-0000-7000-8000-000000000001' RETURNING 1$query$, 'an expired claim cannot be refreshed');
SELECT lives_ok($query$
  INSERT INTO field_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, table_schema, table_name, column_name, row_namespace_id, row_id)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000007', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000002', NULL, NULL, 'public', 'notes', 'body', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'd0000000-0000-7000-8000-000000000001')
$query$, 'an editor claims a field again after the lease expired');
RESET ROLE;
SELECT is_empty($query$SELECT 1 FROM field_claims WHERE id IN ('b0000000-0000-7000-8000-000000000001', 'b0000000-0000-7000-8000-000000000005')$query$, 'a new claim deletes the expired ones on its resource');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000001';
SELECT throws_ok($query$
  INSERT INTO field_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, table_schema, table_name, column_name, row_namespace_id, row_id)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000008', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000001', NULL, NULL, 'public', 'notes', 'body', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'd0000000-0000-7000-8000-000000000001')
$query$, '55000', 'an archived resource cannot be claimed', 'a field of an archived ownable cannot be claimed');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT throws_ok($query$UPDATE field_claims SET expires_at = now() WHERE id = 'b0000000-0000-7000-8000-000000000007'$query$, '55000', 'an archived resource cannot be claimed', 'a claim on a field of an ownable archived since cannot be refreshed');
SELECT isnt_empty($query$DELETE FROM field_claims WHERE id = 'b0000000-0000-7000-8000-000000000007' RETURNING 1$query$, 'a claim on a field of an ownable archived since can be released');

RESET ROLE;
DELETE FROM resources WHERE id = '50000000-0000-7000-8000-000000000001';
SELECT is_empty('SELECT 1 FROM field_claims', 'deleting an ownable deletes the claims on its fields and on those of its forks');

SET CONSTRAINTS ALL IMMEDIATE;
SELECT * FROM finish();
ROLLBACK;
