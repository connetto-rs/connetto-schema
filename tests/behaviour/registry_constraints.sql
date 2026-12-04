\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(16);

SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT is((SELECT agent_share_percent FROM users WHERE id = '10000000-0000-7000-8000-000000000001'), 50, 'agent share defaults to fifty percent');
SELECT throws_ok($query$UPDATE users SET agent_share_percent = 101$query$, '23514', NULL, 'agent share cannot exceed one hundred');
SELECT throws_ok($query$UPDATE users SET agent_share_percent = -1$query$, '23514', NULL, 'agent share cannot be negative');

INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name)
VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'registry');
SELECT is((SELECT public_key FROM apps), NULL::bytea, 'an app can await registration');
SELECT throws_ok($query$UPDATE apps SET public_key = decode('01', 'hex')$query$, '23514', NULL, 'public keys contain thirty two bytes');
SELECT throws_ok($query$INSERT INTO app_wake_endpoints SELECT namespace_id, id, organization_namespace_id, organization_id, 'http://example.com/wake' FROM apps$query$, '23514', NULL, 'wake endpoints require https');
SELECT throws_ok($query$INSERT INTO app_wake_endpoints SELECT namespace_id, id, organization_namespace_id, organization_id, 'https://example.com/' || repeat('a', 2048) FROM apps$query$, '23514', NULL, 'wake endpoints fit the length bound');

INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
SELECT namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
SELECT namespace_id, '90000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
SELECT namespace_id, '90000000-0000-7000-8000-000000000002', namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
SELECT throws_ok($query$UPDATE app_installations SET accepted_version = 2$query$, '23503', NULL, 'acceptance names an existing list version');
SELECT throws_ok($query$UPDATE app_installations SET accepted_version = NULL$query$, '23502', NULL, 'an installation requires an accepted list');
SET CONSTRAINTS ALL IMMEDIATE;

INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id, allowance_percent)
SELECT '10000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id, 60
FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000001';
SELECT throws_ok($query$
  INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id, allowance_percent)
  SELECT '10000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id, 41
  FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000002'
$query$, '23514', NULL, 'live consent allocations cannot exceed one hundred');
SELECT lives_ok($query$
  INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id)
  SELECT '10000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id
  FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000002'
$query$, 'an unspecified consent share reserves nothing');
SELECT throws_ok($query$UPDATE agent_consents SET allowance_percent = -1$query$, '23514', NULL, 'consent shares cannot be negative');
SELECT lives_ok($query$UPDATE agent_consents SET allowance_percent = 40 WHERE installation_id = '90000000-0000-7000-8000-000000000002'$query$, 'allocations may fill the agent share');
SELECT lives_ok($query$UPDATE agent_consents SET expires_at = now(), allowance_percent = 100 WHERE installation_id = '90000000-0000-7000-8000-000000000002'$query$, 'a consent expiring now reserves nothing');
SELECT throws_ok($query$UPDATE agent_consents SET expires_at = NULL WHERE installation_id = '90000000-0000-7000-8000-000000000002'$query$, '23514', NULL, 'extending expired consent rechecks allocation');
SELECT lives_ok($query$UPDATE users SET agent_share_percent = 0$query$, 'consent allocations are fractions of the shared agent budget');
SELECT * FROM finish();
ROLLBACK;
