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
SELECT set_config('app.bot_list', 'resources:read,resource_moves:read,resource_moves:update', true);
SET ROLE delegated;
SELECT lives_ok($query$SELECT * FROM resource_moves$query$, 'delegated has move read privilege');
SELECT lives_ok($query$UPDATE resource_moves SET parent_namespace_id = namespace_id, parent_id = '40000000-0000-7000-8000-000000000002' WHERE id = '40000000-0000-7000-8000-000000000001'$query$, 'delegated moves within intersected reach');
RESET ROLE;
SELECT is((SELECT parent_id FROM resources WHERE id = '40000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000002'::UUID, 'delegated move updates parent');
SELECT set_config('app.bot_list', 'resources:read,resource_moves:read', true);
SET ROLE delegated;
SELECT is_empty($query$UPDATE resource_moves SET parent_id = '20000000-0000-7000-8000-000000000001' WHERE id = '40000000-0000-7000-8000-000000000001' RETURNING id$query$, 'read-only move scope cannot write');
RESET ROLE;
UPDATE agent_consents SET expires_at = now();
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resource_moves), 0::bigint, 'expired consent cannot read move view');
RESET ROLE;
UPDATE agent_consents SET expires_at = NULL;
INSERT INTO app_blocks SELECT namespace_id, id, NULL FROM apps;
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resource_moves), 0::bigint, 'blocked app cannot read move view');
RESET ROLE;
DELETE FROM app_blocks;
SELECT set_config('app.bot_list', 'resource_moves:read,resource_moves:update', true);
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resource_moves), 0::bigint, 'move view requires resources read reach');
RESET ROLE;
SELECT set_config('app.bot_list', 'resources:read', true);
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resource_moves), 0::bigint, 'missing move entry refuses view reads');
RESET ROLE;
SELECT set_config('app.bot_list', 'resources:read,resource_moves:read,resource_moves:update', true);
DELETE FROM agent_consents;
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resource_moves), 0::bigint, 'missing consent refuses view reads');
RESET ROLE;
INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id)
SELECT '10000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id FROM app_installations;
DELETE FROM installation_permissions WHERE kind = 'folder';
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resource_moves), 0::bigint, 'missing installation permission refuses view reads');
RESET ROLE;
INSERT INTO installation_permissions
SELECT namespace_id, id, organization_namespace_id, organization_id, 'folder', 'admin' FROM app_installations;
INSERT INTO grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role)
SELECT organization_namespace_id, organization_id, 'organization', organization_namespace_id, organization_id, namespace_id, id, 'installation', 'admin' FROM app_installations;
SELECT set_config('app.user_id', '90000000-0000-7000-8000-000000000001', true);
SET ROLE bot_installation;
SELECT is((SELECT count(*) FROM resource_moves), 2::bigint, 'installation reads movable resources through its own grant');
SELECT lives_ok($query$UPDATE resource_moves SET parent_id = '20000000-0000-7000-8000-000000000001' WHERE id = '40000000-0000-7000-8000-000000000001'$query$, 'installation moves through its own grant');
RESET ROLE;
SELECT is((SELECT parent_id FROM resources WHERE id = '40000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001'::UUID, 'installation move updates parent');
SELECT set_config('app.bot_list', 'resources:read', true);
SET ROLE bot_installation;
SELECT is((SELECT count(*) FROM resource_moves), 0::bigint, 'installation requires move list entry');
RESET ROLE;
SELECT ok(NOT rolcanlogin AND NOT rolsuper AND NOT rolbypassrls, 'move owner cannot log in or bypass row security')
FROM pg_roles WHERE rolname = 'authz_mover';
SELECT ok(NOT has_table_privilege('authz_mover', relation.oid, operation), 'move owner lacks ' || operation || ' on ' || relation.relname)
FROM pg_class relation JOIN pg_namespace namespace ON namespace.oid = relation.relnamespace
CROSS JOIN (VALUES ('INSERT'), ('DELETE'), ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')) operations(operation)
WHERE namespace.nspname = 'public' AND relation.relkind = 'r';
SELECT is(has_column_privilege('authz_mover', relation.oid, attribute.attnum, 'UPDATE'),
  relation.relname = 'resources' AND attribute.attname IN ('parent_namespace_id', 'parent_id'),
  'move owner exact update on ' || relation.relname || '.' || attribute.attname)
FROM pg_class relation JOIN pg_namespace namespace ON namespace.oid = relation.relnamespace
JOIN pg_attribute attribute ON attribute.attrelid = relation.oid
WHERE namespace.nspname = 'public' AND relation.relkind = 'r' AND attribute.attnum > 0 AND NOT attribute.attisdropped;
SELECT is(has_table_privilege('authz_mover', relation.oid, 'SELECT'), relation.relname = 'resources',
  'move owner exact read on ' || relation.relname)
FROM pg_class relation JOIN pg_namespace namespace ON namespace.oid = relation.relnamespace
WHERE namespace.nspname = 'public' AND relation.relkind = 'r';
SET CONSTRAINTS ALL IMMEDIATE;
SELECT * FROM finish();
ROLLBACK;
