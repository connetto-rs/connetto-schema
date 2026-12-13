\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(9);
\set listing 'SELECT id FROM resources WHERE (organization_namespace_id, organization_id) IN (SELECT * FROM authz.resource_organizations(''reader''))'

SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002',
  '10000000-0000-7000-8000-000000000003', '10000000-0000-7000-8000-000000000004');

-- Organization 1 holds folder 1 with project 1 and ownable 1, and project 2 at its root with ownable 2.
-- User 2 reads the organization, user 3 folder 1 and user 4 ownable 2.
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_child_resource('40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_child_resource('50000000-0000-7000-8000-000000000001', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_child_resource('50000000-0000-7000-8000-000000000002', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_ownable('60000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_ownable('60000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000001');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000003');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000004');
INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, role, user_id, resource_namespace_id) VALUES
  ('20000000-0000-7000-8000-000000000001', 'organization', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'reader', '10000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')),
  ('40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'reader', '10000000-0000-7000-8000-000000000003', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')),
  ('60000000-0000-7000-8000-000000000002', 'ownable', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'reader', '10000000-0000-7000-8000-000000000004', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
INSERT INTO apps (id, organization_namespace_id, organization_id, name, namespace_id) VALUES
  ('80000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'files app', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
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
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'organization', 'reader'),
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'ownable', 'reader');
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;
RESET ROLE;

-- The join reads resources under its policies, so a row resources_with returns and the policies hide drops out.
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT set_eq($query$SELECT reader.id FROM pg_temp.resources_with('reader') reader JOIN resources USING (namespace_id, id)$query$,
  $$VALUES ('20000000-0000-7000-8000-000000000001'::uuid), ('40000000-0000-7000-8000-000000000001'::uuid),
    ('50000000-0000-7000-8000-000000000001'::uuid), ('50000000-0000-7000-8000-000000000002'::uuid),
    ('60000000-0000-7000-8000-000000000001'::uuid), ('60000000-0000-7000-8000-000000000002'::uuid)$$,
  'an organization reader reads every resource it holds reader on');
SELECT set_eq(:'listing', 'SELECT id FROM resources', 'an organization reader lists every resource it reads');
RESET ROLE;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000003');
SET ROLE authenticated;
SELECT set_eq($query$SELECT reader.id FROM pg_temp.resources_with('reader') reader JOIN resources USING (namespace_id, id)$query$,
  $$VALUES ('40000000-0000-7000-8000-000000000001'::uuid), ('50000000-0000-7000-8000-000000000001'::uuid),
    ('60000000-0000-7000-8000-000000000001'::uuid)$$,
  'a folder reader reads every resource it holds reader on');
SELECT set_eq(:'listing', 'SELECT id FROM resources', 'a folder reader lists every resource it reads');
RESET ROLE;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000004');
SET ROLE authenticated;
SELECT set_eq($query$SELECT reader.id FROM pg_temp.resources_with('reader') reader JOIN resources USING (namespace_id, id)$query$,
  $$VALUES ('60000000-0000-7000-8000-000000000002'::uuid)$$,
  'an ownable reader reads every resource it holds reader on');
SELECT set_eq(:'listing', 'SELECT id FROM resources', 'an ownable reader lists every resource it reads');
RESET ROLE;

-- An organization its creator has not founded yet holds only its own resource.
SELECT pg_temp.act('10000000-0000-7000-8000-000000000003');
SET ROLE authenticated;
INSERT INTO organizations (namespace_id, id, created_by_id)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000002', authz.caller_id());
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000002', 'organization',
    pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000002');
SELECT set_eq(:'listing',
  $$VALUES ('20000000-0000-7000-8000-000000000002'::uuid), ('40000000-0000-7000-8000-000000000001'::uuid),
    ('50000000-0000-7000-8000-000000000001'::uuid), ('60000000-0000-7000-8000-000000000001'::uuid)$$,
  'the creator of an unfounded organization lists it with the resources it reads');
RESET ROLE;

-- The installation caps the founder's organization admin to the organization and its ownables.
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.installation_id', '90000000-0000-7000-8000-000000000001', true);
SELECT set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, false),
  set_config('app.app_id', '80000000-0000-7000-8000-000000000001', false),
  set_config('app.bot_list', 'namespaces:read,namespaces:insert,namespaces:update,namespaces:delete,grantees:read,grantees:insert,grantees:update,grantees:delete,users:read,users:insert,users:update,users:delete,organizations:read,organizations:insert,organizations:update,organizations:delete,memberships:read,memberships:insert,memberships:update,memberships:delete,teams:read,teams:insert,teams:update,teams:delete,team_members:read,team_members:insert,team_members:update,team_members:delete,resources:read,resources:insert,resources:update,resources:delete,resource_moves:read,resource_moves:insert,resource_moves:update,resource_moves:delete,grants:read,grants:insert,grants:update,grants:delete,user_grants:read,user_grants:insert,user_grants:update,user_grants:delete,user_blocks:read,user_blocks:insert,user_blocks:update,user_blocks:delete,installation_blocks:read,installation_blocks:insert,installation_blocks:update,installation_blocks:delete,audit_events:read,audit_events:insert,audit_events:update,audit_events:delete,apps:read,apps:insert,apps:update,apps:delete,app_installations:read,app_installations:insert,app_installations:update,app_installations:delete,share_links:read,share_links:insert,share_links:update,share_links:delete,invitations:read,invitations:insert,invitations:update,invitations:delete', false);
RESET ROLE;
SET ROLE delegated;
SELECT set_eq($query$SELECT reader.id FROM pg_temp.resources_with('reader') reader JOIN resources USING (namespace_id, id)$query$,
  $$VALUES ('20000000-0000-7000-8000-000000000001'::uuid), ('60000000-0000-7000-8000-000000000001'::uuid),
    ('60000000-0000-7000-8000-000000000002'::uuid)$$,
  'an installation-capped caller reads every resource it holds reader on');
SELECT set_eq(:'listing', 'SELECT id FROM resources', 'an installation-capped caller lists every resource it reads');

RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
