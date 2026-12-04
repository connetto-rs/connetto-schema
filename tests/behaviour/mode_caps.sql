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
SELECT set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.app_id', '80000000-0000-7000-8000-000000000001', true);
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.installation_id', '90000000-0000-7000-8000-000000000001', true);
SELECT set_config('app.bot_list', 'resources:read,resources:update,organizations:read', true);
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resources), 0::bigint, 'missing consent refuses delegated reach');
SELECT is((SELECT count(*) FROM installation_permissions), 1::bigint, 'permission inputs survive missing consent and list entry');
RESET ROLE;
INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id)
SELECT '10000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id FROM app_installations;
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resources), 1::bigint, 'live consent permits intersected reach');
SELECT ok(NOT authz.list_allows('resources', 'read'), 'malformed scope denies every entry')
FROM (SELECT set_config('app.bot_list', 'resources:read,broken', true)) binding;
SELECT is((SELECT count(*) FROM resources), 0::bigint, 'malformed scope refuses resource reads');
SELECT set_config('app.bot_list', 'resources:read', true);
SELECT is_empty($query$UPDATE resources SET writers_can_share = true RETURNING id$query$, 'read scope cannot update');
SELECT is((SELECT count(*) FROM agent_consents), 1::bigint, 'own consent remains available outside scope');
SELECT throws_ok($query$INSERT INTO agent_consents SELECT * FROM agent_consents$query$, '42501', NULL, 'delegated insert from query is forbidden');
SELECT throws_ok($query$INSERT INTO agent_consents SELECT * FROM agent_consents ON CONFLICT (user_id, installation_namespace_id, installation_id) DO UPDATE SET allowance_percent = 100$query$, '42501', NULL, 'delegated upsert is forbidden');
RESET ROLE;
INSERT INTO app_blocks SELECT namespace_id, id, NULL FROM apps;
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resources), 0::bigint, 'live app block refuses resource reads');
SELECT is((SELECT count(*) FROM app_blocks), 1::bigint, 'own app block remains available');
SELECT is((SELECT count(*) FROM agent_consents), 1::bigint, 'own consent survives app block');
SELECT is((SELECT count(*) FROM installation_permissions), 1::bigint, 'own permissions survive app block');
RESET ROLE;
DELETE FROM app_blocks;
UPDATE agent_consents SET expires_at = now();
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resources), 0::bigint, 'consent expiry at now refuses reads');
SELECT is((SELECT count(*) FROM agent_consents), 1::bigint, 'expired consent remains available');
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
SELECT * FROM finish();
ROLLBACK;
