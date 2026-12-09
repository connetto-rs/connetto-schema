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
INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id)
SELECT '10000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id FROM app_installations;
INSERT INTO teams (namespace_id, id, organization_namespace_id, organization_id)
SELECT namespace_id, '30000000-0000-7000-8000-000000000001', namespace_id, id FROM organizations;
INSERT INTO team_members (team_namespace_id, team_id, organization_namespace_id, organization_id, user_id, team_role)
SELECT namespace_id, id, organization_namespace_id, organization_id, '10000000-0000-7000-8000-000000000001', 'member' FROM teams;
SELECT set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.app_id', '80000000-0000-7000-8000-000000000001', true);
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.installation_id', '90000000-0000-7000-8000-000000000001', true);
SELECT set_config('app.bot_list', '', true);
SET ROLE delegated;
SELECT is((SELECT count(*) FROM users), 1::bigint, 'own user reaches replica without list entry');
SELECT ok(EXISTS (SELECT FROM namespaces WHERE NOT reserved), 'own namespace reaches replica without list entry');
SELECT ok(EXISTS (SELECT FROM grantees), 'own grantees reach replica without list entry');
SELECT is((SELECT count(*) FROM memberships), 1::bigint, 'own membership reaches replica without list entry');
SELECT is((SELECT count(*) FROM team_members), 1::bigint, 'own team membership reaches replica without list entry');
SELECT is((SELECT count(*) FROM teams), 1::bigint, 'own team reaches replica without list entry');
SELECT is((SELECT count(*) FROM user_grants), 1::bigint, 'own user grant reaches replica without list entry');
SELECT is((SELECT count(*) FROM resources), 0::bigint, 'resources never become support rows');
SELECT is((SELECT count(*) FROM pg_temp.resources_with('reader')), 0::bigint, 'private reach requires resources read entry');
RESET ROLE;
INSERT INTO user_blocks (organization_namespace_id, organization_id, user_id)
SELECT namespace_id, id, '10000000-0000-7000-8000-000000000001' FROM organizations;
INSERT INTO installation_blocks (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
SELECT organization_namespace_id, organization_id, namespace_id, id FROM app_installations;
SET ROLE delegated;
SELECT is((SELECT count(*) FROM user_blocks), 1::bigint, 'own user block reaches replica without list entry');
SELECT is((SELECT count(*) FROM installation_blocks), 1::bigint, 'own installation block reaches replica without list entry');
SELECT is((SELECT count(*) FROM memberships), 1::bigint, 'own membership survives organization block');
SELECT is((SELECT count(*) FROM user_grants), 1::bigint, 'own user grant survives organization block');
SELECT is((SELECT count(*) FROM team_members), 1::bigint, 'own team membership survives organization block');
SELECT is((SELECT count(*) FROM teams), 1::bigint, 'own team survives organization block');
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
SELECT * FROM finish();
ROLLBACK;
