\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT no_plan();

-- User 1 founds the organization. Ownable 1 lies in project 1 of folder 1, and folder 2 holds project 2.
-- User 2 is admin of project 1 and of ownable 1 and holds no role on folder 1.
\set admin '10000000-0000-7000-8000-000000000001'
\set member '10000000-0000-7000-8000-000000000002'
\set organization '20000000-0000-7000-8000-000000000001'
\set folder_1 '40000000-0000-7000-8000-000000000001'
\set folder_2 '40000000-0000-7000-8000-000000000002'
\set project_1 '50000000-0000-7000-8000-000000000001'
\set project_2 '50000000-0000-7000-8000-000000000002'
\set project_3 '50000000-0000-7000-8000-000000000003'
\set ownable '60000000-0000-7000-8000-000000000001'
\set fork '60000000-0000-7000-8000-000000000002'
\set missing 'e0000000-0000-7000-8000-000000000001'
SELECT pg_temp.provision(:'admin', :'member');
SELECT pg_temp.namespace_of(:'admin') AS namespace \gset
SELECT pg_temp.act(:'admin');
SELECT pg_temp.found_organization(:'namespace', :'organization');
SELECT pg_temp.add_member(:'namespace', :'organization', :'member');
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
VALUES
  (:'namespace', :'folder_1', 'folder', :'namespace', :'organization', :'namespace', :'organization', 'organization', NULL),
  (:'namespace', :'folder_2', 'folder', :'namespace', :'organization', :'namespace', :'organization', 'organization', NULL),
  (:'namespace', :'project_1', 'project', :'namespace', :'organization', :'namespace', :'folder_1', 'folder', NULL),
  (:'namespace', :'project_2', 'project', :'namespace', :'organization', :'namespace', :'folder_2', 'folder', NULL),
  (:'namespace', :'project_3', 'project', :'namespace', :'organization', :'namespace', :'folder_2', 'folder', NULL),
  (:'namespace', :'ownable', 'ownable', :'namespace', :'organization', :'namespace', :'project_1', 'project', :'admin'),
  (:'namespace', :'fork', 'fork', :'namespace', :'organization', :'namespace', :'ownable', 'ownable', :'member');
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
VALUES (:'namespace', :'project_1', 'project', :'namespace', :'organization', :'member', 'admin'),
  (:'namespace', :'ownable', 'ownable', :'namespace', :'organization', :'member', 'admin'),
  (:'namespace', :'folder_2', 'folder', :'namespace', :'organization', :'member', 'writer');
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;
CREATE FUNCTION pg_temp.move(resource UUID, parent UUID) RETURNS TEXT LANGUAGE plpgsql AS $$
DECLARE
  moved BIGINT;
BEGIN
  UPDATE resources SET parent_id = move.parent WHERE id = move.resource;
  GET DIAGNOSTICS moved = ROW_COUNT;
  RETURN moved::TEXT;
EXCEPTION WHEN OTHERS THEN
  RETURN SQLSTATE || ' ' || SQLERRM;
END
$$;
GRANT EXECUTE ON FUNCTION pg_temp.move(UUID, UUID) TO authenticated;

-- Archiving asks only for the resource, a move also for both of its parents.
SELECT pg_temp.act(:'member');
SET ROLE authenticated;
SELECT lives_ok(format('UPDATE resources SET archived_at = now() WHERE id = %L', :'project_1'), 'an admin of a project without a role on its folder archives it');
SELECT lives_ok(format('UPDATE resources SET archived_at = NULL WHERE id = %L', :'project_1'), 'and restores it');
SELECT is(pg_temp.move(:'project_1', :'folder_2'), '42501 resource ' || :'project_1' || ' may not move to that parent', 'and cannot move it');
RESET ROLE;
UPDATE user_grants SET role = 'admin' WHERE resource_id = :'folder_2' AND user_id = :'member';
SET ROLE authenticated;
SELECT matches(pg_temp.move(:'project_1', :'folder_2'), '^42501 ', 'admin of the destination alone cannot move a project');
RESET ROLE;
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
VALUES (:'namespace', :'folder_1', 'folder', :'namespace', :'organization', :'member', 'writer');
SET ROLE authenticated;
SELECT matches(pg_temp.move(:'project_1', :'folder_2'), '^42501 ', 'a writer of the source cannot move a project');
RESET ROLE;
UPDATE user_grants SET role = 'admin' WHERE resource_id = :'folder_1' AND user_id = :'member';
SET ROLE authenticated;
SELECT is(pg_temp.move(:'project_1', :'folder_2'), '1', 'an admin of both folders moves a project');
SELECT is(pg_temp.move(:'project_1', :'folder_1'), '1', 'and moves it back');
RESET ROLE;
DELETE FROM user_grants WHERE resource_id IN (:'folder_1', :'folder_2') AND user_id = :'member';

-- An ownable needs the writer role on both projects.
SET ROLE authenticated;
SELECT is(pg_temp.move(:'ownable', :'project_2'), pg_temp.move(:'ownable', :'missing'), 'a hidden destination fails like a missing one');
SELECT matches(pg_temp.move(:'ownable', :'project_2'), '^42501 ', 'and is refused');
RESET ROLE;
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
VALUES (:'namespace', :'project_2', 'project', :'namespace', :'organization', :'member', 'reader');
SET ROLE authenticated;
SELECT matches(pg_temp.move(:'ownable', :'project_2'), '^42501 ', 'a reader of the destination cannot move an ownable there');
RESET ROLE;
UPDATE user_grants SET role = 'writer' WHERE resource_id = :'project_2' AND user_id = :'member';
SET ROLE authenticated;
SELECT is(pg_temp.move(:'ownable', :'project_2'), '1', 'a writer of both projects moves an ownable it administers');

-- Other kinds stay where they are.
SELECT isnt(pg_temp.move(:'fork', :'project_2'), '1', 'the author of a fork cannot move it');
RESET ROLE;
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT matches(pg_temp.move(:'organization', :'folder_1'), '^42501 ', 'an organization cannot move');
SELECT isnt(pg_temp.move(:'fork', :'project_2'), '1', 'an organization admin cannot move a fork');
RESET ROLE;
SELECT results_eq(format('SELECT id, parent_id FROM resources WHERE id IN (%L, %L) ORDER BY id', :'organization', :'fork'),
  format('VALUES (%L::UUID, NULL::UUID), (%L, %L)', :'organization', :'fork', :'ownable'), 'the organization and the fork keep their parents');

-- One update may hold a move with an archive or a restore.
SET ROLE authenticated;
SELECT lives_ok(format('UPDATE resources SET parent_id = %L, archived_at = now() WHERE id = %L', :'project_3', :'ownable'), 'one update moves and archives an ownable');
SELECT matches(pg_temp.move(:'ownable', :'project_1'), '^42501 ', 'an archived ownable cannot move');
SELECT throws_ok(format('UPDATE resources SET parent_id = %L, archived_at = now() WHERE id = %L', :'project_1', :'ownable'), '42501', NULL, 'nor when the update archives it again');
SELECT lives_ok(format('UPDATE resources SET parent_id = %L, archived_at = NULL WHERE id = %L', :'project_1', :'ownable'), 'one update restores and moves it');
SELECT lives_ok(format('UPDATE resources SET archived_at = now() WHERE id = %L', :'folder_2'), 'folder 2 is archived');
SELECT matches(pg_temp.move(:'ownable', :'project_2'), '^42501 ', 'an ownable cannot move below an archived folder');
SELECT is(pg_temp.move(:'project_2', :'folder_1'), '0', 'a project cannot leave an archived folder');
SELECT lives_ok('SET CONSTRAINTS ALL IMMEDIATE', 'the moves satisfy the keys of the tree');
SET CONSTRAINTS ALL DEFERRED;
RESET ROLE;

-- The server's own roles move past the move rules.
SELECT is(pg_temp.move(:'ownable', :'project_3'), '1', 'a superuser moves an ownable below an archived folder');
SELECT results_eq(format('SELECT parent_id, parent_archived FROM resources WHERE id = %L', :'ownable'),
  format('VALUES (%L::UUID, TRUE)', :'project_3'), 'and the ownable copies the archive state of its parent');
SET CONSTRAINTS ALL IMMEDIATE;
SELECT * FROM finish();
ROLLBACK;
