\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
GRANT EXECUTE ON FUNCTION pg_temp.namespace_of(UUID) TO app_registrar;
SELECT no_plan();

SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT lives_ok($query$INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'registry')$query$, 'admin creates an unregistered app');
SELECT throws_ok($query$UPDATE apps SET public_key = decode(repeat('01', 32), 'hex')$query$, '42501', NULL, 'human cannot register a key');
SELECT throws_ok($query$INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name, public_key) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'forged', decode(repeat('01', 32), 'hex'))$query$, '42501', NULL, 'human cannot insert a registered key');
SELECT lives_ok($query$INSERT INTO app_wake_endpoints SELECT namespace_id, id, organization_namespace_id, organization_id, 'https://example.com/wake' FROM apps$query$, 'admin sets wake endpoint');
SELECT lives_ok($query$INSERT INTO app_registration_codes (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, code_hash, created_by_id, expires_at) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '81000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', sha256('registry-secret'::bytea), '10000000-0000-7000-8000-000000000001', now() + interval '30 minutes')$query$, 'admin creates own registration code');
SELECT is((SELECT count(*) FROM app_registration_codes), 1::bigint, 'creator reads registration code');
SELECT throws_ok($query$DELETE FROM app_registration_codes$query$, '42501', NULL, 'human cannot redeem registration code');
RESET ROLE;
SELECT set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true),
  set_config('app.app_id', '80000000-0000-7000-8000-000000000001', true);
SET ROLE app_registrar;
SELECT lives_ok($query$SELECT authz.redeem_registration_code(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '81000000-0000-7000-8000-000000000001', 'registry-secret', decode(repeat('01',32),'hex'), '[{"table_name":"resources","verb":"read","optional":true}]')$query$, 'registrar redeems code with key and first list');
SELECT throws_ok($query$UPDATE apps SET name = 'renamed'$query$, '42501', NULL, 'registrar cannot rename apps');
SELECT lives_ok($query$SELECT authz.publish_list_version(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', 2, '[]')$query$, 'registrar publishes immutable versions');
SELECT throws_ok($query$INSERT INTO app_list_entries DEFAULT VALUES$query$, '42501', NULL, 'registrar cannot insert entries directly');
SELECT throws_ok($query$DELETE FROM app_registration_codes$query$, '42501', NULL, 'registrar cannot delete codes directly');
SELECT throws_ok($query$DELETE FROM app_list_versions$query$, '42501', NULL, 'registrar cannot delete list history');
SELECT throws_ok($query$UPDATE app_list_entries SET optional = false$query$, '42501', NULL, 'registrar cannot edit list history');
RESET ROLE;
SET ROLE authenticated;
SELECT is((SELECT public_key FROM apps WHERE id = '80000000-0000-7000-8000-000000000001'), decode(repeat('01', 32), 'hex'), 'registered key is visible');
SELECT is((SELECT count(*) FROM app_registration_codes), 0::bigint, 'redeemed code is removed');
SELECT lives_ok($query$INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 1)$query$, 'admin accepts a registered version');
SELECT lives_ok($query$INSERT INTO installation_optional_tables VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'resources')$query$, 'admin accepts optional table');
SELECT lives_ok($query$DELETE FROM installation_optional_tables$query$, 'admin removes optional acceptance');
SELECT is((SELECT count(*) FROM installation_optional_tables), 0::bigint, 'optional acceptance is removed before changing version');
SELECT lives_ok($query$UPDATE app_installations SET accepted_version = 2$query$, 'admin changes accepted version');
SELECT is((SELECT accepted_version FROM app_installations), 2::bigint, 'accepted version changed');
SELECT lives_ok($query$INSERT INTO agent_consents VALUES ('10000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', NULL, 40)$query$, 'user consents for own installation');
SELECT throws_ok($query$INSERT INTO agent_consents VALUES ('10000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', NULL, 40)$query$, '42501', NULL, 'user cannot consent for another user');
SELECT throws_ok($query$UPDATE agent_consents SET user_id = '10000000-0000-7000-8000-000000000002'$query$, '42501', NULL, 'consent identity cannot be reassigned');
SELECT lives_ok($query$UPDATE agent_consents SET allowance_percent = 30, expires_at = now() + interval '1 day'$query$, 'user adjusts own consent');
SELECT lives_ok($query$UPDATE users SET agent_share_percent = 60 WHERE id = '10000000-0000-7000-8000-000000000001'$query$, 'user adjusts own aggregate share');
SELECT is_empty($query$UPDATE users SET agent_share_percent = 100 WHERE id = '10000000-0000-7000-8000-000000000002' RETURNING id$query$, 'user cannot adjust another aggregate share');
SELECT throws_ok($query$INSERT INTO app_blocks VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', NULL)$query$, '42501', NULL, 'ordinary admin cannot block an app globally');
RESET ROLE;
INSERT INTO platform_operators (id) VALUES ('10000000-0000-7000-8000-000000000002');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT lives_ok($query$INSERT INTO app_blocks VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', NULL)$query$, 'platform operator blocks app');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SELECT set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.app_id', '80000000-0000-7000-8000-000000000001', true);
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.installation_id', '90000000-0000-7000-8000-000000000001', true);
SELECT set_config('app.bot_list', '', true);
SET ROLE delegated;
SELECT is((SELECT count(*) FROM app_blocks), 1::bigint, 'delegated reads its live app block without a list');
SELECT is((SELECT allowance_percent FROM agent_consents), 30, 'delegated reads own consent despite live app block');
SELECT throws_ok($query$UPDATE agent_consents SET allowance_percent = 100$query$, '42501', NULL, 'delegated cannot enlarge consent');
SELECT throws_ok($query$INSERT INTO agent_consents DEFAULT VALUES$query$, '42501', NULL, 'delegated cannot create consent');
SELECT throws_ok($query$DELETE FROM agent_consents$query$, '42501', NULL, 'delegated cannot delete consent');
RESET ROLE;
SET ROLE bot;
SELECT is((SELECT count(*) FROM app_blocks), 1::bigint, 'bot reads its live app block without a list');
RESET ROLE;
SET ROLE bot_installation;
SELECT is((SELECT count(*) FROM app_blocks), 1::bigint, 'installation reads its live app block without a list');
RESET ROLE;
SELECT is(has_table_privilege(kind, relation, 'SELECT'), (kind = 'anon' AND relation IN ('apps', 'app_list_versions', 'app_list_entries')) OR (kind = 'delegated' AND relation = 'app_installations'), kind || ' exact registry read grant on ' || relation)
FROM (VALUES ('anon'), ('delegated')) kinds(kind)
CROSS JOIN (VALUES ('apps'), ('app_installations'), ('app_registration_codes'), ('app_list_versions'), ('app_list_entries'), ('installation_optional_tables')) relations(relation);
SELECT ok(NOT has_any_column_privilege(kind, relation, operation), kind || ' lacks ' || operation || ' on ' || relation)
FROM (VALUES ('anon'), ('bot'), ('bot_installation'), ('delegated')) kinds(kind)
CROSS JOIN (VALUES ('apps'), ('app_installations'), ('app_registration_codes'), ('app_list_versions'), ('app_list_entries'), ('installation_optional_tables'), ('agent_consents'), ('app_blocks')) relations(relation)
CROSS JOIN (VALUES ('INSERT'), ('UPDATE')) operations(operation);
SELECT ok(NOT has_table_privilege(kind, relation, 'DELETE'), kind || ' cannot delete ' || relation)
FROM (VALUES ('anon'), ('bot'), ('bot_installation'), ('delegated'), ('authenticated'), ('app_registrar')) kinds(kind)
CROSS JOIN (VALUES ('app_list_versions'), ('app_list_entries')) relations(relation);
SELECT ok(NOT has_table_privilege(kind, 'agent_consents', 'SELECT'), kind || ' cannot read consent')
FROM (VALUES ('anon'), ('bot'), ('bot_installation')) kinds(kind);
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT is((SELECT count(*) FROM agent_consents), 0::bigint, 'another user cannot read consent');
SELECT is_empty($query$UPDATE agent_consents SET allowance_percent = 100 RETURNING user_id$query$, 'another user cannot adjust consent');
SELECT is_empty($query$DELETE FROM agent_consents RETURNING user_id$query$, 'another user cannot revoke consent');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT lives_ok($query$UPDATE app_blocks SET expires_at = now() - interval '1 second'$query$, 'platform operator lifts block');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'other registry');
INSERT INTO app_blocks VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000002', NULL);
INSERT INTO app_list_versions VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 1);
INSERT INTO app_list_entries VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 1, 'users', 'read', false);
SELECT set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.app_id', '80000000-0000-7000-8000-000000000001', true);
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.installation_id', '90000000-0000-7000-8000-000000000001', true);
SELECT set_config('app.bot_list', 'apps:read,app_installations:read,app_list_versions:read,app_list_entries:read,installation_optional_tables:read', true);
SET ROLE bot;
SELECT is((SELECT count(*) FROM app_blocks), 1::bigint, 'bot reads only its own lifted block');
SELECT is((SELECT count(*) FROM app_list_versions), 2::bigint, 'bot reads only its own versions');
SELECT is((SELECT count(*) FROM app_list_entries), 1::bigint, 'bot reads only its own entries');
SELECT throws_ok($query$INSERT INTO app_list_versions DEFAULT VALUES$query$, '42501', NULL, 'bot cannot register versions');
RESET ROLE;
SET ROLE bot_installation;
SELECT is((SELECT count(*) FROM app_blocks), 1::bigint, 'installation reads only its own lifted block');
SELECT is((SELECT count(*) FROM app_list_versions), 2::bigint, 'installation reads only its own app versions');
SELECT is((SELECT count(*) FROM app_list_entries), 1::bigint, 'installation reads only its own app entries');
RESET ROLE;
SELECT is(has_table_privilege(kind, relation, 'SELECT'), expected, kind || ' exact read grant on ' || relation)
FROM (VALUES ('anon'), ('authenticated'), ('bot'), ('bot_installation'), ('delegated')) kinds(kind)
CROSS JOIN (VALUES ('app_registration_codes'), ('app_list_versions'), ('app_list_entries'), ('installation_optional_tables'), ('agent_consents'), ('app_blocks')) relations(relation)
CROSS JOIN LATERAL (SELECT CASE
  WHEN kind = 'authenticated' THEN true
  WHEN kind = 'anon' THEN relation IN ('app_list_versions', 'app_list_entries')
  WHEN relation = 'app_blocks' THEN kind IN ('bot', 'bot_installation', 'delegated')
  WHEN relation = 'agent_consents' THEN kind = 'delegated'
  WHEN relation IN ('app_list_versions', 'app_list_entries', 'installation_optional_tables') THEN kind IN ('bot', 'bot_installation')
  ELSE false END AS expected) permissions;
SELECT ok(NOT has_column_privilege('authenticated', 'apps', 'public_key', 'INSERT'), 'human key insertion is absent at column level');
SELECT ok(NOT has_column_privilege('app_registrar', 'app_wake_endpoints', 'wake_url', 'UPDATE'), 'registrar cannot update wake endpoint');
SELECT ok(NOT has_column_privilege('app_registrar', 'apps', 'organization_id', 'UPDATE'), 'registrar cannot change app owner');
SELECT ok(NOT has_column_privilege('authenticated', 'app_installations', 'app_id', 'UPDATE'), 'admin cannot reassign installation app');
SELECT ok(NOT has_column_privilege('authenticated', 'agent_consents', 'installation_id', 'UPDATE'), 'user cannot reassign consent installation');
INSERT INTO user_blocks (organization_namespace_id, organization_id, user_id) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001');
SET ROLE delegated;
SELECT is((SELECT count(*) FROM agent_consents), 1::bigint, 'organization block does not hide delegated consent input');
SELECT is((SELECT count(*) FROM app_blocks), 1::bigint, 'organization block does not hide own app block input');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT is((SELECT count(*) FROM app_list_versions), 0::bigint, 'organization block hides list versions');
SELECT is((SELECT count(*) FROM app_list_entries), 0::bigint, 'organization block hides list entries');
SELECT is((SELECT count(*) FROM agent_consents), 1::bigint, 'organization block preserves human consent visibility');
SELECT is_empty($query$UPDATE agent_consents SET allowance_percent = 50 RETURNING user_id$query$, 'organization block prevents consent updates');
RESET ROLE;
DELETE FROM user_blocks;
SET ROLE authenticated;
SELECT lives_ok($query$DELETE FROM agent_consents$query$, 'user revokes own consent');
SELECT is((SELECT count(*) FROM agent_consents), 0::bigint, 'revoked consent is removed');
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
SELECT * FROM finish();
ROLLBACK;
