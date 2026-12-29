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
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
SELECT namespace_id, '90000000-0000-7000-8000-000000000002', namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO installation_permissions
SELECT namespace_id, id, organization_namespace_id, organization_id, kinds.kind, 'admin'
FROM app_installations CROSS JOIN (VALUES ('project'::authz.resource_kind), ('ownable'::authz.resource_kind)) kinds(kind)
WHERE id = '90000000-0000-7000-8000-000000000001';
INSERT INTO grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role)
SELECT organization_namespace_id, organization_id, 'organization', organization_namespace_id, organization_id, namespace_id, id, 'installation', 'admin'
FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000001';
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind)
SELECT namespace_id, '40000000-0000-7000-8000-000000000001', 'project', namespace_id, id, namespace_id, id, 'organization' FROM organizations;
SELECT set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.app_id', '80000000-0000-7000-8000-000000000001', true);
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.installation_id', '90000000-0000-7000-8000-000000000001', true);
SELECT set_config('app.user_id', '90000000-0000-7000-8000-000000000001', true);
SELECT set_config('app.bot_list', 'resources:read,resources:insert', true);
SET ROLE bot_installation;
SELECT is((SELECT count(*) FROM app_installations), 1::bigint, 'bound installation row is available without registry list scope');
SELECT is((SELECT count(*) FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000002'), 0::bigint, 'another installation stays hidden');
SELECT lives_ok($query$
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_installation_namespace_id, created_by_installation_id)
SELECT owned_namespace_id, '50000000-0000-7000-8000-000000000001', 'ownable', organization_namespace_id, organization_id, organization_namespace_id, '40000000-0000-7000-8000-000000000001', 'project', namespace_id, id FROM app_installations
$query$, 'installation creates from its delivered namespace');
RESET ROLE;
SELECT is((SELECT count(*) FROM resources WHERE id = '50000000-0000-7000-8000-000000000001'), 1::bigint, 'installation ownable is created');
SELECT ok(EXISTS (SELECT FROM resources resource JOIN app_installations installation ON resource.namespace_id = installation.owned_namespace_id WHERE resource.id = '50000000-0000-7000-8000-000000000001' AND resource.created_by_installation_namespace_id = installation.namespace_id AND resource.created_by_installation_id = installation.id AND resource.created_by_id IS NULL), 'creation uses owned namespace and installation attribution');
SELECT set_config('app.bot_list', 'app_installations:read', true);
SET ROLE delegated;
SELECT is((SELECT count(*) FROM app_installations), 0::bigint, 'delegated without live consent reads no installation');
RESET ROLE;
SELECT set_config('app.bot_list', '', true);
SET ROLE bot;
SELECT is((SELECT count(*) FROM app_installations), 2::bigint, 'a bot reads its own app''s installations without a list entry');
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
SELECT * FROM finish();
ROLLBACK;
