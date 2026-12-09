\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(13);

SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'private app'),
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'private endpoint');
INSERT INTO app_wake_endpoints SELECT namespace_id, id, organization_namespace_id, organization_id, 'https://example.com/wake' FROM apps WHERE id = '80000000-0000-7000-8000-000000000002';
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '20000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT is((SELECT count(*) FROM app_wake_endpoints), 0::bigint, 'another publisher endpoint is hidden');
SELECT throws_ok($query$INSERT INTO app_wake_endpoints VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '20000000-0000-7000-8000-000000000002', 'https://example.com/probe')$query$, '42501', NULL, 'a forged publisher cannot probe an existing endpoint key');
SELECT throws_ok($query$INSERT INTO app_wake_endpoints VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000099', pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '20000000-0000-7000-8000-000000000002', 'https://example.com/probe')$query$, '42501', NULL, 'a forged publisher cannot probe a missing endpoint key');
RESET ROLE;
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'organization', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'admin');
UPDATE apps SET listed = TRUE WHERE id = '80000000-0000-7000-8000-000000000002';
SET ROLE authenticated;
SELECT is((SELECT count(*) FROM apps), 1::bigint, 'a listed app is visible outside its publisher');
SELECT throws_ok($query$INSERT INTO app_wake_endpoints VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '20000000-0000-7000-8000-000000000002', 'https://example.com/probe')$query$, '42501', NULL, 'a visible app cannot authorize a forged endpoint publisher');
SELECT throws_ok($query$INSERT INTO app_registration_codes VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '70000000-0000-7000-8000-000000000003', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '20000000-0000-7000-8000-000000000002', sha256('secret'::bytea), '10000000-0000-7000-8000-000000000002', now() + interval '30 minutes')$query$, '42501', NULL, 'a visible app cannot authorize a forged code publisher');
RESET ROLE;
UPDATE apps SET listed = FALSE WHERE id = '80000000-0000-7000-8000-000000000002';
SET ROLE authenticated;
SELECT is((SELECT count(*) FROM authz.organizations_with('admin')), 2::bigint, 'the caller administers both publishers');
SELECT is((SELECT count(*) FROM apps), 0::bigint, 'publisher administration does not reveal private apps');
SELECT throws_ok($query$INSERT INTO app_wake_endpoints VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'https://example.com/probe')$query$, '42501', NULL, 'an administrator cannot probe an existing hidden app through its endpoint');
SELECT throws_ok($query$INSERT INTO app_wake_endpoints VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000099', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'https://example.com/probe')$query$, '42501', NULL, 'an administrator cannot probe a missing app through its endpoint');
SELECT throws_ok($query$INSERT INTO app_registration_codes VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '70000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', sha256('secret'::bytea), '10000000-0000-7000-8000-000000000002', now() + interval '30 minutes')$query$, '42501', NULL, 'an administrator cannot probe an existing hidden app through a code');
SELECT throws_ok($query$INSERT INTO app_registration_codes VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '70000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000099', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', sha256('secret'::bytea), '10000000-0000-7000-8000-000000000002', now() + interval '30 minutes')$query$, '42501', NULL, 'an administrator cannot probe a missing app through a code');
RESET ROLE;
SELECT throws_ok($query$UPDATE app_wake_endpoints SET wake_url = ''$query$, '23514', NULL, 'an empty endpoint fails its format constraint');
SELECT * FROM finish();
ROLLBACK;
