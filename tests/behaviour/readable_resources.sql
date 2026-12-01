\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(4);

SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002',
  '10000000-0000-7000-8000-000000000003', '10000000-0000-7000-8000-000000000004');

-- Organization 1 holds folder 1 with project 1 and ownable 1, and project 2 at its root with ownable 2.
-- User 2 reads the organization, user 3 folder 1 and user 4 ownable 2.
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE app;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_child_resource('40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_child_resource('50000000-0000-7000-8000-000000000001', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_child_resource('50000000-0000-7000-8000-000000000002', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_ownable('60000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_ownable('60000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000001');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000003');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000004');
INSERT INTO user_grants (resource_id, organization_namespace_id, organization_id, role, user_id, resource_namespace_id) VALUES
  ('20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'reader', '10000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')),
  ('40000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'reader', '10000000-0000-7000-8000-000000000003', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')),
  ('60000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'reader', '10000000-0000-7000-8000-000000000004', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
INSERT INTO apps (id, organization_namespace_id, organization_id, name, namespace_id) VALUES
  ('80000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'files app', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
INSERT INTO app_installations (namespace_id, id, app_id, organization_namespace_id, organization_id, app_namespace_id) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001', '80000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'organization', 'reader'),
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'ownable', 'reader');
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;
RESET ROLE;

-- The join reads resources under its policies, so a row resources_with returns and the policies hide drops out.
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE app;
SELECT set_eq($query$SELECT reader.id FROM authz.resources_with('reader') reader JOIN resources USING (namespace_id, id)$query$,
  $$VALUES ('20000000-0000-7000-8000-000000000001'::uuid), ('40000000-0000-7000-8000-000000000001'::uuid),
    ('50000000-0000-7000-8000-000000000001'::uuid), ('50000000-0000-7000-8000-000000000002'::uuid),
    ('60000000-0000-7000-8000-000000000001'::uuid), ('60000000-0000-7000-8000-000000000002'::uuid)$$,
  'an organization reader reads every resource it holds reader on');
RESET ROLE;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000003');
SET ROLE app;
SELECT set_eq($query$SELECT reader.id FROM authz.resources_with('reader') reader JOIN resources USING (namespace_id, id)$query$,
  $$VALUES ('40000000-0000-7000-8000-000000000001'::uuid), ('50000000-0000-7000-8000-000000000001'::uuid),
    ('60000000-0000-7000-8000-000000000001'::uuid)$$,
  'a folder reader reads every resource it holds reader on');
RESET ROLE;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000004');
SET ROLE app;
SELECT set_eq($query$SELECT reader.id FROM authz.resources_with('reader') reader JOIN resources USING (namespace_id, id)$query$,
  $$VALUES ('60000000-0000-7000-8000-000000000002'::uuid)$$,
  'an ownable reader reads every resource it holds reader on');
RESET ROLE;

-- The installation caps the founder's organization admin to the organization and its ownables.
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.installation_id', '90000000-0000-7000-8000-000000000001', true);
SET ROLE app;
SELECT set_eq($query$SELECT reader.id FROM authz.resources_with('reader') reader JOIN resources USING (namespace_id, id)$query$,
  $$VALUES ('20000000-0000-7000-8000-000000000001'::uuid), ('60000000-0000-7000-8000-000000000001'::uuid),
    ('60000000-0000-7000-8000-000000000002'::uuid)$$,
  'an installation-capped caller reads every resource it holds reader on');

RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
