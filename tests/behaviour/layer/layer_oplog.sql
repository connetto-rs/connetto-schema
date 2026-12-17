\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
SELECT no_plan();

SET ROLE connetto_log_service;
SELECT throws_ok($$INSERT INTO connetto_oplog_entries (major, commit_lsn, xid, ordinal, table_name, op, pk, is_tombstone, event, payload)
    VALUES (17, 1, 1, 0, 'resources', 'insert', '\x01', false, '\x02', '\x03')$$, '23514', NULL, 'a major appends only once its partitions exist');
RESET ROLE;
\set major 17
\ir ../../../layers/connetto/privileged/add-major.sql
\set major 18
\ir ../../../layers/connetto/privileged/add-major.sql
\ir ../../../layers/connetto/privileged/add-major.sql
SET ROLE connetto_log_service;

INSERT INTO connetto_oplog_entries (major, commit_lsn, xid, ordinal, table_name, op, pk, is_tombstone, event, payload)
  VALUES (17, 100, 5, 0, 'resources', 'insert', '\x01', false, '\x02', '\x03'),
         (17, 100, 5, 1, 'resources', 'update', '\x01', false, '\x02', '\x03'),
         (18, 100, 5, 0, 'resources', 'insert', '\x01', false, '\x02', '\x03');
INSERT INTO connetto_oplog_entries (major, commit_lsn, xid, ordinal, table_name, op, pk, is_tombstone, event, payload)
  VALUES (17, 100, 5, 0, 'resources', 'insert', '\x01', false, '\x02', '\x03') ON CONFLICT (major, commit_lsn, xid, ordinal) DO NOTHING;
INSERT INTO connetto_oplog_commits (major, commit_lsn, xid, end_lsn) VALUES (17, 100, 5, 120), (18, 100, 5, 120);
INSERT INTO connetto_oplog_commits (major, commit_lsn, xid, end_lsn) VALUES (17, 200, 6, 220)
  ON CONFLICT (major) DO UPDATE SET commit_lsn = EXCLUDED.commit_lsn, xid = EXCLUDED.xid, end_lsn = EXCLUDED.end_lsn
  WHERE connetto_oplog_commits.end_lsn < EXCLUDED.end_lsn;
INSERT INTO connetto_oplog_xids (major, xid, commit_lsn) VALUES (17, 5, 100), (18, 5, 100);
INSERT INTO connetto_oplog_refusals (major, table_name) VALUES (17, 'teams');
INSERT INTO connetto_oplog_rules (major, table_name, fingerprint) VALUES (17, 'resources', 'f1'), (18, 'resources', 'f2');
LOCK TABLE connetto_oplog_entries IN SHARE ROW EXCLUSIVE MODE;
SELECT results_eq('SELECT major, count(*) FROM connetto_oplog_entries GROUP BY major ORDER BY major', $$VALUES (17::BIGINT, 2::BIGINT), (18, 1::BIGINT)$$,
  'each major keeps its own history');
SELECT results_eq('SELECT major, end_lsn FROM connetto_oplog_commits ORDER BY major', $$VALUES (17::BIGINT, 220::BIGINT), (18, 120::BIGINT)$$,
  'each major records its own last commit');
SELECT throws_ok($$INSERT INTO connetto_oplog_commits (major, commit_lsn, xid, end_lsn) VALUES (17, 1, 1, 1)$$, '23505', NULL,
  'a major records one last commit');
DELETE FROM connetto_oplog_entries WHERE major = 17 AND (commit_lsn, xid, ordinal) <= (100, 5, 0);
SELECT is((SELECT count(*) FROM connetto_oplog_entries WHERE major = 17), 1::bigint, 'the log service prunes a major''s history');
SELECT throws_ok('SELECT * FROM connetto_oplog_entries_17', '42501', NULL, 'a partition is reached only through its family');
SELECT throws_ok('TRUNCATE connetto_oplog_entries', '42501', NULL, 'the log service cannot truncate the whole family');

RESET ROLE;
\set major 17
\ir ../../../layers/connetto/privileged/drop-major.sql
\ir ../../../layers/connetto/privileged/drop-major.sql
SET ROLE connetto_log_service;
SELECT results_eq('SELECT major FROM connetto_oplog_entries', $$VALUES (18::BIGINT)$$, 'dropping one major keeps the other''s history');
SELECT results_eq('SELECT major FROM connetto_oplog_rules', $$VALUES (18::BIGINT)$$, 'dropping one major keeps the other''s rules');
SELECT is_empty('SELECT FROM connetto_oplog_refusals', 'dropping a major drops its refusals');
SELECT throws_ok('SELECT * FROM connetto_policy_changes', '42501', NULL, 'the log service never reads the policy marker');
RESET ROLE;

SELECT is((SELECT count(*) FROM connetto_policy_changes), 1::bigint, 'dropping a major keeps the policy marker');
SELECT ok(relation.relrowsecurity AND relation.relforcerowsecurity AND relation.relowner = 'connetto_layer_owner'::regrole,
  'row security is forced on partition ' || relation.relname)
FROM pg_inherits JOIN pg_class relation ON relation.oid = inhrelid
WHERE inhparent IN ('connetto_oplog_entries'::regclass, 'connetto_oplog_commits'::regclass, 'connetto_oplog_xids'::regclass,
  'connetto_oplog_refusals'::regclass, 'connetto_oplog_rules'::regclass);
SELECT is((SELECT count(*) FROM pg_inherits WHERE inhparent IN ('connetto_oplog_entries'::regclass, 'connetto_oplog_commits'::regclass,
  'connetto_oplog_xids'::regclass, 'connetto_oplog_refusals'::regclass, 'connetto_oplog_rules'::regclass)), 5::bigint,
  'one major leaves five partitions');
SELECT ok(NOT has_table_privilege(kind, inhrelid, 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE'), format('%s cannot reach %s', kind, inhrelid::regclass))
FROM pg_inherits CROSS JOIN unnest(ARRAY['anon', 'authenticated', 'bot', 'bot_installation', 'delegated', 'connetto_sync_service', 'connetto_log_service']) AS kinds(kind)
WHERE inhparent = 'connetto_oplog_entries'::regclass;

SELECT * FROM finish();
ROLLBACK;
