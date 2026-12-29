\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(12);
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
RESET ROLE;
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name)
SELECT namespace_id, id, namespace_id, id, 'write cap app' FROM organizations;
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
SELECT namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
SELECT namespace_id, '90000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
SELECT namespace_id, '90000000-0000-7000-8000-000000000002', namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role)
SELECT namespace_id, id, organization_namespace_id, organization_id, 'organization', 'admin' FROM app_installations;
INSERT INTO grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role)
SELECT organization_namespace_id, organization_id, 'organization', organization_namespace_id, organization_id, namespace_id, id, 'installation', 'admin' FROM app_installations;
SET CONSTRAINTS ALL IMMEDIATE;
CREATE FUNCTION pg_temp.affected_rows(statement TEXT) RETURNS BIGINT LANGUAGE plpgsql AS $$
DECLARE
  affected_count BIGINT;
BEGIN
  EXECUTE statement;
  GET DIAGNOSTICS affected_count = ROW_COUNT;
  RETURN affected_count;
END
$$;
GRANT EXECUTE ON FUNCTION pg_temp.affected_rows(TEXT) TO bot_installation;
SELECT set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.app_id', '20000000-0000-7000-8000-000000000001', true);
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.installation_id', '90000000-0000-7000-8000-000000000001', true);
SELECT set_config('app.bot_list', 'resources:read,users:read,app_installations:read,installation_blocks:insert,installation_blocks:update,installation_blocks:delete', true);
INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id)
SELECT '10000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id FROM app_installations;
SAVEPOINT blind_insert;
SET ROLE delegated;
SELECT lives_ok($query$INSERT INTO installation_blocks (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000002')$query$,
  'write-only delegated caller can insert');
SELECT is((SELECT count(*) FROM installation_blocks), 0::BIGINT, 'write-only delegated caller reads no row');
ROLLBACK TO SAVEPOINT blind_insert;
SET ROLE bot_installation;
SAVEPOINT blind_insert;
SELECT lives_ok($query$INSERT INTO installation_blocks (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000002')$query$,
  'write-only bot can insert');
SELECT is((SELECT count(*) FROM installation_blocks), 0::BIGINT, 'write-only bot reads no row');
ROLLBACK TO SAVEPOINT blind_insert;
SELECT throws_ok($query$INSERT INTO installation_blocks (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000002') RETURNING installation_id$query$,
  '42501', NULL, 'write-only bot cannot insert with a returned row');
SELECT set_config('app.bot_list', 'resources:read,users:read,app_installations:read,installation_blocks:read,installation_blocks:insert,installation_blocks:update,installation_blocks:delete', true);
SELECT lives_ok($query$INSERT INTO installation_blocks (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000002')$query$,
  'read and write bot can insert');
SELECT set_config('app.bot_list', 'resources:read,users:read,installation_blocks:insert,installation_blocks:update,installation_blocks:delete', true);
SAVEPOINT blind_update;
SELECT is(pg_temp.affected_rows($query$UPDATE installation_blocks SET expires_at = '2099-01-01'::timestamptz$query$), 0::BIGINT,
  'write-only bot cannot update without a filter');
ROLLBACK TO SAVEPOINT blind_update;
SELECT set_config('app.bot_list', 'resources:read,users:read,app_installations:read,installation_blocks:read,installation_blocks:insert,installation_blocks:update,installation_blocks:delete', true);
SELECT is(pg_temp.affected_rows($query$UPDATE installation_blocks SET expires_at = '2099-01-01'::timestamptz$query$), 1::BIGINT,
  'read and write bot can update');
SELECT set_config('app.bot_list', 'resources:read,users:read,installation_blocks:insert,installation_blocks:update,installation_blocks:delete', true);
SAVEPOINT blind_delete;
SELECT is(pg_temp.affected_rows('DELETE FROM installation_blocks'), 0::BIGINT, 'write-only bot cannot delete without a filter');
ROLLBACK TO SAVEPOINT blind_delete;
SELECT set_config('app.bot_list', 'resources:read,users:read,app_installations:read,installation_blocks:read,installation_blocks:insert,installation_blocks:update,installation_blocks:delete', true);
SELECT is(pg_temp.affected_rows('DELETE FROM installation_blocks'), 1::BIGINT, 'read and write bot can delete');
RESET ROLE;
SELECT is_empty($query$
  SELECT tablename, policyname FROM pg_policies
  WHERE schemaname = 'public' AND policyname = tablename || '_bot_' || lower(cmd)
    AND cmd IN ('UPDATE', 'DELETE')
    AND (coalesce(qual, with_check) NOT LIKE '%list_allows(''' || tablename || '''::text, ''read''::authz.list_verb)%'
      OR (with_check IS NOT NULL AND with_check NOT LIKE '%list_allows(''' || tablename || '''::text, ''read''::authz.list_verb)%'))
$query$, 'every bot update and delete cap requires its table read entry');
SELECT is_empty($query$
  SELECT tablename, policyname FROM pg_policies
  WHERE schemaname = 'public' AND policyname = tablename || '_bot_insert'
    AND (with_check NOT LIKE '%list_allows(''' || tablename || '''::text, ''insert''::authz.list_verb)%' OR with_check LIKE '%''read''%')
$query$, 'every bot insert cap requires its table insert entry alone');
SELECT * FROM finish();
ROLLBACK;
