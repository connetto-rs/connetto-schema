\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(11);

-- User 1 founds organization 1 with folder 1 and project 1 under it and adds users 2 and 4. Installation 1 reads the
-- organization and administers folders only. User 3 founds organization 2, adds user 2 and grants it folder 3 there.
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000003', '10000000-0000-7000-8000-000000000004');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000004');
SELECT pg_temp.create_child_resource('40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_child_resource('40000000-0000-7000-8000-000000000002', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
RESET ROLE;
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name)
SELECT namespace_id, '80000000-0000-7000-8000-000000000001', namespace_id, id, 'folders' FROM organizations;
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
SELECT namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
SELECT namespace_id, '90000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO installation_permissions
SELECT namespace_id, id, organization_namespace_id, organization_id, 'organization'::authz.resource_kind, 'reader'::authz.role FROM app_installations
UNION ALL
SELECT namespace_id, id, organization_namespace_id, organization_id, 'folder'::authz.resource_kind, 'admin'::authz.role FROM app_installations;
INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id)
SELECT '10000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id FROM app_installations;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000003');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000002');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.create_child_resource('40000000-0000-7000-8000-000000000003', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000002');
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '40000000-0000-7000-8000-000000000003', 'folder',
    pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000002', 'reader');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');

SET ROLE authenticated;
SELECT throws_ok($query$INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
    VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001', 'project',
      pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'reader')$query$,
  '23503', 'a grant names no resource of its organization and kind', 'a user grant naming another kind than its resource has is refused');
SELECT throws_ok($query$INSERT INTO grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role)
    VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000002', 'folder',
      pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001',
      pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'organization', 'reader')$query$,
  '23503', 'a grant names no resource of its organization and kind', 'a grant naming another kind than its resource has is refused');
SELECT lives_ok($query$INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
    VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000002', 'project',
      pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'reader')$query$,
  'an organization admin shares a project naming its kind');
SELECT throws_ok($query$INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
    VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '40000000-0000-7000-8000-000000000003', 'folder',
      pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'reader')$query$,
  '23503', 'a grant names no resource of its organization and kind', 'an admin naming a foreign resource granted to a user under its own organization is refused before the key check');
SELECT throws_ok($query$INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
    VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '40000000-0000-7000-8000-000000000003', 'folder',
      pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000004', 'reader')$query$,
  '23503', 'a grant names no resource of its organization and kind', 'an admin naming a foreign resource not granted to a user under its own organization is refused alike');
SELECT throws_ok($query$INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
    VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '40000000-0000-7000-8000-000000000003', 'folder',
      pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000004', 'reader')$query$,
  '23503', 'a grant names no resource of its organization and kind', 'an admin naming a hidden resource under its own organization learns nothing of it');
SELECT throws_ok($query$INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
    VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '40000000-0000-7000-8000-000000000009', 'folder',
      pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000004', 'reader')$query$,
  '23503', 'a grant names no resource of its organization and kind', 'an admin naming a missing resource under that organization is refused alike');
RESET ROLE;

SELECT set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true),
  set_config('app.app_id', '80000000-0000-7000-8000-000000000001', true),
  set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true),
  set_config('app.installation_id', '90000000-0000-7000-8000-000000000001', true),
  set_config('app.bot_list', 'users:read,resources:read,user_grants:read,user_grants:insert,user_grants:delete', true);
SET ROLE delegated;
SELECT results_eq($query$SELECT kind FROM authz.organization_kinds_with('admin')$query$,
  $values$VALUES ('folder'::authz.resource_kind)$values$,
  'an installation administering folders holds organization administration for folders alone');
SELECT lives_ok($query$INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
    VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001', 'folder',
      pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'writer')$query$,
  'an installation administering folders shares a folder');
SELECT throws_ok($query$INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
    VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000002', 'project',
      pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'writer')$query$,
  '23503', 'a grant names no resource of its organization and kind', 'an installation administering folders cannot share a project');
SELECT results_eq($query$DELETE FROM user_grants WHERE user_id = '10000000-0000-7000-8000-000000000002' RETURNING resource_kind$query$,
  $values$VALUES ('folder'::authz.resource_kind)$values$,
  'an installation administering folders revokes the folder grant and leaves the project grant');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
