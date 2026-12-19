\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(25);
\set admin '10000000-0000-7000-8000-000000000001'
\set author '10000000-0000-7000-8000-000000000002'
\set recipient '10000000-0000-7000-8000-000000000003'
\set stranger '10000000-0000-7000-8000-000000000004'
\set organization '20000000-0000-7000-8000-000000000001'
\set project '40000000-0000-7000-8000-000000000001'
\set ownable '50000000-0000-7000-8000-000000000001'
\set fork '60000000-0000-7000-8000-000000000001'
\set other_fork '60000000-0000-7000-8000-000000000002'
\set bot_fork '60000000-0000-7000-8000-000000000003'
\set base '61000000-0000-7000-8000-000000000001'
\set refreshed '61000000-0000-7000-8000-000000000002'
\set submission '62000000-0000-7000-8000-000000000001'
\set proposal '63000000-0000-7000-8000-000000000001'
\set revision '64000000-0000-7000-8000-000000000001'
\set installation '90000000-0000-7000-8000-000000000001'
SELECT pg_temp.provision(:'admin', :'author', :'recipient', :'stranger');
SELECT pg_temp.namespace_of(:'admin') AS namespace \gset
SELECT pg_temp.act(:'admin');
SELECT pg_temp.found_organization(:'namespace', :'organization');
SELECT pg_temp.add_member(:'namespace', :'organization', :'author');
SELECT pg_temp.add_member(:'namespace', :'organization', :'recipient');
SELECT pg_temp.add_member(:'namespace', :'organization', :'stranger');
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
VALUES
  (:'namespace', :'project', 'project', :'namespace', :'organization', :'namespace', :'organization', 'organization', NULL),
  (:'namespace', :'ownable', 'ownable', :'namespace', :'organization', :'namespace', :'project', 'project', :'admin'),
  (:'namespace', :'fork', 'fork', :'namespace', :'organization', :'namespace', :'ownable', 'ownable', :'author'),
  (:'namespace', :'other_fork', 'fork', :'namespace', :'organization', :'namespace', :'ownable', 'ownable', :'recipient'),
  (:'namespace', :'base', 'savepoint', :'namespace', :'organization', :'namespace', :'fork', 'fork', NULL),
  (:'namespace', :'refreshed', 'savepoint', :'namespace', :'organization', :'namespace', :'fork', 'fork', NULL),
  (:'namespace', :'submission', 'submission', :'namespace', :'organization', :'namespace', :'fork', 'fork', NULL),
  (:'namespace', :'proposal', 'proposal', :'namespace', :'organization', :'namespace', :'submission', 'submission', NULL),
  (:'namespace', :'revision', 'revision', :'namespace', :'organization', :'namespace', :'ownable', 'ownable', NULL);
INSERT INTO savepoints (namespace_id, id, fork_namespace_id, fork_id, number)
VALUES (:'namespace', :'base', :'namespace', :'fork', 1), (:'namespace', :'refreshed', :'namespace', :'fork', 2);
INSERT INTO proposals (namespace_id, id, submission_namespace_id, submission_id, fork_namespace_id, fork_id, number, savepoint_namespace_id, savepoint_id)
VALUES (:'namespace', :'proposal', :'namespace', :'submission', :'namespace', :'fork', 1, :'namespace', :'base');
INSERT INTO revisions (namespace_id, id, root_namespace_id, root_id, number) VALUES (:'namespace', :'revision', :'namespace', :'ownable', 1);
INSERT INTO submission_decisions (namespace_id, id, outcome, decided_by_id, proposal_namespace_id, proposal_id)
VALUES (:'namespace', :'submission', 'dismissed', :'recipient', :'namespace', :'proposal');
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
VALUES (:'namespace', :'organization', 'organization', :'namespace', :'organization', :'author', 'reader'),
  (:'namespace', :'ownable', 'ownable', :'namespace', :'organization', :'recipient', 'reader');
SET CONSTRAINTS ALL IMMEDIATE;
CREATE FUNCTION pg_temp.affected_rows(statement TEXT) RETURNS BIGINT LANGUAGE plpgsql AS $$
DECLARE
  affected_count BIGINT;
BEGIN
  EXECUTE statement;
  GET DIAGNOSTICS affected_count = ROW_COUNT;
  RETURN affected_count;
END
$$;
GRANT EXECUTE ON FUNCTION pg_temp.affected_rows(TEXT) TO authenticated, bot_installation;
CREATE TEMP VIEW visible_copies WITH (security_invoker = true) AS
SELECT id FROM resources WHERE kind NOT IN ('organization', 'folder', 'project', 'ownable')
UNION ALL SELECT id FROM savepoints
UNION ALL SELECT id FROM proposals
UNION ALL SELECT id FROM revisions
UNION ALL SELECT id FROM submission_decisions;
GRANT SELECT ON visible_copies TO authenticated, bot_installation;

SELECT results_eq(format($query$SELECT user_id, role::text FROM user_grants WHERE resource_id = %L$query$, :'fork'),
  format($expected$VALUES (%L::uuid, 'admin')$expected$, :'author'), 'a fork''s creator administers it');

SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT bag_eq('SELECT id FROM visible_copies',
  format('VALUES (%L::uuid), (%L), (%L), (%L), (%L), (%L), (%L), (%L), (%L), (%L), (%L)', :'fork', :'base', :'refreshed', :'submission', :'proposal',
    :'revision', :'base', :'refreshed', :'proposal', :'revision', :'submission'),
  'a fork''s creator reads its fork, its copies and the root''s revisions, never another user''s fork');
SELECT is(pg_temp.affected_rows(format($statement$UPDATE resources SET archived_at = now() WHERE id = %L$statement$, :'proposal')), 0::bigint,
  'a fork admin never changes a proposal');
SELECT throws_ok(format($statement$INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
  VALUES (%L, %L, 'proposal', %L, %L, %L, 'reader')$statement$, :'namespace', :'proposal', :'namespace', :'organization', :'recipient'),
  '42501', NULL, 'a fork admin never grants on a proposal');
SELECT lives_ok(format($statement$INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
  VALUES (%L, %L, 'submission', %L, %L, %L, 'reader'), (%L, %L, 'submission', %L, %L, %L, 'reader')$statement$,
  :'namespace', :'submission', :'namespace', :'organization', :'recipient', :'namespace', :'submission', :'namespace', :'organization', :'stranger'),
  'a fork admin names recipients with ordinary grants on its submission');
RESET ROLE;

SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT bag_eq('SELECT id FROM visible_copies', format('VALUES (%L::uuid), (%L)', :'revision', :'revision'),
  'an organization admin reads revisions but no private fork');
SELECT is_empty(format($query$SELECT 1 FROM user_grants WHERE resource_id IN (%L, %L)$query$, :'fork', :'submission'),
  'an organization admin sees no grant on a private fork or its submission');
SELECT is(pg_temp.affected_rows(format($statement$UPDATE resources SET archived_at = now() WHERE id = %L$statement$, :'fork')), 0::bigint,
  'an organization admin never archives a private fork');
SELECT is_empty(format($query$SELECT 1 FROM audit_events WHERE resource_id IN (%L, %L)$query$, :'fork', :'submission'),
  'an organization admin sees no event of a fork it cannot read');
SELECT isnt_empty(format($query$SELECT 1 FROM audit_events WHERE resource_id = %L$query$, :'ownable'),
  'an organization admin still sees the events of a live root');
RESET ROLE;

SELECT pg_temp.act(:'recipient');
SET ROLE authenticated;
SELECT bag_eq('SELECT id FROM visible_copies',
  format('VALUES (%L::uuid), (%L), (%L), (%L), (%L), (%L), (%L), (%L), (%L)', :'other_fork', :'submission', :'proposal', :'base', :'revision',
    :'base', :'proposal', :'revision', :'submission'),
  'a recipient reads the submission, its decision, its proposals and the savepoint they name, never the fork or its other savepoints');
SELECT results_eq(format($query$SELECT resource_id FROM user_grants WHERE user_id = %L ORDER BY resource_id$query$, :'recipient'),
  format($expected$VALUES (%L::uuid), (%L), (%L)$expected$, :'ownable', :'other_fork', :'submission'),
  'a recipient reads the grant naming it');
RESET ROLE;

SELECT pg_temp.act(:'stranger');
SET ROLE authenticated;
SELECT is_empty('SELECT id FROM visible_copies', 'a recipient who cannot read the live root reads no copy');
SELECT is_empty(format($query$SELECT 1 FROM user_grants WHERE user_id = %L$query$, :'stranger'),
  'a recipient who cannot read the live root sees no grant naming it');
RESET ROLE;
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
VALUES (:'namespace', :'ownable', 'ownable', :'namespace', :'organization', :'stranger', 'reader');
SET ROLE authenticated;
SELECT set_eq(format($query$SELECT resource_id FROM user_grants WHERE user_id = %L$query$, :'stranger'),
  format('VALUES (%L::uuid), (%L)', :'ownable', :'submission'), 'reading the live root again brings the grant back');
RESET ROLE;

SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT lives_ok(format($statement$UPDATE resources SET writers_can_share = TRUE WHERE id = %L$statement$, :'fork'), 'a fork admin lets writers share it');
SELECT lives_ok(format($statement$INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
  VALUES (%L, %L, 'fork', %L, %L, %L, 'writer'), (%L, %L, 'fork', %L, %L, %L, 'reader')$statement$,
  :'namespace', :'fork', :'namespace', :'organization', :'recipient', :'namespace', :'fork', :'namespace', :'organization', :'admin'),
  'a fork admin invites collaborators');
RESET ROLE;
SELECT pg_temp.act(:'recipient');
SET ROLE authenticated;
SELECT lives_ok(format($statement$INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
  VALUES (%L, %L, 'fork', %L, %L, %L, 'reader')$statement$, :'namespace', :'fork', :'namespace', :'organization', :'stranger'),
  'a writer of a sharing fork invites collaborators');
RESET ROLE;

SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT isnt_empty(format($query$SELECT 1 FROM audit_events WHERE resource_id = %L$query$, :'fork'),
  'an organization admin reading a fork sees its events');
RESET ROLE;
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT is(pg_temp.affected_rows(format($statement$DELETE FROM resources WHERE id = %L$statement$, :'fork')), 1::bigint,
  'a fork''s creator deletes it');
RESET ROLE;
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT is_empty(format($query$SELECT 1 FROM audit_events WHERE resource_id IN (%L, %L)$query$, :'fork', :'submission'),
  'deleting a fork hides its events');
RESET ROLE;

SET CONSTRAINTS ALL DEFERRED;
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name)
VALUES (:'namespace', :'organization', :'namespace', :'organization', 'suggesting app');
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
VALUES (:'namespace', :'organization', :'namespace', :'organization', 1);
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
VALUES (:'namespace', :'installation', :'namespace', :'organization', :'namespace', :'organization', 1);
SET CONSTRAINTS ALL IMMEDIATE;
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role)
VALUES (:'namespace', :'installation', :'namespace', :'organization', 'organization', 'reader'),
  (:'namespace', :'installation', :'namespace', :'organization', 'ownable', 'reader');
INSERT INTO grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role)
VALUES (:'namespace', :'organization', 'organization', :'namespace', :'organization', :'namespace', :'installation', 'installation', 'reader');
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind,
  created_by_installation_namespace_id, created_by_installation_id)
VALUES (:'namespace', :'bot_fork', 'fork', :'namespace', :'organization', :'namespace', :'ownable', 'ownable', :'namespace', :'installation');
SELECT results_eq(format($query$SELECT grantee_id, role::text FROM grants WHERE resource_id = %L$query$, :'bot_fork'),
  format($expected$VALUES (%L::uuid, 'admin')$expected$, :'installation'), 'an installation creating a fork alone administers it');
SELECT pg_temp.act(NULL);
SELECT set_config('app.app_namespace_id', :'namespace', false), set_config('app.app_id', :'organization', false),
  set_config('app.installation_namespace_id', :'namespace', false), set_config('app.installation_id', :'installation', false),
  set_config('app.bot_list', 'resources:read,resources:delete', false);
SET ROLE bot_installation;
SELECT bag_eq('SELECT id FROM visible_copies', format('VALUES (%L::uuid), (%L)', :'bot_fork', :'revision'),
  'an installation''s ownable cap covers the copies of those ownables');
SELECT is(pg_temp.affected_rows(format($statement$DELETE FROM resources WHERE id = %L$statement$, :'bot_fork')), 0::bigint,
  'an ownable reader cap keeps an installation from deleting its own fork');
RESET ROLE;
UPDATE installation_permissions SET max_role = 'admin' WHERE kind = 'ownable';
SET ROLE bot_installation;
SELECT is(pg_temp.affected_rows(format($statement$DELETE FROM resources WHERE id = %L$statement$, :'bot_fork')), 1::bigint,
  'an ownable admin cap lets an installation delete its own fork');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
