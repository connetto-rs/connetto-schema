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

CREATE FUNCTION pg_temp.write_state(target UUID, target_kind authz.resource_kind, target_row UUID, written BYTEA, target_column TEXT DEFAULT 'body', contained TIMESTAMPTZ DEFAULT NULL)
RETURNS VOID LANGUAGE sql AS $$
  INSERT INTO co_edited_states (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id,
    table_schema, table_name, column_name, row_namespace_id, row_id, state, live_updated_at, updated_at)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), target, target_kind, pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001',
    'public', 'notes', target_column, pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), target_row, written, contained, 'infinity')
$$;
GRANT EXECUTE ON FUNCTION pg_temp.write_state(UUID, authz.resource_kind, UUID, BYTEA, TEXT, TIMESTAMPTZ) TO authenticated;
\set ownable '50000000-0000-7000-8000-000000000001'
\set fork '60000000-0000-7000-8000-000000000001'
\set row 'd0000000-0000-7000-8000-000000000001'
\set other 'd0000000-0000-7000-8000-000000000002'

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT lives_ok(format('SELECT pg_temp.write_state(%L, %L, %L, ''\x01'')', :'ownable', 'ownable', :'row'), 'a writer stores the state of a text');
SELECT is((SELECT updated_at FROM co_edited_states), now(), 'the database replaces the version a client sends');
SELECT throws_ok(format('SELECT pg_temp.write_state(%L, %L, %L, ''\x02'')', :'ownable', 'ownable', :'row'), '23505', NULL, 'a field has one state');
SELECT lives_ok(format('SELECT pg_temp.write_state(%L, %L, %L, ''\x03'', ''body'', now())', :'fork', 'fork', :'row'), 'the creator of a fork stores the state of its copy of the text');
SELECT throws_ok(format('SELECT pg_temp.write_state(%L, %L, %L, ''\x01'', ''title'')', :'ownable', 'ownable', :'other'), '23503', NULL, 'a state cannot name a column that is not co-edited');
SELECT throws_ok(format('SELECT pg_temp.write_state(%L, %L, %L, ''\x'')', :'ownable', 'ownable', :'other'), '23514', NULL, 'a state is not empty');
SELECT throws_ok(format('SELECT pg_temp.write_state(%L, %L, %L, decode(repeat(''00'', 1048577), ''hex''))', :'ownable', 'ownable', :'other'), '23514', NULL, 'a state holds one MiB at most');
SELECT throws_ok(format('SELECT pg_temp.write_state(%L, %L, %L, ''\x01'', ''body'', now())', :'ownable', 'ownable', :'other'), '23514', NULL, 'the state of an ownable contains no other live state');
SELECT throws_ok(format('SELECT pg_temp.write_state(%L, %L, %L, ''\x01'')', :'ownable', 'fork', :'other'), '23503', NULL, 'a state names the kind of its resource');
UPDATE co_edited_states SET state = '\x04', updated_at = '-infinity' WHERE resource_id = :'ownable';
SELECT is((SELECT (state, updated_at) FROM co_edited_states WHERE resource_id = :'ownable'), ('\x04'::BYTEA, now()),
  'the database replaces the version of a changed state');
SELECT throws_ok('DELETE FROM co_edited_states', '42501', NULL, 'a writer cannot delete a state');
SELECT throws_ok('UPDATE co_edited_states SET row_id = uuidv7()', '42501', NULL, 'a state stays on its field');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT isnt_empty($$UPDATE co_edited_states SET state = '\x05' WHERE resource_id = '50000000-0000-7000-8000-000000000001' RETURNING 1$$, 'another writer changes the state');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000003');
SET ROLE authenticated;
SELECT is_empty('SELECT 1 FROM co_edited_states', 'a reader sees no state');
SELECT throws_ok(format('SELECT pg_temp.write_state(%L, %L, %L, ''\x01'')', :'ownable', 'ownable', :'other'), '42501', NULL, 'a reader stores no state');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000004');
SET ROLE authenticated;
SELECT is_empty('SELECT 1 FROM co_edited_states', 'a user of another organization sees no state');

-- A proposal's state is written by the database alone.
RESET ROLE;
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind)
  SELECT namespace_id, '60000000-0000-7000-8000-000000000003', 'submission', organization_namespace_id, organization_id, namespace_id, id, kind
  FROM resources WHERE id = :'fork';
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind)
  SELECT namespace_id, '60000000-0000-7000-8000-000000000002', 'proposal', organization_namespace_id, organization_id, namespace_id, id, kind
  FROM resources WHERE id = '60000000-0000-7000-8000-000000000003';
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT pg_temp.write_state(%L, %L, %L, ''\x01'')', '60000000-0000-7000-8000-000000000002', 'proposal', :'row'), '42501', NULL, 'the author of a fork does not write the state of its proposal');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000001';
SELECT throws_ok(format('SELECT pg_temp.write_state(%L, %L, %L, ''\x01'')', :'ownable', 'ownable', :'other'), '55000', 'the texts of an archived resource cannot be edited', 'an archived ownable takes no state');
SELECT throws_ok($$UPDATE co_edited_states SET state = '\x06' WHERE resource_id = '50000000-0000-7000-8000-000000000001'$$, '55000',
  'the texts of an archived resource cannot be edited', 'the state of a text of an archived ownable does not change');

RESET ROLE;
DELETE FROM resources WHERE id = :'ownable';
SELECT is_empty('SELECT 1 FROM co_edited_states', 'deleting an ownable deletes the states of its texts and of its forks');

SET CONSTRAINTS ALL IMMEDIATE;
SELECT * FROM finish();
ROLLBACK;
