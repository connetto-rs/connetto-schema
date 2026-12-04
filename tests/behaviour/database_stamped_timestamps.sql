\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(9);

SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000002');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) VALUES ('40000000-0000-7000-8000-000000000003', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000002', '20000000-0000-7000-8000-000000000002', 'organization', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000003');
INSERT INTO share_links (namespace_id, id, organization_namespace_id, organization_id, created_by_id) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'a0000000-0000-7000-8000-000000000003', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000003', '10000000-0000-7000-8000-000000000001');
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;

UPDATE resources SET archived_at = '2000-01-01' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000003';
SELECT results_eq($query$SELECT archived_at FROM resources WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000003'
UNION ALL
SELECT (new_row ->> 'archived_at')::timestamptz FROM audit_events WHERE table_name = 'resources' AND new_row ->> 'id' = '40000000-0000-7000-8000-000000000003' AND (new_row ->> 'archived_at')::timestamptz = now()$query$, $expected$VALUES (now()), (now())$expected$, 'database stamps archived_at update');

RESET ROLE;
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, archived_at, parent_id, parent_kind, namespace_id, parent_namespace_id) VALUES ('40000000-0000-7000-8000-000000000009', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000002', '2000-01-01', '20000000-0000-7000-8000-000000000002', 'organization', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;
SELECT results_eq($query$SELECT archived_at FROM resources WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000009'
UNION ALL
SELECT (new_row ->> 'archived_at')::timestamptz FROM audit_events WHERE table_name = 'resources' AND new_row ->> 'id' = '40000000-0000-7000-8000-000000000009' AND (new_row ->> 'archived_at')::timestamptz = now()$query$, $expected$VALUES (now()), (now())$expected$, 'database stamps archived_at insert');

SET ROLE authenticated;
UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000003';
SELECT archived_at AS original_archive_time FROM resources WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000003' \gset
RESET ROLE;
UPDATE resources SET archived_at = '2000-01-01' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000003';
SELECT is((SELECT archived_at FROM resources WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000003'), :'original_archive_time'::timestamptz, 'stored archive timestamp is immutable');

SET ROLE authenticated;
UPDATE resources SET archived_at = '2000-01-01' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000003';
SELECT is((SELECT archived_at FROM resources WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000003'), :'original_archive_time'::timestamptz, 'application preserves the stored archive timestamp');

UPDATE resources SET archived_at = NULL WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000003';
SELECT is((SELECT archived_at FROM resources WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000003'), NULL::timestamptz, 'archive restoration keeps null');

UPDATE share_links SET revoked_at = '2000-01-01' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = 'a0000000-0000-7000-8000-000000000003';
SELECT results_eq($query$SELECT revoked_at FROM share_links WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = 'a0000000-0000-7000-8000-000000000003'
UNION ALL
SELECT (new_row ->> 'revoked_at')::timestamptz FROM audit_events WHERE table_name = 'share_links' AND new_row ->> 'id' = 'a0000000-0000-7000-8000-000000000003' AND (new_row ->> 'revoked_at')::timestamptz = now()$query$, $expected$VALUES (now()), (now())$expected$, 'database stamps revoked_at update');

INSERT INTO share_links (namespace_id, id, organization_namespace_id, organization_id, created_by_id, revoked_at) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'a0000000-0000-7000-8000-000000000009', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000003', '10000000-0000-7000-8000-000000000001', '2000-01-01');
SELECT results_eq($query$SELECT revoked_at FROM share_links WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = 'a0000000-0000-7000-8000-000000000009'
UNION ALL
SELECT (new_row ->> 'revoked_at')::timestamptz FROM audit_events WHERE table_name = 'share_links' AND new_row ->> 'id' = 'a0000000-0000-7000-8000-000000000009' AND (new_row ->> 'revoked_at')::timestamptz = now()$query$, $expected$VALUES (now()), (now())$expected$, 'database stamps revoked_at insert');

UPDATE share_links SET revoked_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = 'a0000000-0000-7000-8000-000000000003';
SELECT revoked_at AS original_revocation_time FROM share_links WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = 'a0000000-0000-7000-8000-000000000003' \gset
RESET ROLE;
UPDATE share_links SET revoked_at = '2000-01-01' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = 'a0000000-0000-7000-8000-000000000003';
SELECT is((SELECT revoked_at FROM share_links WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = 'a0000000-0000-7000-8000-000000000003'), :'original_revocation_time'::timestamptz, 'stored revocation timestamp is immutable');

SET ROLE authenticated;
UPDATE share_links SET revoked_at = '2000-01-01' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = 'a0000000-0000-7000-8000-000000000003';
SELECT is((SELECT revoked_at FROM share_links WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = 'a0000000-0000-7000-8000-000000000003'), :'original_revocation_time'::timestamptz, 'application preserves the stored revocation timestamp');


SET CONSTRAINTS ALL IMMEDIATE;
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
