\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
SELECT no_plan();

SET ROLE connetto_sync_service;
SELECT lives_ok($$INSERT INTO connetto_sync_events (operation, session_id, user_id, writer_id, seq, path, other_path)
    VALUES ('write_forked', '30000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001', 7, 2, 'direct', 'courier')$$,
  'a fork records the writer, sequence and both paths');
SELECT lives_ok($$INSERT INTO connetto_sync_events (operation, writer_id, seq, path, other_path)
    VALUES ('write_redelivered', 7, 2, 'courier', 'direct')$$, 'a redelivery may come from a caller with no identity');
SELECT lives_ok($$INSERT INTO connetto_sync_events (operation, session_id, user_id, writer_id, seq, path, other_path, courier_user_id)
    VALUES ('write_couriered', '30000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000001', 7, 3, 'courier', 'courier',
      '10000000-0000-7000-8000-000000000002')$$, 'a couriered write names its courier');
SELECT lives_ok($$INSERT INTO connetto_sync_events (operation, session_id, user_id, query_list_hash, archive_size)
    VALUES ('data_downloaded', '30000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001', sha256('queries'), 4096)$$,
  'a download records its query list and archive size');
SELECT lives_ok($$INSERT INTO connetto_sync_events (operation, user_id, operator_id)
    VALUES ('data_erased', '10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000003')$$,
  'an erasure without a session names its operator');
SELECT lives_ok($$INSERT INTO connetto_sync_events (operation, session_id, file_id)
    VALUES ('content_carried', '30000000-0000-7000-8000-000000000002', sha256('file'))$$,
  'carried content may name neither owner nor carrier');

SELECT throws_ok(format($$INSERT INTO connetto_sync_events (operation, session_id, user_id, operator_id, writer_id, seq, path, other_path,
    courier_user_id, file_id, query_list_hash, archive_size) VALUES (%s)$$, row_values), '23514', NULL, description)
FROM (VALUES
  ($$'write_forked', NULL, NULL, NULL, 7, 2, 'direct', NULL, NULL, NULL, NULL, NULL$$, 'a fork names both paths'),
  ($$'write_forked', NULL, NULL, NULL, 7, 2, 'direct', 'courier', '10000000-0000-7000-8000-000000000002', NULL, NULL, NULL$$, 'a fork names no courier'),
  ($$'write_couriered', '30000000-0000-7000-8000-000000000002', NULL, NULL, 7, 3, 'courier', 'courier', NULL, NULL, NULL, NULL$$, 'a couriered write names its courier'),
  ($$'write_couriered', NULL, NULL, NULL, 7, 3, 'courier', 'courier', '10000000-0000-7000-8000-000000000002', NULL, NULL, NULL$$, 'a couriered write names the courier''s session'),
  ($$'write_couriered', '30000000-0000-7000-8000-000000000002', NULL, NULL, 7, 3, 'direct', 'courier', '10000000-0000-7000-8000-000000000002', NULL, NULL, NULL$$, 'a couriered write settles on the courier path'),
  ($$'data_downloaded', '30000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL$$, 'a download records its query list'),
  ($$'data_downloaded', '30000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000003', NULL, NULL, NULL, NULL, NULL, NULL, sha256('queries'), 1$$, 'a data request has a session or an operator, not both'),
  ($$'data_erased', NULL, '10000000-0000-7000-8000-000000000001', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL$$, 'a data request has a session or an operator'),
  ($$'data_erased', '30000000-0000-7000-8000-000000000001', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL$$, 'a data request names its person'),
  ($$'data_erased', '30000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001', NULL, 7, 2, 'direct', 'direct', NULL, NULL, NULL, NULL$$, 'an erasure names no write'),
  ($$'content_carried', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, sha256('file'), NULL, NULL$$, 'carried content names the carrier''s session'),
  ($$'content_carried', '30000000-0000-7000-8000-000000000002', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL$$, 'carried content names its file'),
  ($$'content_carried', '30000000-0000-7000-8000-000000000002', NULL, '10000000-0000-7000-8000-000000000003', NULL, NULL, NULL, NULL, NULL, sha256('file'), NULL, NULL$$, 'only data requests name an operator'),
  ($$'content_carried', '30000000-0000-7000-8000-000000000002', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'short', NULL, NULL$$, 'a file identifier has 32 bytes')
) AS cases(row_values, description);

SELECT results_eq($$SELECT writer_id, seq FROM connetto_sync_events WHERE operation = 'write_couriered' AND writer_id = 7 AND seq = 3$$,
  $$VALUES (7::BIGINT, 3::BIGINT)$$, 'the sync service reads courier receipts');
SELECT throws_ok($$UPDATE connetto_sync_events SET user_id = NULL$$, '42501', NULL, 'sync events are never rewritten');
SELECT throws_ok($$DELETE FROM connetto_sync_events$$, '42501', NULL, 'sync events are never deleted');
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
