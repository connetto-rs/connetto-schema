\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(28);

-- User 1 founds organization 1 with folder 1, project 1 and ownable 1, where user 2 is a member,
-- team admin, organization admin and holder of a second pending invitation. User 3 founds organization 2 and shares
-- project 2 with organization 1. User 2 starts organization 3. Organizations 1 and 3
-- then block user 2.
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000003');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
INSERT INTO user_grants (organization_namespace_id, organization_id, resource_id, resource_kind, role, user_id, resource_namespace_id) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '20000000-0000-7000-8000-000000000001', 'organization', 'admin', '10000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
INSERT INTO teams (namespace_id, id, organization_namespace_id, organization_id) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '30000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
INSERT INTO team_members (team_namespace_id, team_id, organization_namespace_id, organization_id, user_id, team_role) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '30000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'admin');
INSERT INTO invitations (id, organization_namespace_id, organization_id, email, expires_at, invited_by_id, namespace_id) VALUES
  ('70000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002@example.com', now() + interval '1 day', '10000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
SELECT pg_temp.create_child_resource('40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_child_resource('50000000-0000-7000-8000-000000000001', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_ownable('60000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001');
INSERT INTO apps (id, organization_namespace_id, organization_id, name, namespace_id) VALUES
  ('80000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'audit app', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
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
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'organization', 'admin');
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;
RESET ROLE;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000003');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000002');
SELECT pg_temp.create_child_resource('50000000-0000-7000-8000-000000000002', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000002');
RESET ROLE;
INSERT INTO grants (organization_namespace_id, organization_id, resource_id, resource_kind, grantee_namespace_id, grantee_id, grantee_kind, role, resource_namespace_id) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000002', '50000000-0000-7000-8000-000000000002', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'organization', 'reader', pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'));

SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;

-- Organization 3 stays unfounded, which its deferred admin check allows until commit.
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
INSERT INTO organizations (namespace_id, id, created_by_id) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '20000000-0000-7000-8000-000000000003', '10000000-0000-7000-8000-000000000002');
RESET ROLE;
INSERT INTO user_blocks (organization_namespace_id, organization_id, user_id) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
INSERT INTO user_blocks (organization_namespace_id, organization_id, user_id) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '20000000-0000-7000-8000-000000000003', '10000000-0000-7000-8000-000000000002');
INSERT INTO user_blocks (organization_namespace_id, organization_id, user_id) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000003');

SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SELECT set_config('app.verified_email', '10000000-0000-7000-8000-000000000002@example.com', false);
SET ROLE authenticated;
SELECT is_empty($query$SELECT 1 FROM authz.member_organizations() organization WHERE organization.namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND organization.id = '20000000-0000-7000-8000-000000000001'$query$,
  'a blocked member is a member of no blocking organization');
SELECT is_empty($query$SELECT 1 FROM authz.caller_grantees() grantee
  WHERE grantee.namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND grantee.id IN ('20000000-0000-7000-8000-000000000001', '30000000-0000-7000-8000-000000000001')$query$,
  'a blocked member holds no grantee of the blocking organization');
SELECT is_empty($query$SELECT 1 FROM authz.co_member_users() member WHERE member = '10000000-0000-7000-8000-000000000001'$query$,
  'a blocked member has no co-members through the blocking organization');
SELECT is_empty($query$SELECT 1 FROM authz.administered_teams() team WHERE team.namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND team.id = '30000000-0000-7000-8000-000000000001'$query$,
  'a blocked member administers no team of the blocking organization');
SELECT is_empty($query$SELECT 1 FROM authz.team_admin_organizations() organization WHERE organization.namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND organization.id = '20000000-0000-7000-8000-000000000001'$query$,
  'a blocked team admin administers teams in no blocking organization');
SELECT is_empty($query$SELECT 1 FROM authz.granted_resources('reader', true) resource WHERE resource.namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND resource.id = '20000000-0000-7000-8000-000000000001'$query$,
  'a blocked member is granted no resource of the blocking organization');
SELECT is_empty($query$SELECT 1 FROM pg_temp.resources_with('reader') resource
  WHERE (resource.namespace_id, resource.id) IN ((pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001'::uuid), (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001'::uuid), (pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '50000000-0000-7000-8000-000000000002'::uuid))$query$,
  'a blocked member holds no role through the blocking organization');
SELECT is_empty($query$SELECT 1 FROM pg_temp.sharable_resources() share WHERE share.namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND share.id = '20000000-0000-7000-8000-000000000001'$query$,
  'a blocked admin shares nothing in the blocking organization');
SELECT is_empty($query$SELECT 1 FROM authz.organizations_reaching('reader') organization WHERE organization.namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND organization.id = '20000000-0000-7000-8000-000000000001'$query$,
  'a blocked member reaches into no blocking organization');
SELECT is_empty($query$SELECT 1 FROM authz.organizations_with('reader') organization WHERE organization.namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND organization.id = '20000000-0000-7000-8000-000000000001'$query$,
  'a blocked member holds no role on a blocking organization');
SELECT is_empty($query$SELECT 1 FROM authz.founded_organizations() organization WHERE organization.namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000002') AND organization.id = '20000000-0000-7000-8000-000000000003'$query$,
  'a blocked creator founds no blocking organization');
SELECT is_empty($query$SELECT 1 FROM authz.pending_invitations() pending WHERE pending.organization_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND pending.organization_id = '20000000-0000-7000-8000-000000000001'$query$,
  'a blocked member holds no pending invitation of the blocking organization');
SELECT is_empty($query$SELECT 1 FROM resources WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000003') AND id = '50000000-0000-7000-8000-000000000002'$query$,
  'a blocked member loses resources other organizations shared with the blocking organization');
SELECT is_empty($query$SELECT 1 FROM users WHERE id = '10000000-0000-7000-8000-000000000001'$query$,
  'a blocked member no longer reads the other members of the blocking organization');
SELECT is_empty($query$SELECT 1 FROM resources WHERE organization_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND organization_id = '20000000-0000-7000-8000-000000000001'
  UNION ALL SELECT 1 FROM resources WHERE kind IN ('folder', 'project') AND organization_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND organization_id = '20000000-0000-7000-8000-000000000001'
  UNION ALL SELECT 1 FROM resources WHERE kind = 'ownable' AND organization_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND organization_id = '20000000-0000-7000-8000-000000000001'$query$,
  'a blocked admin reads no resource, edge or ownable of the blocking organization');
SELECT throws_ok($statement$INSERT INTO resources (organization_namespace_id, organization_id, id, kind, parent_id, parent_kind, namespace_id, parent_namespace_id)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '40000000-0000-7000-8000-000000000002', 'folder', '40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'))$statement$,
  '42501', NULL, 'a blocked admin creates no folder in the blocking organization');
SELECT is_empty($query$UPDATE resources SET archived_at = now() WHERE organization_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND organization_id = '20000000-0000-7000-8000-000000000001' RETURNING id$query$,
  'a blocked admin archives nothing in the blocking organization');
SELECT is_empty($query$UPDATE resource_moves SET parent_namespace_id = parent_namespace_id, parent_id = parent_id WHERE kind = 'ownable' AND namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '60000000-0000-7000-8000-000000000001' RETURNING id$query$,
  'a blocked admin moves no ownable of the blocking organization');
DELETE FROM user_blocks WHERE user_id = '10000000-0000-7000-8000-000000000002';
SELECT results_eq($query$SELECT organization_namespace_id, organization_id FROM user_blocks ORDER BY organization_id$query$,
  $values$VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001'::UUID), (pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '20000000-0000-7000-8000-000000000003'::UUID)$values$,
  'a blocked user reads its own blocks and no one else''s');
RESET ROLE;
SELECT is((SELECT count(*) FROM user_blocks WHERE user_id = '10000000-0000-7000-8000-000000000002'), 2::BIGINT,
  'a blocked user cannot lift its own blocks');
SET ROLE authenticated;
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, false);
SELECT set_config('app.installation_id', '90000000-0000-7000-8000-000000000001', false);
SELECT set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, false),
  set_config('app.app_id', '80000000-0000-7000-8000-000000000001', false),
  set_config('app.bot_list', 'namespaces:read,namespaces:insert,namespaces:update,namespaces:delete,grantees:read,grantees:insert,grantees:update,grantees:delete,users:read,users:insert,users:update,users:delete,organizations:read,organizations:insert,organizations:update,organizations:delete,memberships:read,memberships:insert,memberships:update,memberships:delete,teams:read,teams:insert,teams:update,teams:delete,team_members:read,team_members:insert,team_members:update,team_members:delete,resources:read,resources:insert,resources:update,resources:delete,resource_moves:read,resource_moves:insert,resource_moves:update,resource_moves:delete,grants:read,grants:insert,grants:update,grants:delete,user_grants:read,user_grants:insert,user_grants:update,user_grants:delete,user_blocks:read,user_blocks:insert,user_blocks:update,user_blocks:delete,installation_blocks:read,installation_blocks:insert,installation_blocks:update,installation_blocks:delete,audit_events:read,audit_events:insert,audit_events:update,audit_events:delete,apps:read,apps:insert,apps:update,apps:delete,app_installations:read,app_installations:insert,app_installations:update,app_installations:delete,share_links:read,share_links:insert,share_links:update,share_links:delete,invitations:read,invitations:insert,invitations:update,invitations:delete', false);
RESET ROLE;
SET ROLE delegated;
SELECT is_empty($query$SELECT 1 FROM authz.capped_kinds('reader') capped WHERE capped.organization_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND capped.organization_id = '20000000-0000-7000-8000-000000000001'$query$,
  'an installation acting for a blocked user holds no capability in a blocking organization');
SELECT is_empty($query$SELECT * FROM authz.granted_resources('reader', true)$query$,
  'an installation acting for a blocked user receives no grant');
RESET ROLE;

RESET ROLE;
SET ROLE authenticated;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT results_eq($query$SELECT id FROM resources WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000003') AND id = '50000000-0000-7000-8000-000000000002'$query$,
  $values$VALUES ('50000000-0000-7000-8000-000000000002'::UUID)$values$,
  'an unblocked member keeps resources shared with the organization');
SELECT results_eq($query$SELECT id FROM users WHERE id = '10000000-0000-7000-8000-000000000002'$query$,
  $values$VALUES ('10000000-0000-7000-8000-000000000002'::UUID)$values$,
  'an unblocked member still reads a blocked member');
RESET ROLE;


INSERT INTO installation_blocks (organization_namespace_id, organization_id, installation_namespace_id, installation_id) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001');
SELECT pg_temp.act(NULL);
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, false);
SELECT set_config('app.installation_id', '90000000-0000-7000-8000-000000000001', false);
SELECT set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, false),
  set_config('app.app_id', '80000000-0000-7000-8000-000000000001', false),
  set_config('app.bot_list', 'namespaces:read,namespaces:insert,namespaces:update,namespaces:delete,grantees:read,grantees:insert,grantees:update,grantees:delete,users:read,users:insert,users:update,users:delete,organizations:read,organizations:insert,organizations:update,organizations:delete,memberships:read,memberships:insert,memberships:update,memberships:delete,teams:read,teams:insert,teams:update,teams:delete,team_members:read,team_members:insert,team_members:update,team_members:delete,resources:read,resources:insert,resources:update,resources:delete,resource_moves:read,resource_moves:insert,resource_moves:update,resource_moves:delete,grants:read,grants:insert,grants:update,grants:delete,user_grants:read,user_grants:insert,user_grants:update,user_grants:delete,user_blocks:read,user_blocks:insert,user_blocks:update,user_blocks:delete,installation_blocks:read,installation_blocks:insert,installation_blocks:update,installation_blocks:delete,audit_events:read,audit_events:insert,audit_events:update,audit_events:delete,apps:read,apps:insert,apps:update,apps:delete,app_installations:read,app_installations:insert,app_installations:update,app_installations:delete,share_links:read,share_links:insert,share_links:update,share_links:delete,invitations:read,invitations:insert,invitations:update,invitations:delete', false);
SELECT set_config('app.user_id', '90000000-0000-7000-8000-000000000001', false);
RESET ROLE;
SET ROLE bot_installation;
SELECT results_eq($query$SELECT * FROM authz.blocking_organizations()$query$,
  $values$VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001'::uuid)$values$,
  'an installation block reaches the blocking organization');
SELECT is_empty($query$SELECT * FROM authz.capped_kinds('reader')$query$, 'a blocked installation holds no capability');
SELECT is_empty($query$SELECT * FROM authz.granted_resources('reader', true)$query$, 'a blocked installation receives no grant');
DELETE FROM installation_blocks;
RESET ROLE;
SELECT is((SELECT count(*) FROM installation_blocks), 1::bigint, 'a blocked installation cannot lift its block');

SELECT * FROM finish();
ROLLBACK;
