\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(1);

SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;

SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000006');
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000006', '10000000-0000-7000-8000-000000000002');
INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role, resource_namespace_id) VALUES
      ('20000000-0000-7000-8000-000000000006', 'organization', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000006', '10000000-0000-7000-8000-000000000002', 'admin', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
DELETE FROM user_grants WHERE resource_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND resource_id = '20000000-0000-7000-8000-000000000006' AND user_id = '10000000-0000-7000-8000-000000000001';
SELECT throws_ok($statement$INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role, resource_namespace_id) VALUES
      ('20000000-0000-7000-8000-000000000006', 'organization', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000006', '10000000-0000-7000-8000-000000000001', 'admin', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'))$statement$, '23503', 'a grant names no resource of its organization and kind', 'demoted founder cannot grant itself admin again');

SET CONSTRAINTS ALL IMMEDIATE;
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
