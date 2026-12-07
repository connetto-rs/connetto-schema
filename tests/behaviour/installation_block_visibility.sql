\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT no_plan();
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '20000000-0000-7000-8000-000000000002');
RESET ROLE;
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name)
SELECT namespace_id, id, namespace_id, id, 'visibility app' FROM organizations;
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
SELECT namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
SELECT namespace_id, replace(id::text, '20000000-', '90000000-')::uuid, namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
SELECT namespace_id, '90000000-0000-7000-8000-000000000003', namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps WHERE organization_id = '20000000-0000-7000-8000-000000000001';
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role)
SELECT namespace_id, id, organization_namespace_id, organization_id, 'organization', 'admin' FROM app_installations;
INSERT INTO grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role)
SELECT organization_namespace_id, organization_id, 'organization', organization_namespace_id, organization_id, namespace_id, id, 'installation', 'admin' FROM app_installations;
INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id)
SELECT '10000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000001';
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SELECT set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.app_id', '20000000-0000-7000-8000-000000000001', true);
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.installation_id', '90000000-0000-7000-8000-000000000001', true);
SELECT set_config('app.bot_list', 'resources:read,app_installations:read,installation_blocks:read,installation_blocks:insert', true);
SET ROLE authenticated;
SELECT is((pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000003'::uuid) IN (SELECT * FROM authz.visible_installations()),
  EXISTS (SELECT FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000003'), 'authenticated lookup matches its readable installation');
SELECT is((pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '90000000-0000-7000-8000-000000000002'::uuid) IN (SELECT * FROM authz.visible_installations()),
  EXISTS (SELECT FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000002'), 'authenticated lookup matches its hidden installation');
RESET ROLE;
SET ROLE delegated;
SELECT ok((pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000003'::uuid) IN (SELECT * FROM authz.visible_installations()), 'delegated lookup admits the same installation inside reach');
SELECT ok(NOT ((pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '90000000-0000-7000-8000-000000000002'::uuid) IN (SELECT * FROM authz.visible_installations())), 'delegated lookup refuses the same installation outside reach');
SELECT ok(EXISTS (SELECT FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000003'), 'delegated reads an installation it may block');
SELECT ok(NOT EXISTS (SELECT FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000002'), 'delegated reads no installation of another organization');
SELECT lives_ok($query$INSERT INTO installation_blocks VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000003', NULL)$query$, 'delegated inserts a block within its admitted scope');
RESET ROLE;
DELETE FROM installation_blocks;
DELETE FROM installation_permissions WHERE installation_id = '90000000-0000-7000-8000-000000000001';
SET ROLE delegated;
SELECT ok(NOT ((pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000003'::uuid) IN (SELECT * FROM authz.visible_installations())), 'installation permission removal removes delegated lookup reach');
SELECT throws_ok($query$INSERT INTO installation_blocks VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000003', NULL)$query$, '42501', NULL, 'delegated cannot insert a block without installation permission');
RESET ROLE;
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role)
SELECT namespace_id, id, organization_namespace_id, organization_id, 'organization', 'admin' FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000001';
SELECT set_config('app.bot_list', 'resources:read,app_installations:read,installation_blocks:read', true);
SET ROLE delegated;
SELECT throws_ok($query$INSERT INTO installation_blocks VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000003', NULL)$query$, '42501', NULL, 'delegated cannot insert a block without its list verb');
RESET ROLE;
SELECT set_config('app.bot_list', 'app_installations:read,installation_blocks:read,installation_blocks:insert', true);
SET ROLE delegated;
SELECT ok(NOT ((pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000003'::uuid) IN (SELECT * FROM authz.visible_installations())), 'the resources read entry caps delegated lookup reach');
SELECT throws_ok($query$INSERT INTO installation_blocks VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000003', NULL)$query$, '42501', NULL, 'delegated cannot insert a block without resource reach');
RESET ROLE;
SELECT set_config('app.bot_list', 'resources:read,installation_blocks:read,installation_blocks:insert', true);
SET ROLE delegated;
SELECT ok(NOT EXISTS (SELECT FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000003'), 'the installation read entry caps delegated installation reads');
SELECT throws_ok($query$INSERT INTO installation_blocks VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000003', NULL)$query$, '42501', NULL, 'delegated cannot block an installation it cannot read');
RESET ROLE;
SELECT set_config('app.bot_list', 'resources:read,app_installations:read,installation_blocks:read,installation_blocks:insert', true);
SELECT set_config('app.user_id', '10000000-0000-7000-8000-000000000002', true);
SET ROLE bot_installation;
SELECT ok((pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000003'::uuid) IN (SELECT * FROM authz.visible_installations()), 'installation lookup uses its own principal despite a foreign user setting');
SELECT ok(NOT ((pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '90000000-0000-7000-8000-000000000002'::uuid) IN (SELECT * FROM authz.visible_installations())), 'a user setting cannot extend installation lookup reach');
SELECT ok(EXISTS (SELECT FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000003'), 'an installation reads the installations it may block');
RESET ROLE;
SELECT set_config('app.user_id', '', true);
SET ROLE bot_installation;
SELECT ok((pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000003'::uuid) IN (SELECT * FROM authz.visible_installations()), 'installation lookup keeps its own reach without a user');
SELECT ok(NOT ((pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '90000000-0000-7000-8000-000000000002'::uuid) IN (SELECT * FROM authz.visible_installations())), 'installation lookup keeps refusing foreign reach without a user');
RESET ROLE;
INSERT INTO installation_blocks VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001', NULL),
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000003', NULL)
ON CONFLICT DO NOTHING;
SET ROLE anon;
SELECT results_eq($query$SELECT installation_id FROM installation_blocks$query$, $expected$VALUES ('90000000-0000-7000-8000-000000000001'::uuid)$expected$, 'a signed-out visitor reads only the blocks of the app it uses');
RESET ROLE;
SET ROLE anon;
SELECT results_eq($query$SELECT DISTINCT installation_id FROM installation_permissions$query$, $expected$VALUES ('90000000-0000-7000-8000-000000000001'::uuid)$expected$, 'a signed-out visitor reads only the permissions of the app it uses');
RESET ROLE;
SELECT set_config('app.installation_namespace_id', '', true), set_config('app.installation_id', '', true);
SET ROLE anon;
SELECT is_empty($query$SELECT 1 FROM installation_blocks$query$, 'a signed-out visitor outside an app reads no block');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
