\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(24);

SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.create_child_resource('40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_child_resource('40000000-0000-7000-8000-000000000002', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_child_resource('50000000-0000-7000-8000-000000000001', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000002');
SELECT pg_temp.create_child_resource('50000000-0000-7000-8000-000000000002', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_ownable('60000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001');
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;

UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000001';
SELECT throws_ok($statement$INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role, resource_namespace_id) VALUES ('60000000-0000-7000-8000-000000000001', 'ownable', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'reader', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'))$statement$, '42501', NULL, 'folder archive refuses grants on a nested ownable');
SELECT is_empty($query$UPDATE resource_moves SET parent_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), parent_id = '50000000-0000-7000-8000-000000000002' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '60000000-0000-7000-8000-000000000001' RETURNING id$query$, 'folder archive keeps a nested ownable in place');
SELECT is_empty($query$DELETE FROM resources WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '60000000-0000-7000-8000-000000000001' RETURNING id$query$, 'folder archive keeps a nested ownable');
SELECT is_empty($query$UPDATE resource_moves SET parent_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), parent_id = '20000000-0000-7000-8000-000000000001' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '50000000-0000-7000-8000-000000000001' RETURNING id$query$, 'folder archive keeps a nested project under its folder');
SELECT throws_ok($statement$SELECT pg_temp.create_child_resource('40000000-0000-7000-8000-000000000003', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000002')$statement$, '42501', NULL, 'folder archive refuses new folders below it');
SELECT is_empty($query$UPDATE resources SET archived_at = NULL WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000002' RETURNING id$query$, 'folder below an archive cannot be restored');
UPDATE resources SET archived_at = NULL WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000001';

UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000002';
UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000001';
UPDATE resources SET archived_at = NULL WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000001';
SELECT is_empty($query$UPDATE resource_moves SET parent_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), parent_id = '50000000-0000-7000-8000-000000000002' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '60000000-0000-7000-8000-000000000001' RETURNING id$query$, 'restoring an ancestor keeps an archived folder frozen');
SELECT lives_ok($statement$SELECT pg_temp.create_child_resource('40000000-0000-7000-8000-000000000004', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001')$statement$, 'restored folder accepts new folders');
UPDATE resources SET archived_at = NULL WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000002';
SELECT results_eq($query$UPDATE resource_moves SET parent_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), parent_id = '50000000-0000-7000-8000-000000000002' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '60000000-0000-7000-8000-000000000001' RETURNING parent_id$query$, $expected$VALUES ('50000000-0000-7000-8000-000000000002'::uuid)$expected$, 'restoring every archived ancestor frees the ownable');

UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '20000000-0000-7000-8000-000000000001';
SELECT throws_ok($statement$INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role, resource_namespace_id) VALUES ('50000000-0000-7000-8000-000000000002', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'reader', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'))$statement$, '42501', NULL, 'organization archive refuses grants on its projects');
UPDATE resources SET archived_at = NULL WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '20000000-0000-7000-8000-000000000001';
SELECT lives_ok($statement$INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role, resource_namespace_id) VALUES ('50000000-0000-7000-8000-000000000002', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'reader', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'))$statement$, 'organization restore accepts grants on its projects');

UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '60000000-0000-7000-8000-000000000001';
SELECT throws_ok($statement$INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role, resource_namespace_id) VALUES ('60000000-0000-7000-8000-000000000001', 'ownable', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'reader', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'))$statement$, '42501', NULL, 'ownable archive refuses grants on it');
SELECT is_empty($query$UPDATE resource_moves SET parent_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), parent_id = '50000000-0000-7000-8000-000000000001' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '60000000-0000-7000-8000-000000000001' RETURNING id$query$, 'ownable archive keeps it in place');
UPDATE resources SET archived_at = NULL WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '60000000-0000-7000-8000-000000000001';
SELECT lives_ok($statement$INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role, resource_namespace_id) VALUES ('60000000-0000-7000-8000-000000000001', 'ownable', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'reader', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'))$statement$, 'ownable restore accepts grants on it');

UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000001';
RESET ROLE;
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '60000000-0000-7000-8000-000000000002', 'ownable', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'project', '10000000-0000-7000-8000-000000000001');
SELECT lives_ok('SET CONSTRAINTS ALL IMMEDIATE', 'an ownable written into an archived project satisfies its archive keys');
SELECT results_eq($query$SELECT inherits_archive, archived FROM resources WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '60000000-0000-7000-8000-000000000002'$query$, $expected$VALUES (TRUE, TRUE)$expected$, 'an ownable written into an archived project inherits its archive');
SET CONSTRAINTS ALL DEFERRED;
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind)
VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000005', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000002', 'folder');
SELECT lives_ok('SET CONSTRAINTS ALL IMMEDIATE', 'a folder written below an archived folder satisfies its archive keys');
SELECT results_eq($query$SELECT inherits_archive, archived FROM resources WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000005'$query$, $expected$VALUES (TRUE, TRUE)$expected$, 'a folder written below an archived folder inherits its archive');
SET CONSTRAINTS ALL DEFERRED;
SET ROLE authenticated;
UPDATE resources SET archived_at = NULL WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000001';
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, archived_at, parent_id, parent_kind, namespace_id, parent_namespace_id) VALUES ('40000000-0000-7000-8000-000000000006', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', now(), '20000000-0000-7000-8000-000000000001', 'organization', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
SELECT lives_ok('SET CONSTRAINTS ALL IMMEDIATE', 'a folder created archived satisfies its archive keys');
SET CONSTRAINTS ALL DEFERRED;
SELECT results_eq($query$SELECT archived, parent_archived FROM resources WHERE kind IN ('folder', 'project') AND namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000006'$query$, $expected$VALUES (TRUE, FALSE)$expected$, 'an archived folder retains its unarchived parent');
SELECT results_eq($query$DELETE FROM resources WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000006' RETURNING id$query$, $expected$VALUES ('40000000-0000-7000-8000-000000000006'::uuid)$expected$, 'an archived root is deleted whole');
UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000002';
SELECT lives_ok($statement$DELETE FROM resources WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000001'; SET CONSTRAINTS ALL IMMEDIATE$statement$, 'an ancestor of an archived folder is deleted');
SET CONSTRAINTS ALL DEFERRED;
SELECT is_empty($query$SELECT id FROM resources WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id IN ('40000000-0000-7000-8000-000000000002', '40000000-0000-7000-8000-000000000005', '50000000-0000-7000-8000-000000000001', '60000000-0000-7000-8000-000000000002')$query$, 'deleting an ancestor removes the archived folder below it with its contents');

RESET ROLE;
SELECT max(id) AS audit_mark FROM audit_events \gset
SET ROLE authenticated;
UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '20000000-0000-7000-8000-000000000001';
RESET ROLE;
SELECT results_eq(format($query$SELECT table_name, operation::text, old_row ->> 'id' FROM audit_events WHERE id > %s$query$, :audit_mark), $expected$VALUES ('resources'::text, 'UPDATE'::text, '20000000-0000-7000-8000-000000000001'::text)$expected$, 'organization archive audits only the archived row');

SET CONSTRAINTS ALL IMMEDIATE;
SELECT * FROM finish();
ROLLBACK;
