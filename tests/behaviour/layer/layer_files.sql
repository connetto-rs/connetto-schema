\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\i /schema/tests/fixture.sql
SELECT no_plan();

-- User 1 founds the organization and its two ownables, user 2 writes the second one, user 3 is an outsider.
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002',
  '10000000-0000-7000-8000-000000000003');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_child_resource('50000000-0000-7000-8000-000000000001', 'project',
  pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_ownable('60000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'),
  '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'),
  '50000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_ownable('60000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'),
  '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'),
  '50000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001',
  '10000000-0000-7000-8000-000000000002');
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '60000000-0000-7000-8000-000000000002', 'ownable',
    pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001',
    '10000000-0000-7000-8000-000000000002', 'writer');
RESET ROLE;
CREATE TEMP TABLE places AS SELECT pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AS namespace_id;
GRANT SELECT ON places TO anon, authenticated, bot_installation, delegated, connetto_file_service;

SET ROLE connetto_file_service;
SELECT results_eq($$INSERT INTO connetto_file_manifests (file_id, total_len, uploader_user_id)
    VALUES (sha256('f1'), 10, '10000000-0000-7000-8000-000000000001') RETURNING committed$$,
  $$VALUES (false)$$, 'the file service declares an upload, incomplete until committed');
SELECT is_empty($$INSERT INTO connetto_file_manifests (file_id, total_len, uploader_user_id)
    VALUES (sha256('f1'), 10, '10000000-0000-7000-8000-000000000001') ON CONFLICT DO NOTHING RETURNING id$$,
  'an uploader declares a file once');
SELECT lives_ok($$INSERT INTO connetto_file_manifests (file_id, total_len, uploader_user_id)
    VALUES (sha256('f1'), 10, '10000000-0000-7000-8000-000000000003')$$, 'another uploader declares the same file');
SELECT throws_ok($$INSERT INTO connetto_file_manifests (file_id, total_len) VALUES (sha256('f2'), 10)$$, '23514', NULL,
  'an upload names its uploader');
SELECT throws_ok($$INSERT INTO connetto_file_manifests (file_id, total_len, uploader_user_id, uploader_installation_namespace_id,
    uploader_installation_id) VALUES (sha256('f2'), 10, '10000000-0000-7000-8000-000000000001', gen_random_uuid(), gen_random_uuid())$$,
  '23514', NULL, 'an upload names one uploader');
SELECT throws_ok($$INSERT INTO connetto_file_manifests (file_id, total_len, uploader_share_link_id)
    VALUES (sha256('f2'), 10, gen_random_uuid())$$, '23514', NULL, 'a share link uploader names its namespace');
SELECT throws_ok($$INSERT INTO connetto_file_manifests (file_id, total_len, accepted_len, uploader_user_id)
    VALUES (sha256('f2'), 10, 11, '10000000-0000-7000-8000-000000000001')$$, '23514', NULL, 'an upload accepts no more than its size');
SELECT throws_ok($$INSERT INTO connetto_file_manifests (id, file_id, total_len, uploader_user_id)
    VALUES (99, sha256('f2'), 10, '10000000-0000-7000-8000-000000000001')$$, '428C9', NULL, 'manifest numbers are issued, never chosen');
SELECT lives_ok($$INSERT INTO connetto_file_manifest_chunks (manifest_id, position, chunk_hash, chunk_len)
    SELECT id, position, sha256(('c' || position)::BYTEA), 5 FROM connetto_file_manifests, generate_series(0, 1) AS positions(position)
    WHERE file_id = sha256('f1')$$, 'the file service records the chunks of each upload');
SELECT lives_ok($$INSERT INTO connetto_file_chunks (id, state) VALUES (sha256('c0'), 'pending'), (sha256('c1'), 'pending')$$,
  'the file service registers chunks before writing them');
UPDATE connetto_file_chunks SET state = 'stored';
UPDATE connetto_file_manifest_chunks SET stored = true;
UPDATE connetto_file_manifests SET accepted_len = 10, committed = true WHERE uploader_user_id = '10000000-0000-7000-8000-000000000001';
SELECT results_eq($$INSERT INTO connetto_file_traffic_days (id, accepted_len) VALUES (current_date, 10)
    ON CONFLICT (id) DO UPDATE SET accepted_len = connetto_file_traffic_days.accepted_len + excluded.accepted_len
    RETURNING served_len, accepted_len$$, $$VALUES (0::BIGINT, 10::BIGINT)$$, 'the file service meters each day''s traffic');
SELECT throws_ok($$INSERT INTO connetto_file_chunks (id, state) VALUES ('short'::BYTEA, 'pending')$$, '23514', NULL,
  'a chunk hash has 32 bytes');
SELECT throws_ok('SELECT FROM connetto_file_attachments', '42501', NULL, 'the file service reads no attachment');
RESET ROLE;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT lives_ok($$INSERT INTO connetto_file_attachments (organization_namespace_id, organization_id, resource_namespace_id, resource_id,
    file_id, attached_by_user_id) SELECT namespace_id, '20000000-0000-7000-8000-000000000001', namespace_id,
    '60000000-0000-7000-8000-000000000001', sha256('f1'), '10000000-0000-7000-8000-000000000001' FROM places$$,
  'a writer attaches a file to an ownable');
SELECT throws_ok($$INSERT INTO connetto_file_attachments (organization_namespace_id, organization_id, resource_namespace_id, resource_id,
    file_id, attached_by_user_id) SELECT namespace_id, '20000000-0000-7000-8000-000000000001', namespace_id,
    '60000000-0000-7000-8000-000000000002', sha256('f1'), '10000000-0000-7000-8000-000000000003' FROM places$$, '42501', NULL,
  'an attachment carries its attacher, never another user');
SELECT throws_ok($$INSERT INTO connetto_file_attachments (organization_namespace_id, organization_id, resource_namespace_id, resource_id,
    file_id, attached_by_user_id) SELECT namespace_id, '20000000-0000-7000-8000-000000000001', namespace_id,
    '50000000-0000-7000-8000-000000000001', sha256('f1'), '10000000-0000-7000-8000-000000000001' FROM places$$, '23503', NULL,
  'files attach only to ownables');
SELECT results_eq($$SELECT DISTINCT file_id FROM connetto_file_attachments WHERE file_id = ANY(ARRAY[sha256('f1'), sha256('f2')])$$,
  $$VALUES (sha256('f1'))$$, 'a reader sees the attached file');
SELECT is(connetto_file_owner(sha256('f1')), '10000000-0000-7000-8000-000000000001'::UUID, 'the single attacher owns the file');
SELECT results_eq($$SELECT committed FROM connetto_file_manifests ORDER BY committed$$, $$VALUES (false), (true)$$,
  'a reader sees every upload of a file attached to what it reads');
SELECT throws_ok('SELECT accepted_len FROM connetto_file_manifests', '42501', NULL, 'the accepted bytes stay with the file service');
SELECT throws_ok('SELECT FROM connetto_file_chunks', '42501', NULL, 'the chunk registry stays with the file service');
RESET ROLE;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000003');
SET ROLE authenticated;
SELECT is_empty('SELECT FROM connetto_file_attachments', 'an outsider sees no attached file');
SELECT is(connetto_file_owner(sha256('f1')), NULL::UUID, 'an outsider learns no owner');
SELECT results_eq('SELECT committed FROM connetto_file_manifests', $$VALUES (false)$$, 'an outsider sees only its own upload');
SELECT is_empty('DELETE FROM connetto_file_attachments RETURNING file_id', 'an outsider detaches nothing');
SELECT throws_ok($$INSERT INTO connetto_file_attachments (organization_namespace_id, organization_id, resource_namespace_id, resource_id,
    file_id, attached_by_user_id) SELECT namespace_id, '20000000-0000-7000-8000-000000000001', namespace_id,
    '60000000-0000-7000-8000-000000000001', sha256('f2'), '10000000-0000-7000-8000-000000000003' FROM places$$, '42501', NULL,
  'an outsider attaches nothing');
RESET ROLE;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT lives_ok($$INSERT INTO connetto_file_attachments (organization_namespace_id, organization_id, resource_namespace_id, resource_id,
    file_id, attached_by_user_id) SELECT namespace_id, '20000000-0000-7000-8000-000000000001', namespace_id,
    '60000000-0000-7000-8000-000000000002', sha256('f1'), '10000000-0000-7000-8000-000000000002' FROM places$$,
  'a granted writer attaches the same file elsewhere');
RESET ROLE;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT is(connetto_file_owner(sha256('f1')), NULL::UUID, 'a file two users attached has no single owner');
SELECT results_eq($$DELETE FROM connetto_file_attachments WHERE resource_id = '60000000-0000-7000-8000-000000000002' RETURNING attached_by_user_id$$,
  $$VALUES ('10000000-0000-7000-8000-000000000002'::UUID)$$, 'a writer detaches a file another user attached');
SELECT is(connetto_file_owner(sha256('f1')), '10000000-0000-7000-8000-000000000001'::UUID, 'the remaining attacher owns the file again');
RESET ROLE;

SET ROLE connetto_file_service;
INSERT INTO connetto_file_manifests (file_id, total_len, uploader_share_link_namespace_id, uploader_share_link_id)
  VALUES (sha256('f3'), 10, 'a0000000-0000-7000-8000-000000000001', 'a0000000-0000-7000-8000-000000000002');
RESET ROLE;
SELECT pg_temp.act(NULL);
SELECT set_config('app.link_ids', '[{"namespace_id": "a0000000-0000-7000-8000-000000000001", "id": "a0000000-0000-7000-8000-000000000002"}]', false);
SET ROLE anon;
SELECT results_eq('SELECT file_id FROM connetto_file_manifests', $$VALUES (sha256('f3'))$$, 'a share link reads only its own upload');
RESET ROLE;
SELECT pg_temp.act(NULL);

SET ROLE connetto_file_service;
DELETE FROM connetto_file_manifests WHERE uploader_user_id = '10000000-0000-7000-8000-000000000003';
SELECT results_eq('SELECT count(*) FROM connetto_file_manifest_chunks', $$VALUES (2::BIGINT)$$, 'deleting an upload deletes its chunks');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
