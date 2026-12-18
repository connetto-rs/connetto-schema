\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(24);
\set creator '10000000-0000-7000-8000-000000000001'
\set organization '20000000-0000-7000-8000-000000000001'
\set project '40000000-0000-7000-8000-000000000001'
\set ownable '50000000-0000-7000-8000-000000000001'
\set other_ownable '50000000-0000-7000-8000-000000000002'
\set fork '60000000-0000-7000-8000-000000000001'
\set other_fork '60000000-0000-7000-8000-000000000002'
\set base '61000000-0000-7000-8000-000000000001'
\set refreshed '61000000-0000-7000-8000-000000000002'
\set other_base '61000000-0000-7000-8000-000000000003'
\set submission '62000000-0000-7000-8000-000000000001'
\set other_submission '62000000-0000-7000-8000-000000000002'
\set proposal '63000000-0000-7000-8000-000000000001'
\set second_proposal '63000000-0000-7000-8000-000000000002'
\set revision '64000000-0000-7000-8000-000000000001'
\set second_revision '64000000-0000-7000-8000-000000000002'
\set installation '90000000-0000-7000-8000-000000000001'
SELECT pg_temp.provision(:'creator');
SELECT pg_temp.namespace_of(:'creator') AS namespace \gset
SELECT pg_temp.act(:'creator');
SELECT pg_temp.found_organization(:'namespace', :'organization');
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
VALUES
  (:'namespace', :'project', 'project', :'namespace', :'organization', :'namespace', :'organization', 'organization', NULL),
  (:'namespace', :'ownable', 'ownable', :'namespace', :'organization', :'namespace', :'project', 'project', :'creator'),
  (:'namespace', :'other_ownable', 'ownable', :'namespace', :'organization', :'namespace', :'project', 'project', :'creator'),
  (:'namespace', :'fork', 'fork', :'namespace', :'organization', :'namespace', :'ownable', 'ownable', :'creator'),
  (:'namespace', :'other_fork', 'fork', :'namespace', :'organization', :'namespace', :'other_ownable', 'ownable', :'creator'),
  (:'namespace', :'base', 'savepoint', :'namespace', :'organization', :'namespace', :'fork', 'fork', NULL),
  (:'namespace', :'refreshed', 'savepoint', :'namespace', :'organization', :'namespace', :'fork', 'fork', NULL),
  (:'namespace', :'other_base', 'savepoint', :'namespace', :'organization', :'namespace', :'other_fork', 'fork', NULL),
  (:'namespace', :'submission', 'submission', :'namespace', :'organization', :'namespace', :'fork', 'fork', NULL),
  (:'namespace', :'other_submission', 'submission', :'namespace', :'organization', :'namespace', :'other_fork', 'fork', NULL),
  (:'namespace', :'proposal', 'proposal', :'namespace', :'organization', :'namespace', :'submission', 'submission', NULL),
  (:'namespace', :'second_proposal', 'proposal', :'namespace', :'organization', :'namespace', :'submission', 'submission', NULL),
  (:'namespace', :'revision', 'revision', :'namespace', :'organization', :'namespace', :'ownable', 'ownable', NULL),
  (:'namespace', :'second_revision', 'revision', :'namespace', :'organization', :'namespace', :'ownable', 'ownable', NULL);
SET CONSTRAINTS ALL IMMEDIATE;

SELECT lives_ok(format($statement$INSERT INTO savepoints (namespace_id, id, fork_namespace_id, fork_id, number) VALUES (%L, %L, %L, %L, 1), (%L, %L, %L, %L, 2), (%L, %L, %L, %L, 1)$statement$,
  :'namespace', :'base', :'namespace', :'fork', :'namespace', :'refreshed', :'namespace', :'fork', :'namespace', :'other_base', :'namespace', :'other_fork'),
  'each fork numbers its own savepoints');
SELECT throws_ok(format($statement$UPDATE savepoints SET number = 1 WHERE (namespace_id, id) = (%L, %L)$statement$, :'namespace', :'refreshed'),
  '23505', NULL, 'two savepoints of one fork never share a number');
SELECT throws_ok(format($statement$INSERT INTO savepoints (namespace_id, id, fork_namespace_id, fork_id, number) VALUES (%L, %L, %L, %L, 3)$statement$,
  :'namespace', :'submission', :'namespace', :'fork'), '23503', NULL, 'a savepoint row names a savepoint resource');
SELECT throws_ok(format($statement$UPDATE savepoints SET fork_id = %L, number = 3 WHERE (namespace_id, id) = (%L, %L)$statement$,
  :'fork', :'namespace', :'other_base'), '23503', NULL, 'a savepoint row names the fork its resource sits under');
SELECT throws_ok(format($statement$UPDATE savepoints SET number = 0 WHERE (namespace_id, id) = (%L, %L)$statement$, :'namespace', :'refreshed'),
  '23514', NULL, 'order numbers start at one');

SELECT lives_ok(format($statement$INSERT INTO proposals (namespace_id, id, submission_namespace_id, submission_id, fork_namespace_id, fork_id, number, savepoint_namespace_id, savepoint_id)
  VALUES (%L, %L, %L, %L, %L, %L, 1, %L, %L)$statement$,
  :'namespace', :'proposal', :'namespace', :'submission', :'namespace', :'fork', :'namespace', :'base'), 'a proposal names its submission and a savepoint of the same fork');
SELECT throws_ok(format($statement$INSERT INTO proposals (namespace_id, id, submission_namespace_id, submission_id, fork_namespace_id, fork_id, number, savepoint_namespace_id, savepoint_id)
  VALUES (%L, %L, %L, %L, %L, %L, 1, %L, %L)$statement$,
  :'namespace', :'second_proposal', :'namespace', :'submission', :'namespace', :'fork', :'namespace', :'refreshed'), '23505', NULL, 'two proposals of one submission never share a number');
SELECT throws_ok(format($statement$INSERT INTO proposals (namespace_id, id, submission_namespace_id, submission_id, fork_namespace_id, fork_id, number, savepoint_namespace_id, savepoint_id)
  VALUES (%L, %L, %L, %L, %L, %L, 2, %L, %L)$statement$,
  :'namespace', :'second_proposal', :'namespace', :'submission', :'namespace', :'fork', :'namespace', :'other_base'), '23503', NULL, 'a proposal never names a savepoint of another fork');
SELECT throws_ok(format($statement$INSERT INTO proposals (namespace_id, id, submission_namespace_id, submission_id, fork_namespace_id, fork_id, number, savepoint_namespace_id, savepoint_id)
  VALUES (%L, %L, %L, %L, %L, %L, 2, %L, %L)$statement$,
  :'namespace', :'second_proposal', :'namespace', :'submission', :'namespace', :'other_fork', :'namespace', :'other_base'), '23503', NULL, 'a proposal names the fork its submission sits under');
SELECT throws_ok(format($statement$INSERT INTO proposals (namespace_id, id, submission_namespace_id, submission_id, fork_namespace_id, fork_id, number, savepoint_namespace_id, savepoint_id)
  VALUES (%L, %L, %L, %L, %L, %L, 2, %L, %L)$statement$,
  :'namespace', :'second_proposal', :'namespace', :'other_submission', :'namespace', :'other_fork', :'namespace', :'other_base'), '23503', NULL, 'a proposal row names the submission its resource sits under');
SELECT throws_ok(format($statement$DELETE FROM resources WHERE (namespace_id, id) = (%L, %L)$statement$, :'namespace', :'base'),
  '23503', NULL, 'a savepoint stays while a proposal names it');
SELECT lives_ok(format($statement$DELETE FROM resources WHERE (namespace_id, id) = (%L, %L)$statement$, :'namespace', :'refreshed'),
  'a savepoint no proposal names can go');

SELECT lives_ok(format($statement$INSERT INTO revisions (namespace_id, id, root_namespace_id, root_id, number) VALUES (%L, %L, %L, %L, 1), (%L, %L, %L, %L, 2)$statement$,
  :'namespace', :'revision', :'namespace', :'ownable', :'namespace', :'second_revision', :'namespace', :'ownable'), 'a live root numbers its revisions');
SELECT throws_ok(format($statement$UPDATE revisions SET number = 1 WHERE (namespace_id, id) = (%L, %L)$statement$, :'namespace', :'second_revision'),
  '23505', NULL, 'two revisions of one root never share a number');
SELECT throws_ok(format($statement$INSERT INTO revisions (namespace_id, id, root_namespace_id, root_id, number) VALUES (%L, %L, %L, %L, 3)$statement$,
  :'namespace', :'fork', :'namespace', :'ownable'), '23503', NULL, 'a revision row names a revision resource');

PREPARE decide (UUID, UUID, UUID, UUID) AS
  INSERT INTO submission_decisions (namespace_id, id, outcome, decided_by_id, decided_by_installation_namespace_id, decided_by_installation_id,
    proposal_namespace_id, proposal_id)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), $1, 'dismissed', $2, $3, $4,
    pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '63000000-0000-7000-8000-000000000001');
SELECT throws_ok(format('EXECUTE decide(%L, NULL, NULL, NULL)', :'submission'), '23514', NULL, 'a decision names its decider');
SELECT throws_ok(format('EXECUTE decide(%L, NULL, %L, NULL)', :'submission', :'namespace'), '23514', NULL, 'a deciding installation is named whole');
SELECT throws_ok(format('EXECUTE decide(%L, %L, NULL, NULL)', :'fork', :'creator'), '23503', NULL, 'only a submission takes a decision');
SELECT lives_ok(format('EXECUTE decide(%L, NULL, %L, %L)', :'other_submission', :'namespace', :'installation'), 'an installation decides alone');
SELECT lives_ok(format('EXECUTE decide(%L, %L, %L, %L)', :'submission', :'creator', :'namespace', :'installation'), 'a delegated decider records the user and the installation');
SELECT throws_ok(format('EXECUTE decide(%L, %L, NULL, NULL)', :'submission', :'creator'), '23505', NULL, 'a submission takes one decision');
SELECT results_eq(format($query$SELECT organization_id, actor_id, operation::text, new_row ->> 'outcome' FROM audit_events
  WHERE table_name = 'submission_decisions' AND new_row ->> 'id' = %L$query$, :'submission'),
  format($expected$VALUES (%L::uuid, %L::uuid, 'INSERT', 'dismissed')$expected$, :'organization', :'creator'),
  'a decision is audited in its submission''s organization');

SELECT lives_ok(format($statement$DELETE FROM resources WHERE (namespace_id, id) = (%L, %L)$statement$, :'namespace', :'fork'), 'deleting a fork takes its copies with it');
SELECT is((SELECT count(*) FROM savepoints WHERE fork_id = :'fork') + (SELECT count(*) FROM proposals WHERE fork_id = :'fork')
  + (SELECT count(*) FROM submission_decisions WHERE id = :'submission'), 0::bigint, 'no record of a deleted fork remains');
SELECT * FROM finish();
ROLLBACK;
