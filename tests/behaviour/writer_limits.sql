\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(5);

SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) VALUES ('40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '20000000-0000-7000-8000-000000000001', 'organization', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
SELECT pg_temp.create_child_resource('40000000-0000-7000-8000-000000000002', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_child_resource('50000000-0000-7000-8000-000000000001', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000002');
SELECT pg_temp.create_child_resource('50000000-0000-7000-8000-000000000002', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_ownable('60000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role, resource_namespace_id) VALUES
  ('40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'writer', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')),
  ('50000000-0000-7000-8000-000000000002', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'writer', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
UPDATE resource_moves SET parent_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), parent_id = '50000000-0000-7000-8000-000000000002' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '60000000-0000-7000-8000-000000000001';
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;

SELECT is_empty($query$UPDATE resources SET writers_can_share = TRUE WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000001' RETURNING *$query$, 'writer cannot enable sharing');

SELECT is_empty($query$UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000001' RETURNING *$query$, 'writer cannot archive');

SELECT is_empty($query$UPDATE resource_moves SET parent_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), parent_id = '50000000-0000-7000-8000-000000000001' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '60000000-0000-7000-8000-000000000001' RETURNING *$query$, 'writer cannot move ownable');

SELECT throws_ok($statement$DO $body$ BEGIN
  INSERT INTO resources (id, kind, organization_namespace_id, organization_id, writers_can_share, parent_id, parent_kind, created_by_id, namespace_id, parent_namespace_id) VALUES ('60000000-0000-7000-8000-000000000002', 'ownable', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', TRUE, '50000000-0000-7000-8000-000000000002', 'project', '10000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
END $body$$statement$, '42501', NULL, 'writer cannot enable sharing when creating an ownable');

RESET ROLE;
UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000001';
SET ROLE authenticated;
SELECT is_empty($query$UPDATE resources SET archived_at = NULL WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000001' RETURNING *$query$, 'writer cannot restore');

SET CONSTRAINTS ALL IMMEDIATE;
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
