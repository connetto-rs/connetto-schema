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
SELECT results_eq($$SELECT committed FROM connetto_file_manifests ORDER BY committed$$, $$VALUES (true)$$,
  'an attachment shows the upload its attacher made and no other');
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
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000003');
SELECT pg_temp.create_child_resource('50000000-0000-7000-8000-000000000003', 'project',
  pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000003');
SELECT pg_temp.create_ownable('60000000-0000-7000-8000-000000000003', pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'),
  '20000000-0000-7000-8000-000000000003', pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'),
  '50000000-0000-7000-8000-000000000003', '10000000-0000-7000-8000-000000000003');
SELECT lives_ok($$INSERT INTO connetto_file_attachments (organization_namespace_id, organization_id, resource_namespace_id, resource_id,
    file_id, attached_by_user_id) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000003',
    pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '60000000-0000-7000-8000-000000000003', sha256('f1'),
    '10000000-0000-7000-8000-000000000003')$$, 'an outsider attaches a file identity it knows to an ownable of its own');
SELECT results_eq('SELECT committed FROM connetto_file_manifests', $$VALUES (false)$$,
  'attaching a file identity reveals no upload another uploader made');
RESET ROLE;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT lives_ok($$INSERT INTO connetto_file_attachments (organization_namespace_id, organization_id, resource_namespace_id, resource_id,
    file_id, attached_by_user_id) SELECT namespace_id, '20000000-0000-7000-8000-000000000001', namespace_id,
    '60000000-0000-7000-8000-000000000002', sha256('f1'), '10000000-0000-7000-8000-000000000002' FROM places$$,
  'a granted writer attaches the same file elsewhere');
SELECT is_empty('SELECT FROM connetto_file_manifests', 'a writer attaching a file it never uploaded sees no upload of it');
RESET ROLE;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT is(connetto_file_owner(sha256('f1')), NULL::UUID, 'a file two users attached has no single owner');
SELECT results_eq($$DELETE FROM connetto_file_attachments WHERE resource_id = '60000000-0000-7000-8000-000000000002' RETURNING attached_by_user_id$$,
  $$VALUES ('10000000-0000-7000-8000-000000000002'::UUID)$$, 'a writer detaches a file another user attached');
SELECT is(connetto_file_owner(sha256('f1')), '10000000-0000-7000-8000-000000000001'::UUID, 'the remaining attacher owns the file again');
RESET ROLE;

-- The first ownable is written through a share link and by an app installation of the organization.
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
INSERT INTO share_links (namespace_id, id, organization_namespace_id, organization_id, created_by_id)
  SELECT namespace_id, 'a0000000-0000-7000-8000-000000000003', namespace_id, '20000000-0000-7000-8000-000000000001',
    '10000000-0000-7000-8000-000000000001' FROM places;
INSERT INTO grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id,
    grantee_id, grantee_kind, role)
  SELECT namespace_id, '60000000-0000-7000-8000-000000000001', 'ownable', namespace_id, '20000000-0000-7000-8000-000000000001', namespace_id,
    'a0000000-0000-7000-8000-000000000003', 'link', 'writer' FROM places;
RESET ROLE;
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name)
  SELECT namespace_id, '70000000-0000-7000-8000-000000000001', namespace_id, '20000000-0000-7000-8000-000000000001', 'file app' FROM places;
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
  SELECT namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
  SELECT namespace_id, '90000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role)
  SELECT namespace_id, id, organization_namespace_id, organization_id, cap.kind, cap.max_role FROM app_installations
  CROSS JOIN (VALUES ('organization'::authz.resource_kind, 'reader'::authz.role), ('ownable', 'writer')) AS cap(kind, max_role);
INSERT INTO grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id,
    grantee_id, grantee_kind, role)
  SELECT organization_namespace_id, '60000000-0000-7000-8000-000000000001', 'ownable', organization_namespace_id, organization_id, namespace_id,
    id, 'installation', 'writer' FROM app_installations;
SET CONSTRAINTS ALL IMMEDIATE;

SELECT pg_temp.act(NULL);
SELECT set_config('app.link_ids', jsonb_build_array(jsonb_build_object('namespace_id', namespace_id, 'id', 'a0000000-0000-7000-8000-000000000003'))::TEXT,
  false) FROM places;
SET ROLE anon;
SELECT results_eq('SELECT share_link_namespace_id, share_link_id, installation_id FROM connetto_file_principal_keys',
  $$SELECT namespace_id, 'a0000000-0000-7000-8000-000000000003'::UUID, NULL::UUID FROM places$$, 'a share link reads the key created with it');
SELECT set_config('test.link_key', id::TEXT, false) FROM connetto_file_principal_keys;
SELECT lives_ok($$INSERT INTO connetto_file_attachments (organization_namespace_id, organization_id, resource_namespace_id, resource_id,
    file_id, attached_by_key) SELECT namespace_id, '20000000-0000-7000-8000-000000000001', namespace_id,
    '60000000-0000-7000-8000-000000000001', sha256('f4'), current_setting('test.link_key')::UUID FROM places$$,
  'a share link writer attaches a file under its key');
RESET ROLE;

SELECT pg_temp.act(NULL);
SELECT set_config('app.app_namespace_id', namespace_id::TEXT, false), set_config('app.app_id', '70000000-0000-7000-8000-000000000001', false),
  set_config('app.installation_namespace_id', namespace_id::TEXT, false),
  set_config('app.installation_id', '90000000-0000-7000-8000-000000000001', false),
  set_config('app.bot_list', 'resources:read,connetto_file_attachments:read,connetto_file_attachments:insert,connetto_file_manifests:read', false)
  FROM places;
SET ROLE bot_installation;
SELECT is_empty('SELECT FROM connetto_file_principal_keys', 'an installation whose app list leaves out the key table reads no key');
RESET ROLE;
SELECT set_config('app.bot_list', 'resources:read,connetto_file_attachments:read,connetto_file_attachments:insert,connetto_file_manifests:read,'
  || 'connetto_file_principal_keys:read', false);
SET ROLE bot_installation;
SELECT results_eq('SELECT installation_namespace_id, installation_id, share_link_id FROM connetto_file_principal_keys',
  $$SELECT namespace_id, '90000000-0000-7000-8000-000000000001'::UUID, NULL::UUID FROM places$$,
  'an installation reads the key created with it and none of a share link');
SELECT set_config('test.installation_key', id::TEXT, false) FROM connetto_file_principal_keys;
SELECT throws_ok($$INSERT INTO connetto_file_attachments (organization_namespace_id, organization_id, resource_namespace_id, resource_id,
    file_id, attached_by_key) SELECT namespace_id, '20000000-0000-7000-8000-000000000001', namespace_id,
    '60000000-0000-7000-8000-000000000001', sha256('f6'), current_setting('test.link_key')::UUID FROM places$$,
  '42501', NULL, 'an installation attaches under no key but its own');
SELECT lives_ok($$INSERT INTO connetto_file_attachments (organization_namespace_id, organization_id, resource_namespace_id, resource_id,
    file_id, attached_by_key) SELECT namespace_id, '20000000-0000-7000-8000-000000000001', namespace_id,
    '60000000-0000-7000-8000-000000000001', sha256('f6'), current_setting('test.installation_key')::UUID FROM places$$,
  'an installation writer attaches a file under its key');
RESET ROLE;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
INSERT INTO connetto_file_attachments (organization_namespace_id, organization_id, resource_namespace_id, resource_id, file_id, attached_by_user_id)
  SELECT namespace_id, '20000000-0000-7000-8000-000000000001', namespace_id, '60000000-0000-7000-8000-000000000002', sha256('f7'),
    '10000000-0000-7000-8000-000000000002' FROM places;
RESET ROLE;
SELECT pg_temp.act(NULL);

SET ROLE connetto_file_service;
INSERT INTO connetto_file_manifests (file_id, total_len, uploader_share_link_namespace_id, uploader_share_link_id, uploader_key)
  SELECT sha256('f4'), 4, namespace_id, 'a0000000-0000-7000-8000-000000000003', current_setting('test.link_key')::UUID FROM places;
INSERT INTO connetto_file_manifests (file_id, total_len, uploader_installation_namespace_id, uploader_installation_id, uploader_key)
  SELECT sha256('f6'), 6, namespace_id, '90000000-0000-7000-8000-000000000001', current_setting('test.installation_key')::UUID FROM places;
INSERT INTO connetto_file_manifests (file_id, total_len, uploader_user_id) VALUES (sha256('f7'), 7, '10000000-0000-7000-8000-000000000002'),
  (sha256('f4'), 10, '10000000-0000-7000-8000-000000000003'), (sha256('f6'), 10, '10000000-0000-7000-8000-000000000003'),
  (sha256('f7'), 10, '10000000-0000-7000-8000-000000000003');
SELECT results_eq('SELECT count(*) FROM connetto_file_principal_keys', $$VALUES (2::BIGINT)$$, 'the file service reads every key');
RESET ROLE;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT results_eq($$SELECT total_len FROM connetto_file_manifests WHERE file_id = sha256('f7')$$, $$VALUES (7::BIGINT)$$,
  'a reader sees the upload of the user who attached the file and not that of a stranger');
SELECT results_eq($$SELECT total_len FROM connetto_file_manifests WHERE file_id = sha256('f4')$$, $$VALUES (4::BIGINT)$$,
  'a reader sees the upload of the share link that attached the file and not that of a stranger');
SELECT results_eq($$SELECT total_len FROM connetto_file_manifests WHERE file_id = sha256('f6')$$, $$VALUES (6::BIGINT)$$,
  'a reader sees the upload of the installation that attached the file and not that of a stranger');
SELECT is_empty('SELECT FROM connetto_file_principal_keys', 'a reader learns no share link or installation behind a key');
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

-- A principal keeps one key through deletion and creation under the same id, and takes a new one with another id.
SET CONSTRAINTS ALL DEFERRED;
DELETE FROM share_links WHERE id = 'a0000000-0000-7000-8000-000000000003';
SELECT lives_ok($$INSERT INTO share_links (namespace_id, id, organization_namespace_id, organization_id, created_by_id)
    SELECT namespace_id, 'a0000000-0000-7000-8000-000000000003', namespace_id, '20000000-0000-7000-8000-000000000001',
      '10000000-0000-7000-8000-000000000001' FROM places$$, 'a share link is created again under the id of a deleted one');
SELECT results_eq($$SELECT id FROM connetto_file_principal_keys WHERE share_link_id = 'a0000000-0000-7000-8000-000000000003'$$,
  $$VALUES (current_setting('test.link_key')::UUID)$$, 'a share link created again keeps its key');
UPDATE share_links SET id = 'a0000000-0000-7000-8000-000000000005' WHERE id = 'a0000000-0000-7000-8000-000000000003';
SELECT results_eq($$SELECT count(*) FROM connetto_file_principal_keys WHERE share_link_id = 'a0000000-0000-7000-8000-000000000005'$$,
  $$VALUES (1::BIGINT)$$, 'a share link that takes another id holds a key');
DELETE FROM installation_permissions;
UPDATE app_installations SET id = '90000000-0000-7000-8000-000000000005' WHERE id = '90000000-0000-7000-8000-000000000001';
SELECT results_eq($$SELECT count(*) FROM connetto_file_principal_keys WHERE installation_id = '90000000-0000-7000-8000-000000000005'$$,
  $$VALUES (1::BIGINT)$$, 'an installation that takes another id holds a key');

SELECT * FROM finish();
ROLLBACK;
