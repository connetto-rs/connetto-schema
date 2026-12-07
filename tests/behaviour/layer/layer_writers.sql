\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\i /schema/tests/fixture.sql
SELECT no_plan();

SET ROLE connetto_sync_service;
SELECT results_eq($$INSERT INTO connetto_writers (user_id, secret_hash)
    VALUES ('10000000-0000-7000-8000-000000000001', sha256('secret')) RETURNING frontier$$,
  $$VALUES (0::BIGINT)$$, 'the sync service issues a number writer at frontier 0');
SELECT results_eq($$INSERT INTO connetto_writers (user_id, device_key) VALUES ('10000000-0000-7000-8000-000000000001', sha256('device'))
    ON CONFLICT (device_key) DO NOTHING RETURNING frontier$$,
  $$VALUES (0::BIGINT)$$, 'the sync service binds a device writer');
SELECT is_empty($$INSERT INTO connetto_writers (user_id, device_key) VALUES ('10000000-0000-7000-8000-000000000001', sha256('device'))
    ON CONFLICT (device_key) DO NOTHING RETURNING id$$, 'a device key binds one writer');
SELECT throws_ok($$INSERT INTO connetto_writers (id, user_id) VALUES (99, NULL)$$, '428C9', NULL, 'writer numbers are issued, never chosen');
SELECT throws_ok($$INSERT INTO connetto_writers (device_key, secret_hash) VALUES (sha256('other'), sha256('secret'))$$, '23514', NULL,
  'a writer is a device key or a number, never both');
SELECT throws_ok($$INSERT INTO connetto_writers (user_id, session_id, secret_hash)
    VALUES ('10000000-0000-7000-8000-000000000001', '30000000-0000-7000-8000-000000000001', sha256('secret'))$$, '23514', NULL,
  'a run handle belongs only to an anonymous number writer');
SELECT throws_ok($$INSERT INTO connetto_writers (device_key) VALUES ('short'::BYTEA)$$, '23514', NULL, 'a device key identifier has 32 bytes');
UPDATE connetto_writers SET retired_at = '2000-01-01' WHERE device_key = sha256('device');
SELECT is((SELECT retired_at FROM connetto_writers WHERE device_key = sha256('device')), now(),
  'a retirement carries the database time, never the writer''s');
UPDATE connetto_writers SET retired_at = NULL WHERE device_key = sha256('device');
SELECT throws_ok($$UPDATE connetto_writers SET frontier = 1 WHERE device_key = sha256('device')$$, '23514', NULL,
  'a frontier advances with its head');

CREATE TEMP TABLE device_writer AS SELECT id AS writer_id FROM connetto_writers WHERE device_key = sha256('device');
INSERT INTO connetto_settlements (writer_id, seq, entry_hash, previous_hash, outcome, detail, path)
  SELECT writer_id, 1, sha256('entry 1'), sha256('genesis'), 'applied', NULL, 'direct' FROM device_writer;
INSERT INTO connetto_settlements (writer_id, seq, entry_hash, previous_hash, outcome, detail, path)
  SELECT writer_id, 2, sha256('entry 2'), sha256('entry 1'), 'rejected', '{"constraint": {"detail": "check"}}', 'courier' FROM device_writer;
UPDATE connetto_writers SET frontier = 2, head = sha256('entry 2') WHERE id = (SELECT writer_id FROM device_writer);
SELECT results_eq('SELECT seq, outcome::TEXT, detail FROM connetto_settlements ORDER BY seq',
  $$VALUES (1::BIGINT, 'applied', NULL::JSONB), (2, 'rejected', '{"constraint": {"detail": "check"}}')$$,
  'a redelivery reads the stored answer');
SELECT throws_ok($$INSERT INTO connetto_settlements (writer_id, seq, entry_hash, previous_hash, outcome, path)
    SELECT writer_id, 2, sha256('fork'), sha256('entry 1'), 'applied', 'direct' FROM device_writer$$, '23505', NULL,
  'a writer settles each sequence once');
SELECT throws_ok($$INSERT INTO connetto_settlements (writer_id, seq, entry_hash, previous_hash, outcome, path)
    SELECT writer_id, 3, sha256('entry 3'), sha256('entry 2'), 'conflict', 'direct' FROM device_writer$$, '23514', NULL,
  'a conflict carries its detail');
SELECT throws_ok($$INSERT INTO connetto_settlements (writer_id, seq, entry_hash, previous_hash, outcome, detail, path)
    SELECT writer_id, 3, sha256('entry 3'), sha256('entry 2'), 'applied', '{}', 'direct' FROM device_writer$$, '23514', NULL,
  'an applied write carries no detail');
SELECT throws_ok($$INSERT INTO connetto_settlements (writer_id, seq, entry_hash, previous_hash, outcome, detail, path)
    SELECT writer_id, 3, sha256('entry 3'), sha256('entry 2'), 'rejected', '"unauthorized"', 'direct' FROM device_writer$$, '23514', NULL,
  'a detail is a JSON object');
SELECT throws_ok($$INSERT INTO connetto_settlements (writer_id, seq, entry_hash, previous_hash, outcome, path)
    VALUES (424242, 1, sha256('entry'), sha256('genesis'), 'applied', 'direct')$$, '23503', NULL, 'a settled write names an issued writer');
DELETE FROM connetto_settlements WHERE seq = 1;
SELECT is((SELECT count(*) FROM connetto_settlements), 1::bigint, 'the sync service prunes settled writes');

INSERT INTO connetto_session_writers (session_id, writer_id, first_seq)
  SELECT '30000000-0000-7000-8000-000000000001', writer_id, 3 FROM device_writer;
SELECT throws_ok($$UPDATE connetto_session_writers SET first_seq = 1$$, '42501', NULL, 'a session bind is never rewritten');
SELECT throws_ok($$DELETE FROM connetto_session_writers$$, '42501', NULL, 'a session bind outlives its session');

INSERT INTO connetto_courier_notices (user_id, courier_user_id, device_key, seq, outcome, detail)
  VALUES ('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', sha256('device'), 2, 'rejected', '{"forked": null}');
SELECT throws_ok($$INSERT INTO connetto_courier_notices (id, user_id, courier_user_id, device_key, seq, outcome)
    VALUES (7, '10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', sha256('device'), 3, 'applied')$$, '428C9', NULL,
  'notice identifiers are generated');
SELECT is((SELECT count(*) FROM connetto_courier_notices WHERE user_id = '10000000-0000-7000-8000-000000000001'), 1::bigint,
  'the sync service reads an author''s notices');
SELECT throws_ok($$UPDATE connetto_courier_notices SET seq = 3$$, '42501', NULL, 'a notice is never rewritten');
DELETE FROM connetto_courier_notices WHERE user_id = '10000000-0000-7000-8000-000000000001';
SELECT is((SELECT count(*) FROM connetto_courier_notices), 0::bigint, 'an acknowledged notice is deleted');
RESET ROLE;

SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001');
DELETE FROM users WHERE id = '10000000-0000-7000-8000-000000000001';
SELECT is((SELECT count(*) FROM connetto_writers WHERE user_id = '10000000-0000-7000-8000-000000000001'), 2::bigint,
  'writers survive account erasure');
SELECT ok(NOT EXISTS (SELECT FROM pg_constraint WHERE contype = 'f' AND confrelid NOT IN ('connetto_writers'::regclass)
  AND conrelid IN ('connetto_writers'::regclass, 'connetto_settlements'::regclass, 'connetto_session_writers'::regclass, 'connetto_courier_notices'::regclass)),
  'writer bookkeeping references nothing outside its writers');

SELECT * FROM finish();
ROLLBACK;
