\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
SELECT no_plan();

RESET ROLE;
\set major 17
\ir ../../../layers/connetto/privileged/add-major.sql
\set major 18
\ir ../../../layers/connetto/privileged/add-major.sql
SET ROLE connetto_log_service;

-- A first install stores the receipt, the major's commit row and its marker in one transaction, as each later receipt does.
INSERT INTO connetto_oplog_commits (major, commit_lsn, xid, end_lsn) VALUES (17, 100, 5, 120), (18, 100, 5, 120);
INSERT INTO connetto_oplog_xids (major, xid, commit_lsn) VALUES (17, 5, 100), (18, 5, 100);
INSERT INTO connetto_durable_receipts (major, revision, commit_lsn, xid, checkpoint, source, authority)
  VALUES (17, 0, 100, 5, '\x01', '\x02', '\x03'), (18, 0, 100, 5, '\x01', '\x02', '\x03');
UPDATE connetto_oplog_commits SET first_receipt = true;
SELECT results_eq('SELECT major, first_receipt FROM connetto_oplog_commits ORDER BY major', $$VALUES (17::BIGINT, true), (18, true)$$,
  'the log service marks each major''s first receipt on its commit row');

UPDATE connetto_durable_receipts SET revision = 1, checkpoint = '\x04', operation = '{"Register": {"instance": 1}}' WHERE revision = 0;
INSERT INTO connetto_durable_instances (major, instance, owner, name, query, binds, alert, tables)
  VALUES (17, 1, '10000000-0000-7000-8000-000000000001', 'unread', 'SELECT id FROM resources', '[]', '{}', '{resources}'),
         (18, 1, '10000000-0000-7000-8000-000000000001', 'unread', 'SELECT id FROM resources', '[]', '{}', '{resources}');
INSERT INTO connetto_durable_receipts (major, revision, commit_lsn, xid, checkpoint, operation, source, authority)
  VALUES (17, 2, 200, 6, '\x05', '"Source"', '\x02', '\x03')
  ON CONFLICT (major) DO UPDATE SET revision = EXCLUDED.revision, commit_lsn = EXCLUDED.commit_lsn, xid = EXCLUDED.xid,
    checkpoint = EXCLUDED.checkpoint, operation = EXCLUDED.operation, source = EXCLUDED.source, authority = EXCLUDED.authority;
UPDATE connetto_oplog_commits SET commit_lsn = 200, xid = 6, end_lsn = 220 WHERE major = 17;
INSERT INTO connetto_oplog_xids (major, xid, commit_lsn) VALUES (17, 6, 200);
INSERT INTO connetto_durable_unread_changes (major, instance, commit_lsn, xid) VALUES (17, 1, 200, 6), (18, 1, 100, 5);
INSERT INTO connetto_durable_notified_changes (major, instance, notified_lsn, notified_xid) VALUES (17, 1, 200, 6), (18, 1, 100, 5);
INSERT INTO connetto_durable_unread_changes (major, instance, commit_lsn, xid) VALUES (17, 1, 300, 7)
  ON CONFLICT (major, instance) DO UPDATE SET commit_lsn = EXCLUDED.commit_lsn, xid = EXCLUDED.xid;
INSERT INTO connetto_durable_failures (major, instance, at_lsn, at_xid, last_valid_lsn, last_valid_xid, cause)
  VALUES (17, 1, 300, 7, 200, 6, '{"Capacity": {"quota": 64}}'), (18, 1, 100, 5, 100, 5, '{"Capacity": {"quota": 64}}');
UPDATE connetto_durable_instances SET tables = '{resources,teams}' WHERE major = 17;
SELECT results_eq('SELECT major, revision, commit_lsn FROM connetto_durable_receipts ORDER BY major',
  $$VALUES (17::BIGINT, 2::BIGINT, 200::BIGINT), (18, 1::BIGINT, 100::BIGINT)$$, 'each major keeps its own receipt');
SELECT results_eq('SELECT commit_lsn FROM connetto_durable_unread_changes WHERE major = 17', $$VALUES (300::BIGINT)$$,
  'a newer change replaces a query''s unread one');
SELECT results_eq('SELECT major, notified_lsn, notified_xid FROM connetto_durable_notified_changes ORDER BY major',
  $$VALUES (17::BIGINT, 200::BIGINT, 6::BIGINT), (18, 100, 5)$$, 'a newer change leaves the notified one as it was');
INSERT INTO connetto_durable_notified_changes (major, instance, notified_lsn, notified_xid)
  SELECT major, instance, commit_lsn, xid FROM connetto_durable_unread_changes WHERE major = 17 FOR KEY SHARE
  ON CONFLICT (major, instance) DO UPDATE SET notified_lsn = EXCLUDED.notified_lsn, notified_xid = EXCLUDED.notified_xid;
SELECT results_eq('SELECT notified_lsn, notified_xid FROM connetto_durable_notified_changes WHERE major = 17', $$VALUES (300::BIGINT, 7::BIGINT)$$,
  'a later wake moves the notified change forward');

SELECT throws_ok($$INSERT INTO connetto_durable_receipts (major, revision, commit_lsn, xid, checkpoint, source, authority)
    VALUES (17, 0, 1, 1, '\x01', '\x02', '\x03')$$, '23505', NULL, 'a major keeps one receipt');
SELECT throws_ok($$INSERT INTO connetto_durable_receipts (major, revision, commit_lsn, xid, checkpoint, source, authority)
    VALUES (19, 0, 1, 1, '\x01', '\x02', '\x03')$$, '23514', NULL, 'a major stores a receipt only once its partitions exist');
SELECT throws_ok($$INSERT INTO connetto_durable_unread_changes (major, instance, commit_lsn, xid) VALUES (17, 2, 1, 1)$$, '23503', NULL,
  'unread changes belong to an admitted query');
SELECT throws_ok($$INSERT INTO connetto_durable_notified_changes (major, instance, notified_lsn, notified_xid) VALUES (17, 2, 1, 1)$$, '23503', NULL,
  'a notified change belongs to an unread one');
SELECT throws_ok('UPDATE connetto_durable_notified_changes SET notified_xid = NULL', '23502', NULL, 'a notified change has a whole position');
SELECT throws_ok('DELETE FROM connetto_durable_notified_changes', '42501', NULL, 'the log service never deletes a notified change alone');
SELECT throws_ok($$INSERT INTO connetto_durable_failures (major, instance, at_lsn, at_xid, last_valid_lsn, last_valid_xid, cause)
    VALUES (18, 2, 1, 1, 1, 1, '{}')$$, '23503', NULL, 'failures belong to an admitted query');
SELECT throws_ok($$INSERT INTO connetto_durable_instances (major, instance, owner, name, query, binds, alert, tables)
    VALUES (17, 2, '10000000-0000-7000-8000-000000000001', '', 'SELECT id FROM resources', '[]', '{}', '{resources}')$$, '23514', NULL,
  'a query has a name');
SELECT throws_ok($$INSERT INTO connetto_durable_instances (major, instance, owner, name, query, binds, alert, tables)
    VALUES (17, 2, '10000000-0000-7000-8000-000000000001', 'long', repeat('x', 65537), '[]', '{}', '{resources}')$$, '23514', NULL,
  'a query''s SQL is bounded');
SELECT throws_ok('UPDATE connetto_durable_retirements SET retired_at = now()', '42501', NULL, 'the retirement time stays the database''s');
SELECT throws_ok($$UPDATE connetto_durable_retirements SET cause = 'expired'$$, '22P02', NULL,
  'a retirement cause is one the engine names');
SELECT throws_ok($$UPDATE connetto_durable_failures SET cause = '{}'$$, '42501', NULL, 'a failure is final');
SELECT throws_ok('UPDATE connetto_durable_instances SET registered_at = now()', '42501', NULL, 'the admission time stays the database''s');
SELECT throws_ok($$UPDATE connetto_durable_instances SET owner = '10000000-0000-7000-8000-000000000002'$$, '42501', NULL,
  'a query keeps its owner');
SELECT throws_ok('DELETE FROM connetto_durable_instances', '42501', NULL, 'a retired query stays listed');
SELECT throws_ok('DELETE FROM connetto_durable_receipts', '42501', NULL, 'the log service never deletes a receipt');
SELECT throws_ok('TRUNCATE connetto_durable_receipts', '42501', NULL, 'the log service cannot truncate the receipts');
SELECT throws_ok('SELECT * FROM connetto_durable_receipts_17', '42501', NULL, 'a receipt partition is reached only through its family');

DELETE FROM connetto_durable_unread_changes WHERE major = 17;
SELECT results_eq('SELECT major FROM connetto_durable_notified_changes', $$VALUES (18::BIGINT)$$,
  'acknowledging a change deletes its notified one');
DELETE FROM connetto_durable_failures WHERE major = 17;
SELECT results_eq($$INSERT INTO connetto_durable_retirements (major, instance, cause)
    SELECT major, instance, 'policies_changed' FROM connetto_durable_instances instance
    WHERE major = 17 AND NOT EXISTS (
      SELECT FROM connetto_durable_retirements retirement WHERE (retirement.major, retirement.instance) = (instance.major, instance.instance))
    RETURNING instance, (SELECT owner FROM connetto_durable_instances instance
      WHERE (instance.major, instance.instance) = (connetto_durable_retirements.major, connetto_durable_retirements.instance)), retired_at = now()$$,
  $$VALUES (1::BIGINT, '10000000-0000-7000-8000-000000000001'::UUID, true)$$,
  'retiring a query stamps its time and answers its owner');

INSERT INTO connetto_durable_retirements (major, instance, cause) VALUES (18, 1, 'released');
SELECT throws_ok('DELETE FROM connetto_durable_retirements', '42501', NULL, 'retirements stay listed');
SELECT throws_ok($$INSERT INTO connetto_durable_retirements (major, instance, cause) VALUES (17, 2, 'released')$$, '23503', NULL,
  'retirements belong to an admitted query');
SELECT throws_ok($$INSERT INTO connetto_durable_retirements (major, instance, retired_at, cause) VALUES (17, 1, now(), 'released')$$,
  '42501', NULL, 'the service cannot supply a retirement time');
SELECT lives_ok($$UPDATE connetto_durable_retirements SET cause = 'replaced' WHERE major = 18$$, 'the service can revise a retirement cause');
RESET ROLE;
\set major 18
\ir ../../../layers/connetto/privileged/drop-major.sql
SET ROLE connetto_log_service;
SELECT results_eq('SELECT major FROM connetto_durable_retirements', $$VALUES (17::BIGINT)$$, 'dropping one major keeps the other retirements');
SELECT results_eq('SELECT major FROM connetto_durable_receipts', $$VALUES (17::BIGINT)$$, 'dropping one major keeps the other''s receipt');
SELECT results_eq('SELECT major FROM connetto_durable_instances', $$VALUES (17::BIGINT)$$, 'dropping one major keeps the other''s queries');
SELECT is_empty('SELECT FROM connetto_durable_unread_changes UNION ALL SELECT FROM connetto_durable_notified_changes
    UNION ALL SELECT FROM connetto_durable_failures', 'dropping a major drops its unread and notified changes and failures');
SELECT results_eq('SELECT major, first_receipt FROM connetto_oplog_commits', $$VALUES (17::BIGINT, true)$$,
  'dropping one major drops its marker and keeps the other''s');

RESET ROLE;
\set major 18
\ir ../../../layers/connetto/privileged/add-major.sql
SET ROLE connetto_log_service;
SELECT is_empty('SELECT FROM connetto_durable_retirements WHERE major = 18', 'a reprovisioned major starts with no retirements');
SELECT is_empty('SELECT FROM connetto_durable_receipts WHERE major = 18', 'a reprovisioned major starts with no receipt');
SELECT is_empty('SELECT FROM connetto_oplog_commits WHERE major = 18 AND first_receipt', 'a reprovisioned major starts with no marker');
INSERT INTO connetto_durable_instances (major, instance, owner, name, query, binds, alert, tables)
  VALUES (18, 1, '10000000-0000-7000-8000-000000000003', 'unread', 'SELECT id FROM resources', '[]', '{}', '{resources}');
SELECT is((SELECT owner FROM connetto_durable_instances WHERE major = 18), '10000000-0000-7000-8000-000000000003'::UUID,
  'a reprovisioned major reuses instance identifiers');
RESET ROLE;

SELECT ok(relation.relrowsecurity AND relation.relforcerowsecurity AND relation.relowner = 'connetto_layer_owner'::regrole,
  'row security is forced on partition ' || relation.relname)
FROM pg_inherits JOIN pg_class relation ON relation.oid = inhrelid
WHERE inhparent IN ('connetto_durable_receipts'::regclass, 'connetto_durable_instances'::regclass, 'connetto_durable_retirements'::regclass, 'connetto_durable_unread_changes'::regclass,
  'connetto_durable_notified_changes'::regclass, 'connetto_durable_failures'::regclass);
SELECT ok(NOT has_table_privilege(kind, inhrelid, 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE'), format('%s cannot reach %s', kind, inhrelid::regclass))
FROM pg_inherits CROSS JOIN unnest(ARRAY['anon', 'authenticated', 'bot', 'bot_installation', 'delegated', 'connetto_sync_service',
  'connetto_file_service', 'connetto_log_service']) AS kinds(kind)
WHERE inhparent IN ('connetto_durable_receipts'::regclass, 'connetto_durable_instances'::regclass, 'connetto_durable_retirements'::regclass, 'connetto_durable_unread_changes'::regclass,
  'connetto_durable_notified_changes'::regclass, 'connetto_durable_failures'::regclass);

SELECT * FROM finish();
ROLLBACK;
