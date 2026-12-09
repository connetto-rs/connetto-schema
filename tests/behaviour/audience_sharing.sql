\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(3);

SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000003',
  '10000000-0000-7000-8000-000000000004', '10000000-0000-7000-8000-000000000005');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000004');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000005');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, writers_can_share, namespace_id, parent_namespace_id) VALUES
  ('40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '20000000-0000-7000-8000-000000000001', 'organization', true, pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
INSERT INTO grants (resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role, resource_namespace_id)
  SELECT '40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', grantee.namespace_id, grantee.id, 'everyone', 'writer', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')
  FROM grantees grantee WHERE grantee.kind = 'everyone';
INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role, resource_namespace_id) VALUES
  ('40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000004', 'writer', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '20000000-0000-7000-8000-000000000002');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '20000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000003');
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT throws_ok($statement$INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role, resource_namespace_id)
  SELECT '40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000003', 'writer', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')$statement$,
  '42501', NULL, 'a writer through an audience cannot grant a user a direct role');
SELECT throws_ok($statement$INSERT INTO grants (resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role, resource_namespace_id)
  SELECT '40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '20000000-0000-7000-8000-000000000002', 'organization', 'writer', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')$statement$,
  '42501', NULL, 'a writer through an audience cannot grant its own organization');
RESET ROLE;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000004');
SET ROLE authenticated;
SELECT lives_ok($statement$INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role, resource_namespace_id)
  SELECT '40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000005', 'reader', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')$statement$,
  'a writer through a direct grant still shares');
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
SELECT * FROM finish();
ROLLBACK;
