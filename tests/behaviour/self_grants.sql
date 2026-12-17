\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(8);

SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000003');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, writers_can_share, namespace_id, parent_namespace_id) VALUES
  ('40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '20000000-0000-7000-8000-000000000001', 'organization', false, pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')),
  ('40000000-0000-7000-8000-000000000002', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '20000000-0000-7000-8000-000000000001', 'organization', true, pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')),
  ('40000000-0000-7000-8000-000000000003', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '20000000-0000-7000-8000-000000000001', 'organization', true, pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000003');
INSERT INTO teams (namespace_id, id, organization_namespace_id, organization_id) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '30000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
INSERT INTO team_members (team_namespace_id, team_id, organization_namespace_id, organization_id, user_id, team_role) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '30000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'member');
INSERT INTO grants (resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role, resource_namespace_id) VALUES
  ('40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '30000000-0000-7000-8000-000000000001', 'team', 'admin', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
INSERT INTO grants (resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role, resource_namespace_id)
  SELECT folder.id, 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', grantee.namespace_id, grantee.id, 'everyone', 'writer', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')
  FROM grantees grantee, (VALUES ('40000000-0000-7000-8000-000000000002'::uuid), ('40000000-0000-7000-8000-000000000003'::uuid)) folder(id)
  WHERE grantee.kind = 'everyone';
INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role, resource_namespace_id) VALUES
  ('40000000-0000-7000-8000-000000000003', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'reader', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
INSERT INTO apps (id, organization_namespace_id, organization_id, name, namespace_id) VALUES
  ('80000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'sharing app', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
RESET ROLE;
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
  SELECT namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
SET ROLE authenticated;
INSERT INTO app_installations (namespace_id, id, app_id, organization_namespace_id, organization_id, app_namespace_id, accepted_version) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001', '80000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 1);
RESET ROLE;
INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id)
  SELECT person.id, installation.namespace_id, installation.id, installation.organization_namespace_id, installation.organization_id
  FROM users person CROSS JOIN app_installations installation;
SET ROLE authenticated;
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'folder', 'admin'),
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'organization', 'admin');
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT throws_ok($statement$INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role, resource_namespace_id)
  SELECT '40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'admin', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')$statement$,
  '42501', NULL, 'an admin through a team cannot grant itself a direct role');
SELECT throws_ok($statement$INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role, resource_namespace_id)
  SELECT '40000000-0000-7000-8000-000000000002', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'writer', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')$statement$,
  '42501', NULL, 'a writer through an audience cannot grant itself a direct role');
SELECT is_empty($query$UPDATE user_grants SET role = 'writer' WHERE user_id = '10000000-0000-7000-8000-000000000002' RETURNING *$query$, 'a sharer cannot raise its own direct grant');
SELECT lives_ok($statement$INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role, resource_namespace_id)
  SELECT '40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000003', 'admin', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')$statement$,
  'an admin through a team still grants another member');
RESET ROLE;

SELECT pg_temp.act(NULL);
SET ROLE anon;
SELECT throws_ok($statement$INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role, resource_namespace_id)
  SELECT '40000000-0000-7000-8000-000000000002', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'writer', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')$statement$,
  '42501', NULL, 'a caller without a user cannot grant one a direct role through an audience');
RESET ROLE;
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, false);
SELECT set_config('app.installation_id', '90000000-0000-7000-8000-000000000001', false);
SELECT set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, false),
  set_config('app.app_id', '80000000-0000-7000-8000-000000000001', false),
  set_config('app.bot_list', 'namespaces:read,namespaces:insert,namespaces:update,namespaces:delete,grantees:read,grantees:insert,grantees:update,grantees:delete,users:read,users:insert,users:update,users:delete,organizations:read,organizations:insert,organizations:update,organizations:delete,memberships:read,memberships:insert,memberships:update,memberships:delete,teams:read,teams:insert,teams:update,teams:delete,team_members:read,team_members:insert,team_members:update,team_members:delete,resources:read,resources:insert,resources:update,resources:delete,resource_moves:read,resource_moves:insert,resource_moves:update,resource_moves:delete,grants:read,grants:insert,grants:update,grants:delete,user_grants:read,user_grants:insert,user_grants:update,user_grants:delete,user_blocks:read,user_blocks:insert,user_blocks:update,user_blocks:delete,installation_blocks:read,installation_blocks:insert,installation_blocks:update,installation_blocks:delete,audit_events:read,audit_events:insert,audit_events:update,audit_events:delete,apps:read,apps:insert,apps:update,apps:delete,app_installations:read,app_installations:insert,app_installations:update,app_installations:delete,share_links:read,share_links:insert,share_links:update,share_links:delete,invitations:read,invitations:insert,invitations:update,invitations:delete', false);
SELECT set_config('app.user_id', '90000000-0000-7000-8000-000000000001', false);
RESET ROLE;
SET ROLE bot_installation;
SELECT throws_ok($statement$INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role, resource_namespace_id)
  SELECT '40000000-0000-7000-8000-000000000002', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'writer', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')$statement$,
  '23503', 'a grant names no resource of its organization and kind', 'an installation acting alone cannot grant a user a direct role');
RESET ROLE;

RESET ROLE;
SET ROLE authenticated;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
DELETE FROM team_members WHERE user_id = '10000000-0000-7000-8000-000000000002';
DELETE FROM grants WHERE grantee_kind = 'everyone';
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT ok(NOT ((pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001'::uuid) IN (SELECT * FROM pg_temp.resources_with('admin'))), 'leaving the team ends the admin role');
SELECT ok(NOT ((pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000002'::uuid) IN (SELECT * FROM pg_temp.resources_with('writer'))), 'removing the audience grant ends the writer role');
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
SELECT * FROM finish();
ROLLBACK;
