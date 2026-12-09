\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(7);

CREATE FUNCTION pg_temp.inspect_move(candidate UUID) RETURNS BOOLEAN
LANGUAGE plpgsql COST 0.0001 AS $body$
BEGIN
  IF candidate = '20000000-0000-7000-8000-000000000001'::uuid THEN
    RAISE EXCEPTION 'hidden root exposed';
  END IF;
  RETURN TRUE;
END
$body$;
GRANT EXECUTE ON FUNCTION pg_temp.inspect_move(UUID) TO authenticated;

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

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.create_child_resource('50000000-0000-7000-8000-000000000003', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;
INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role, resource_namespace_id) VALUES ('60000000-0000-7000-8000-000000000001', 'ownable', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'admin', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
SELECT set_config('app.user_id', '10000000-0000-7000-8000-000000000002', true);
SELECT throws_ok($statement$UPDATE resource_moves SET parent_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), parent_id = '50000000-0000-7000-8000-000000000003' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '60000000-0000-7000-8000-000000000001'$statement$, '44000', NULL, 'move needs destination writer');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
UPDATE resource_moves SET parent_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), parent_id = '50000000-0000-7000-8000-000000000001' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '60000000-0000-7000-8000-000000000001';
SELECT is((SELECT parent_id FROM resources WHERE kind = 'ownable' AND namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '60000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'admin can move ownable');

SET CONSTRAINTS ALL IMMEDIATE;
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT results_eq($query$UPDATE resource_moves SET parent_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), parent_id = '50000000-0000-7000-8000-000000000002' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '60000000-0000-7000-8000-000000000001' RETURNING parent_id$query$, $expected$VALUES ('50000000-0000-7000-8000-000000000002'::uuid)$expected$, 'resource admin with both project writers moves the ownable');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
DELETE FROM user_grants WHERE resource_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND resource_id = '50000000-0000-7000-8000-000000000002' AND user_id = '10000000-0000-7000-8000-000000000002';
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SELECT is_empty($query$UPDATE resource_moves SET parent_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), parent_id = '50000000-0000-7000-8000-000000000001' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '60000000-0000-7000-8000-000000000001' RETURNING id$query$, 'resource admin without source writer cannot move the ownable');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '50000000-0000-7000-8000-000000000003';
SELECT throws_ok($statement$UPDATE resource_moves SET parent_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), parent_id = '50000000-0000-7000-8000-000000000003' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '60000000-0000-7000-8000-000000000001'$statement$, '44000', NULL, 'move check option rejects an archived destination');
SELECT is((SELECT parent_id FROM resources WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '60000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000002'::uuid, 'failed destination check preserves the source parent');
SELECT lives_ok($statement$SELECT id FROM resource_moves WHERE pg_temp.inspect_move(id)$statement$, 'move view filters hidden rows before caller predicates');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
