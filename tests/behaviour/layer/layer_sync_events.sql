\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
SELECT no_plan();
SET CONSTRAINTS ALL IMMEDIATE;

SET ROLE connetto_sync_service;
SELECT lives_ok($$WITH event AS (
    INSERT INTO connetto_sync_events (operation, session_id, user_id)
    VALUES ('write_forked', '30000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001') RETURNING id, operation)
    INSERT INTO connetto_sync_event_writes (id, operation, writer_id, seq, path, other_path)
    SELECT id, operation, 7, 2, 'direct', 'courier' FROM event$$,
  'a fork records the writer, sequence and both paths');
SELECT lives_ok($$WITH event AS (
    INSERT INTO connetto_sync_events (operation) VALUES ('write_redelivered') RETURNING id, operation)
    INSERT INTO connetto_sync_event_writes (id, operation, writer_id, seq, path, other_path)
    SELECT id, operation, 7, 2, 'courier', 'direct' FROM event$$, 'a redelivery may come from a caller with no identity');
SELECT lives_ok($$WITH event AS (
    INSERT INTO connetto_sync_events (operation, session_id, user_id, courier_user_id)
    VALUES ('write_couriered', '30000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000001',
      '10000000-0000-7000-8000-000000000002') RETURNING id, operation)
    INSERT INTO connetto_sync_event_writes (id, operation, writer_id, seq, path, other_path)
    SELECT id, operation, 7, 3, 'courier', 'courier' FROM event$$, 'a couriered write names its courier');
SELECT lives_ok($$WITH event AS (
    INSERT INTO connetto_sync_events (operation, session_id, user_id)
    VALUES ('data_downloaded', '30000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001') RETURNING id)
    INSERT INTO connetto_sync_event_downloads (id, query_list_hash, archive_size)
    SELECT id, sha256('queries'), 4096 FROM event$$, 'a download records its query list and archive size');
SELECT lives_ok($$INSERT INTO connetto_sync_events (operation, user_id, operator_id)
    VALUES ('data_erased', '10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000003')$$,
  'an erasure without a session names its operator');
SELECT lives_ok($$INSERT INTO connetto_sync_events (operation, session_id, file_id)
    VALUES ('content_carried', '30000000-0000-7000-8000-000000000002', sha256('file'))$$,
  'carried content may name neither owner nor carrier');

SELECT throws_ok(format($$WITH event AS (
    INSERT INTO connetto_sync_events (operation, session_id, courier_user_id) VALUES (%s) RETURNING id, operation)
    INSERT INTO connetto_sync_event_writes (id, operation, writer_id, seq, path, other_path)
    SELECT id, operation, %s FROM event$$, parent_values, child_values), error_code, NULL, description)
FROM (VALUES
  ($$'write_forked', NULL, NULL$$, $$7, 2, 'direct', NULL$$, '23502', 'a fork names both paths'),
  ($$'write_forked', NULL, '10000000-0000-7000-8000-000000000002'$$, $$7, 2, 'direct', 'courier'$$, '23514', 'a fork names no courier'),
  ($$'write_couriered', '30000000-0000-7000-8000-000000000002', NULL$$, $$7, 3, 'courier', 'courier'$$, '23514', 'a couriered write names its courier'),
  ($$'write_couriered', NULL, '10000000-0000-7000-8000-000000000002'$$, $$7, 3, 'courier', 'courier'$$, '23514', 'a couriered write names the courier''s session'),
  ($$'write_couriered', '30000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000002'$$, $$7, 3, 'direct', 'courier'$$, '23514', 'a couriered write settles on the courier path'),
  ($$'write_forked', NULL, NULL$$, $$7, 0, 'direct', 'courier'$$, '23514', 'a write sequence is positive')
) AS cases(parent_values, child_values, error_code, description);

SELECT throws_ok(format($$WITH event AS (
    INSERT INTO connetto_sync_events (operation, session_id, user_id, operator_id) VALUES (%s) RETURNING id)
    INSERT INTO connetto_sync_event_downloads (id, query_list_hash, archive_size)
    SELECT id, %s FROM event$$, parent_values, child_values), error_code, NULL, description)
FROM (VALUES
  ($$'data_downloaded', '30000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001', NULL$$,
    $$NULL::BYTEA, 1$$, '23502', 'a download records its query list'),
  ($$'data_downloaded', '30000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000003'$$,
    $$sha256('queries'), 1$$, '23514', 'a data request has exactly one session or operator'),
  ($$'data_downloaded', '30000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001', NULL$$,
    $$'short'::BYTEA, 1$$, '23514', 'a query list hash has 32 bytes'),
  ($$'data_downloaded', '30000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001', NULL$$,
    $$sha256('queries'), -1$$, '23514', 'an archive size is nonnegative'),
  ($$'data_erased', '30000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001', NULL$$,
    $$sha256('queries'), 1$$, '23503', 'a download child belongs to a download operation')
) AS cases(parent_values, child_values, error_code, description);

SELECT throws_ok(format($$INSERT INTO connetto_sync_events (operation, session_id, user_id, operator_id, file_id) VALUES (%s)$$,
    row_values), '23514', NULL, description)
FROM (VALUES
  ($$'data_erased', NULL, '10000000-0000-7000-8000-000000000001', NULL, NULL$$, 'a data request has a session or an operator'),
  ($$'data_erased', '30000000-0000-7000-8000-000000000001', NULL, NULL, NULL$$, 'a data request names its person'),
  ($$'content_carried', NULL, NULL, NULL, sha256('file')$$, 'carried content names the carrier''s session'),
  ($$'content_carried', '30000000-0000-7000-8000-000000000002', NULL, NULL, NULL$$, 'carried content names its file'),
  ($$'content_carried', '30000000-0000-7000-8000-000000000002', NULL, '10000000-0000-7000-8000-000000000003', sha256('file')$$, 'only data requests name an operator'),
  ($$'content_carried', '30000000-0000-7000-8000-000000000002', NULL, NULL, 'short'$$, 'a file identifier has 32 bytes'),
  ($$'write_forked', NULL, NULL, NULL, NULL$$, 'a write requires its child row'),
  ($$'data_downloaded', '30000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001', NULL, NULL$$, 'a download requires its child row')
) AS cases(row_values, description);

SELECT throws_ok($$WITH event AS (
    INSERT INTO connetto_sync_events (operation, session_id, user_id)
    VALUES ('data_erased', '30000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001') RETURNING id, operation)
    INSERT INTO connetto_sync_event_writes (id, operation, writer_id, seq, path, other_path)
    SELECT id, operation, 7, 2, 'direct', 'direct' FROM event$$, '23514', NULL, 'an erasure names no write');
SELECT throws_ok($$WITH event AS (
    INSERT INTO connetto_sync_events (operation) VALUES ('write_forked') RETURNING id)
    INSERT INTO connetto_sync_event_writes (id, operation, writer_id, seq, path, other_path)
    SELECT id, 'write_redelivered', 7, 2, 'direct', 'direct' FROM event$$, '23503', NULL, 'a write child matches its parent operation');
SELECT results_eq($$SELECT writer_id, seq FROM connetto_sync_event_writes WHERE operation = 'write_couriered' AND writer_id = 7 AND seq = 3$$,
  $$VALUES (7::BIGINT, 3::BIGINT)$$, 'the sync service reads courier receipts');
SELECT throws_ok($$UPDATE connetto_sync_events SET user_id = NULL$$, '42501', NULL, 'sync events are never rewritten');
SELECT throws_ok($$DELETE FROM connetto_sync_events$$, '42501', NULL, 'sync events are never deleted');
SELECT throws_ok($$UPDATE connetto_sync_event_writes SET seq = 4$$, '42501', NULL, 'write details are never rewritten');
SELECT throws_ok($$DELETE FROM connetto_sync_event_writes$$, '42501', NULL, 'write details are never deleted');
SELECT throws_ok($$UPDATE connetto_sync_event_downloads SET archive_size = 0$$, '42501', NULL, 'download details are never rewritten');
SELECT throws_ok($$DELETE FROM connetto_sync_event_downloads$$, '42501', NULL, 'download details are never deleted');
SELECT throws_ok($$INSERT INTO connetto_sync_events (id, operation, user_id, operator_id) VALUES (1, 'data_erased',
    '10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000003')$$, '428C9', NULL, 'sync event identifiers are generated');
RESET ROLE;

SELECT ok(NOT EXISTS (SELECT FROM pg_constraint WHERE conrelid = 'connetto_sync_events'::regclass AND contype = 'f'),
  'sync events reference nothing');
SELECT ok(label = ANY(enum_range(NULL::connetto_sync_operation)::TEXT[]), 'sync operation exists ' || label)
FROM unnest(ARRAY['write_forked', 'write_redelivered', 'write_couriered', 'data_downloaded', 'data_erased', 'content_carried']) AS labels(label);
SELECT is(cardinality(enum_range(NULL::connetto_sync_operation)), 6, 'the sync operations are exactly the six producers');

SELECT * FROM finish();
ROLLBACK;
