\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT no_plan();
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name)
SELECT namespace_id, '80000000-0000-7000-8000-000000000001', namespace_id, id, 'scope' FROM organizations;
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
SELECT namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
SELECT namespace_id, '90000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO installation_permissions
SELECT namespace_id, id, organization_namespace_id, organization_id, 'organization', 'admin' FROM app_installations;
INSERT INTO installation_permissions
SELECT namespace_id, id, organization_namespace_id, organization_id, 'folder', 'admin' FROM app_installations;
INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id)
SELECT '10000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id FROM app_installations;
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind)
SELECT namespace_id, '40000000-0000-7000-8000-000000000001', 'folder', namespace_id, id, namespace_id, id, 'organization' FROM organizations;
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind)
SELECT namespace_id, '40000000-0000-7000-8000-000000000002', 'folder', namespace_id, id, namespace_id, id, 'organization' FROM organizations;
SELECT set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.app_id', '80000000-0000-7000-8000-000000000001', true);
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.installation_id', '90000000-0000-7000-8000-000000000001', true);
SELECT set_config('app.bot_list', 'resources:read,resources:update', true);
SET ROLE delegated;
SELECT lives_ok($statement$UPDATE resources SET parent_id = '40000000-0000-7000-8000-000000000002' WHERE id = '40000000-0000-7000-8000-000000000001'$statement$, 'a delegated agent moves a folder');
RESET ROLE;
SELECT is((SELECT parent_id FROM resources WHERE id = '40000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000002'::UUID, 'the delegated move updates the parent');
SELECT set_config('app.bot_list', 'resources:read', true);
SET ROLE delegated;
SELECT is_empty($query$UPDATE resources SET parent_id = '20000000-0000-7000-8000-000000000001' WHERE id = '40000000-0000-7000-8000-000000000001' RETURNING id$query$, 'a list without resources:update moves nothing');
RESET ROLE;
SELECT set_config('app.bot_list', 'resources:update', true);
SET ROLE delegated;
SELECT is_empty($query$UPDATE resources SET parent_id = '20000000-0000-7000-8000-000000000001' WHERE id = '40000000-0000-7000-8000-000000000001' RETURNING id$query$, 'a list without resources:read moves nothing');
RESET ROLE;
SELECT set_config('app.bot_list', 'resources:read,resources:update', true);
UPDATE agent_consents SET expires_at = now();
SET ROLE delegated;
SELECT is_empty($query$UPDATE resources SET parent_id = '20000000-0000-7000-8000-000000000001' WHERE id = '40000000-0000-7000-8000-000000000001' RETURNING id$query$, 'an expired consent moves nothing');
RESET ROLE;
UPDATE agent_consents SET expires_at = NULL;
DELETE FROM agent_consents;
SET ROLE delegated;
SELECT is_empty($query$UPDATE resources SET parent_id = '20000000-0000-7000-8000-000000000001' WHERE id = '40000000-0000-7000-8000-000000000001' RETURNING id$query$, 'a missing consent moves nothing');
RESET ROLE;
INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id)
SELECT '10000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id FROM app_installations;
INSERT INTO app_blocks SELECT namespace_id, id, NULL FROM apps;
SET ROLE delegated;
SELECT is_empty($query$UPDATE resources SET parent_id = '20000000-0000-7000-8000-000000000001' WHERE id = '40000000-0000-7000-8000-000000000001' RETURNING id$query$, 'a blocked app moves nothing');
RESET ROLE;
DELETE FROM app_blocks;
UPDATE installation_permissions SET max_role = 'reader' WHERE kind = 'organization';
SET ROLE delegated;
SELECT throws_ok($statement$UPDATE resources SET parent_id = '20000000-0000-7000-8000-000000000001' WHERE id = '40000000-0000-7000-8000-000000000001'$statement$, '42501', NULL, 'an installation capped below admin on the destination kind cannot move a folder there');
RESET ROLE;
UPDATE installation_permissions SET max_role = 'admin' WHERE kind = 'organization';
UPDATE installation_permissions SET max_role = 'writer' WHERE kind = 'folder';
SET ROLE delegated;
SELECT is_empty($query$UPDATE resources SET parent_id = '20000000-0000-7000-8000-000000000001' WHERE id = '40000000-0000-7000-8000-000000000001' RETURNING id$query$, 'an installation capped below admin on folders moves none');
RESET ROLE;
UPDATE installation_permissions SET max_role = 'admin' WHERE kind = 'folder';
SELECT is((SELECT parent_id FROM resources WHERE id = '40000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000002'::UUID, 'the refused moves keep the parent');
INSERT INTO grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role)
SELECT organization_namespace_id, organization_id, 'organization', organization_namespace_id, organization_id, namespace_id, id, 'installation', 'admin' FROM app_installations;
SELECT set_config('app.user_id', '90000000-0000-7000-8000-000000000001', true);
SET ROLE bot_installation;
SELECT lives_ok($statement$UPDATE resources SET parent_id = '20000000-0000-7000-8000-000000000001' WHERE id = '40000000-0000-7000-8000-000000000001'$statement$, 'an installation moves a folder through its own grant');
RESET ROLE;
SELECT is((SELECT parent_id FROM resources WHERE id = '40000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001'::UUID, 'the installation move updates the parent');
SELECT set_config('app.bot_list', 'resources:read', true);
SET ROLE bot_installation;
SELECT is_empty($query$UPDATE resources SET parent_id = '40000000-0000-7000-8000-000000000002' WHERE id = '40000000-0000-7000-8000-000000000001' RETURNING id$query$, 'an installation whose list lacks resources:update moves nothing');
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
SELECT * FROM finish();
ROLLBACK;
