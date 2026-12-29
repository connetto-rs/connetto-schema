\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT no_plan();

SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000003');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name)
VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'edge registry');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '20000000-0000-7000-8000-000000000002');
SELECT throws_ok($query$
  INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '80000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'foreign app')
$query$, '42501', NULL, 'another organization admin cannot publish in this organization');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');

CREATE FUNCTION pg_temp.issue_code(expiration TIMESTAMPTZ, target_app UUID DEFAULT '80000000-0000-7000-8000-000000000001', target_organization UUID DEFAULT '20000000-0000-7000-8000-000000000001', creator UUID DEFAULT '10000000-0000-7000-8000-000000000001', secret TEXT DEFAULT 'edge-secret') RETURNS VOID LANGUAGE sql AS $$
  INSERT INTO public.app_registration_codes
    (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, code_hash, created_by_id, expires_at)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), gen_random_uuid(),
    pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), target_app,
    pg_temp.namespace_of(CASE WHEN target_organization = '20000000-0000-7000-8000-000000000002' THEN '10000000-0000-7000-8000-000000000002'::uuid ELSE '10000000-0000-7000-8000-000000000001'::uuid END),
    target_organization, sha256(secret::bytea), creator, expiration)
$$;
GRANT EXECUTE ON FUNCTION pg_temp.issue_code(TIMESTAMPTZ, UUID, UUID, UUID, TEXT) TO authenticated;
SET CONSTRAINTS ALL IMMEDIATE;
SET ROLE authenticated;
SELECT throws_ok($query$SELECT pg_temp.issue_code(now() - interval '5 minutes 1 microsecond')$query$, '23514', NULL, 'a code cannot have expired beyond the clock leeway');
SAVEPOINT leeway;
SELECT lives_ok($query$SELECT pg_temp.issue_code(now() - interval '5 minutes')$query$, 'a code may have expired within the clock leeway');
ROLLBACK TO SAVEPOINT leeway;
SELECT throws_ok($query$SELECT pg_temp.issue_code(now() + interval '1 hour 5 minutes 1 microsecond')$query$, '23514', NULL, 'a code cannot exceed one hour and the clock leeway');
SELECT throws_ok($query$SELECT pg_temp.issue_code(now() + interval '1 minute', '80000000-0000-7000-8000-000000000099')$query$, '42501', NULL, 'a code requires a readable existing app');
SELECT throws_ok($query$SELECT pg_temp.issue_code(now() + interval '1 minute', '80000000-0000-7000-8000-000000000001', '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002')$query$, '42501', NULL, 'a code cannot claim another creator');
SELECT lives_ok($query$SELECT pg_temp.issue_code(now() + interval '1 hour 5 minutes')$query$, 'a code may expire one hour and the clock leeway later');
SELECT throws_ok($query$SELECT pg_temp.issue_code(now() + interval '1 minute', secret => 'second-secret')$query$, '23514', NULL, 'an app cannot have two live codes');
RESET ROLE;
SELECT ctid::text AS app_tuple FROM apps WHERE id = '80000000-0000-7000-8000-000000000001' \gset
UPDATE app_registration_codes SET expires_at = expires_at;
SELECT is((SELECT ctid::text FROM apps WHERE id = '80000000-0000-7000-8000-000000000001'), :'app_tuple', 'unchanged codes do not rewrite their app');
UPDATE app_registration_codes SET expires_at = now() + interval '30 minutes';
SELECT is((SELECT count(*) FROM audit_events WHERE table_name = 'app_registration_codes' AND operation = 'UPDATE'), 1::bigint, 'changed codes record their audit update');
UPDATE app_registration_codes SET expires_at = expires_at;
SELECT is((SELECT count(*) FROM audit_events WHERE table_name = 'app_registration_codes' AND operation = 'UPDATE'), 1::bigint, 'unchanged codes produce no audit update');
SELECT throws_ok($query$SELECT pg_temp.issue_code(now() + interval '1 minute', '80000000-0000-7000-8000-000000000001', '20000000-0000-7000-8000-000000000002', secret => 'second-secret')$query$, '23503', NULL, 'code organization must match its app even for a privileged writer');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT is((SELECT count(*) FROM app_registration_codes), 0::bigint, 'another organization admin cannot read a code');
SELECT throws_ok($query$SELECT pg_temp.issue_code(now() + interval '1 minute', '80000000-0000-7000-8000-000000000001', '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002')$query$, '42501', NULL, 'another organization admin cannot issue a code for this app');
RESET ROLE;
SELECT set_config('test.code_namespace', namespace_id::text, true), set_config('test.code_id', id::text, true) FROM app_registration_codes;
SET ROLE app_registrar;
SELECT lives_ok($query$SELECT authz.redeem_registration_code('edge-secret', decode(repeat('01',32),'hex'), '[]')$query$, 'consumption redeems exactly one code');
SELECT throws_ok($query$SELECT authz.redeem_registration_code('edge-secret', decode(repeat('01',32),'hex'), '[]')$query$, '28000', 'invalid registration code', 'a consumed code cannot be consumed twice');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
ALTER TABLE app_registration_codes DISABLE TRIGGER app_registration_codes_live;
SELECT pg_temp.issue_code(now() - interval '5 minutes');
ALTER TABLE app_registration_codes ENABLE TRIGGER app_registration_codes_live;
SET ROLE authenticated;
SELECT throws_ok($query$SELECT pg_temp.issue_code(now() + interval '1 minute', secret => 'second-secret')$query$, '23514', NULL, 'a code stays live through the clock leeway');
RESET ROLE;
DELETE FROM app_registration_codes;
ALTER TABLE app_registration_codes DISABLE TRIGGER app_registration_codes_live;
SELECT pg_temp.issue_code(now() - interval '5 minutes 1 microsecond');
ALTER TABLE app_registration_codes ENABLE TRIGGER app_registration_codes_live;
SET ROLE authenticated;
SELECT lives_ok($query$SELECT pg_temp.issue_code(now() + interval '1 microsecond', secret => 'second-secret')$query$, 'a live code can replace one expired beyond the clock leeway');
RESET ROLE;
SELECT is((SELECT count(*) FROM app_registration_codes), 2::bigint, 'expired history does not count as a live code');
DELETE FROM app_registration_codes;
ALTER TABLE app_registration_codes DISABLE TRIGGER app_registration_codes_live;
SELECT pg_temp.issue_code(now() - interval '1 day');
ALTER TABLE app_registration_codes ENABLE TRIGGER app_registration_codes_live;
SET ROLE authenticated;
SELECT lives_ok($query$SELECT pg_temp.issue_code(now() + interval '1 minute', secret => 'second-secret')$query$, 'a live code can replace an older expired code');
RESET ROLE;

INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
SELECT namespace_id, id, organization_namespace_id, organization_id, 2 FROM apps;
INSERT INTO app_list_entries (app_namespace_id, app_id, organization_namespace_id, organization_id, version, table_name, verb, optional)
SELECT namespace_id, id, organization_namespace_id, organization_id, 1, table_name, verb::authz.list_verb, optional
FROM apps CROSS JOIN (VALUES ('resources', 'read', true), ('resources', 'update', true), ('users', 'read', false)) entries(table_name, verb, optional);
SELECT lives_ok($query$INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
  SELECT namespace_id, id, organization_namespace_id, organization_id, 2147483648 FROM apps$query$, 'version headers retain a 64-bit sequence');
SELECT lives_ok($query$INSERT INTO app_list_entries (app_namespace_id, app_id, organization_namespace_id, organization_id, version, table_name, verb, optional)
  SELECT namespace_id, id, organization_namespace_id, organization_id, 2147483648, 'resources', 'read', false FROM apps$query$, 'version entries retain a 64-bit sequence');
SELECT throws_ok($query$INSERT INTO app_list_entries (app_namespace_id, app_id, organization_namespace_id, organization_id, version, table_name, verb, optional)
  SELECT namespace_id, id, organization_namespace_id, organization_id, 1, repeat('a', 64), 'read', true FROM apps$query$,
  '23514', 'new row for relation "app_list_entries" violates check constraint "app_list_entries_table_name_check"', 'list entries require a representable table name');
SET CONSTRAINTS ALL DEFERRED;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
SELECT namespace_id, installation, namespace_id, id, organization_namespace_id, organization_id, 1
FROM apps CROSS JOIN (VALUES ('90000000-0000-7000-8000-000000000001'::uuid), ('90000000-0000-7000-8000-000000000002'::uuid)) installations(installation);
SET CONSTRAINTS ALL IMMEDIATE;
SELECT lives_ok($query$UPDATE app_installations SET accepted_version = 2147483648 WHERE id = '90000000-0000-7000-8000-000000000001'$query$, 'installations accept a 64-bit version');
UPDATE app_installations SET accepted_version = 1 WHERE id = '90000000-0000-7000-8000-000000000001';
SELECT throws_ok($query$INSERT INTO installation_optional_tables SELECT namespace_id, id, organization_namespace_id, organization_id, repeat('a', 64)
  FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000001'$query$,
  '23514', 'new row for relation "installation_optional_tables" violates check constraint "installation_optional_tables_table_name_check"', 'optional acceptance requires a representable table name');
SET ROLE app_registrar;
SELECT throws_ok($query$UPDATE app_list_versions SET version = 3$query$, '42501', NULL, 'registrar cannot rewrite a version header');
SELECT throws_ok($query$DELETE FROM app_list_entries$query$, '42501', NULL, 'registrar cannot delete an entry');
RESET ROLE;
SET ROLE authenticated;
SELECT throws_ok($query$UPDATE app_list_versions SET version = 3$query$, '42501', NULL, 'admin cannot rewrite list versions');
SELECT throws_ok($query$UPDATE app_list_entries SET optional = false$query$, '42501', NULL, 'admin cannot rewrite list entries');
SELECT throws_ok($query$INSERT INTO installation_optional_tables SELECT namespace_id, id, organization_namespace_id, organization_id, 'users' FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000001'$query$, '23514', NULL, 'a required table cannot be optionally accepted');
SELECT throws_ok($query$INSERT INTO installation_optional_tables SELECT namespace_id, id, organization_namespace_id, organization_id, 'teams' FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000001'$query$, '23514', NULL, 'an absent table cannot be optionally accepted');
SELECT lives_ok($query$INSERT INTO installation_optional_tables SELECT namespace_id, id, organization_namespace_id, organization_id, 'resources' FROM app_installations$query$, 'one table acceptance covers its optional verbs');
SELECT throws_ok($query$UPDATE app_installations SET accepted_version = 2 WHERE id = '90000000-0000-7000-8000-000000000001'$query$, '23514', NULL, 'version changes cannot retain an absent optional table');
SELECT is((SELECT accepted_version FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000001'), 1::bigint, 'a refused version change retains acceptance');
DELETE FROM installation_optional_tables WHERE installation_id = '90000000-0000-7000-8000-000000000001';
SELECT lives_ok($query$UPDATE app_installations SET accepted_version = 2 WHERE id = '90000000-0000-7000-8000-000000000001'$query$, 'an empty version is installable after removing optional acceptance');
SELECT throws_ok($query$INSERT INTO installation_optional_tables SELECT namespace_id, id, organization_namespace_id, organization_id, 'resources' FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000001'$query$, '23514', NULL, 'optional acceptance checks the accepted version rather than old entries');
RESET ROLE;
SELECT ctid::text AS installation_tuple FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000002' \gset
UPDATE installation_optional_tables SET table_name = table_name WHERE installation_id = '90000000-0000-7000-8000-000000000002';
SELECT is((SELECT ctid::text FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000002'), :'installation_tuple', 'unchanged optional acceptance does not rewrite its installation');

INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id)
SELECT person, namespace_id, id, organization_namespace_id, organization_id
FROM app_installations CROSS JOIN (VALUES ('10000000-0000-7000-8000-000000000001'::uuid), ('10000000-0000-7000-8000-000000000003'::uuid)) people(person);
SELECT ctid::text AS user_tuple FROM users WHERE id = '10000000-0000-7000-8000-000000000001' \gset
UPDATE agent_consents SET allowance_percent = allowance_percent WHERE user_id = '10000000-0000-7000-8000-000000000001';
SELECT is((SELECT ctid::text FROM users WHERE id = '10000000-0000-7000-8000-000000000001'), :'user_tuple', 'unchanged consent does not rewrite its user');
SET ROLE authenticated;
SELECT throws_ok(format('UPDATE agent_consents SET %I = %I', column_name, column_name), '42501', NULL, 'consent identity column is immutable ' || column_name)
FROM (VALUES ('user_id'), ('installation_namespace_id'), ('installation_id'), ('organization_namespace_id'), ('organization_id')) columns(column_name);
SELECT is_empty($query$UPDATE agent_consents SET allowance_percent = 100 WHERE user_id = '10000000-0000-7000-8000-000000000003' RETURNING user_id$query$, 'another user consent cannot be adjusted');
SELECT is_empty($query$DELETE FROM agent_consents WHERE user_id = '10000000-0000-7000-8000-000000000003' RETURNING user_id$query$, 'another user consent cannot be deleted');
SELECT throws_ok($query$INSERT INTO agent_consents SELECT '10000000-0000-7000-8000-000000000003', installation_namespace_id, installation_id, organization_namespace_id, organization_id, NULL, NULL FROM agent_consents ON CONFLICT (user_id, installation_namespace_id, installation_id) DO UPDATE SET allowance_percent = 100$query$, '42501', NULL, 'upsert cannot change another user consent');
RESET ROLE;
SELECT set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.app_id', '80000000-0000-7000-8000-000000000001', true);
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.installation_id', '90000000-0000-7000-8000-000000000001', true);
SELECT set_config('app.bot_list', 'agent_consents:read,agent_consents:insert,agent_consents:update,agent_consents:delete', true);
SET ROLE delegated;
SELECT is((SELECT count(*) FROM agent_consents), 1::bigint, 'delegated sees only its user and installation consent');
SELECT throws_ok($query$INSERT INTO agent_consents SELECT * FROM agent_consents$query$, '42501', NULL, 'delegated cannot insert consent from a query');
SELECT throws_ok($query$INSERT INTO agent_consents SELECT * FROM agent_consents ON CONFLICT (user_id, installation_namespace_id, installation_id) DO UPDATE SET allowance_percent = 100$query$, '42501', NULL, 'delegated cannot upsert consent');
RESET ROLE;
SET ROLE bot;
SELECT throws_ok($query$INSERT INTO agent_consents DEFAULT VALUES$query$, '42501', NULL, 'bot cannot insert consent');
SELECT throws_ok($query$UPDATE agent_consents SET allowance_percent = 100$query$, '42501', NULL, 'bot cannot update consent');
SELECT throws_ok($query$DELETE FROM agent_consents$query$, '42501', NULL, 'bot cannot delete consent');
SELECT throws_ok($query$INSERT INTO agent_consents SELECT * FROM agent_consents$query$, '42501', NULL, 'bot cannot insert consent from a query');
SELECT throws_ok($query$INSERT INTO agent_consents DEFAULT VALUES ON CONFLICT (user_id, installation_namespace_id, installation_id) DO UPDATE SET allowance_percent = 100$query$, '42501', NULL, 'bot cannot upsert consent');
RESET ROLE;
SET ROLE bot_installation;
SELECT throws_ok($query$INSERT INTO agent_consents DEFAULT VALUES$query$, '42501', NULL, 'installation cannot insert consent');
SELECT throws_ok($query$UPDATE agent_consents SET allowance_percent = 100$query$, '42501', NULL, 'installation cannot update consent');
SELECT throws_ok($query$DELETE FROM agent_consents$query$, '42501', NULL, 'installation cannot delete consent');
SELECT throws_ok($query$INSERT INTO agent_consents SELECT * FROM agent_consents$query$, '42501', NULL, 'installation cannot insert consent from a query');
SELECT throws_ok($query$INSERT INTO agent_consents DEFAULT VALUES ON CONFLICT (user_id, installation_namespace_id, installation_id) DO UPDATE SET allowance_percent = 100$query$, '42501', NULL, 'installation cannot upsert consent');
RESET ROLE;

SET ROLE authenticated;
UPDATE agent_consents SET allowance_percent = 25 WHERE installation_id = '90000000-0000-7000-8000-000000000001';
UPDATE users SET agent_share_percent = 75 WHERE id = '10000000-0000-7000-8000-000000000001';
RESET ROLE;
SELECT results_eq($query$SELECT actor_id, installation_namespace_id, installation_id FROM audit_events WHERE table_name = 'agent_consents' AND operation = 'UPDATE' ORDER BY id DESC LIMIT 1$query$,
  $query$SELECT '10000000-0000-7000-8000-000000000001'::uuid, pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001'::uuid$query$, 'organization audit retains actor and installation identity');
SELECT results_eq($query$SELECT actor_id, installation_namespace_id, installation_id FROM platform_audit_events WHERE table_name = 'users' AND operation = 'UPDATE' ORDER BY id DESC LIMIT 1$query$,
  $query$SELECT '10000000-0000-7000-8000-000000000001'::uuid, pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001'::uuid$query$, 'platform audit retains actor and installation identity');
SELECT results_eq($query$SELECT table_name FROM audit_events WHERE operation = 'INSERT' AND table_name IN ('app_registration_codes', 'app_list_versions', 'app_list_entries', 'installation_optional_tables', 'agent_consents') GROUP BY table_name ORDER BY table_name$query$,
  ARRAY['agent_consents', 'app_list_entries', 'app_list_versions', 'app_registration_codes', 'installation_optional_tables'], 'every registry child records organization audit inserts');
SELECT is((SELECT count(*) FROM audit_events WHERE table_name = 'agent_consents' AND (organization_id <> '20000000-0000-7000-8000-000000000001' OR organization_namespace_id <> pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'))), 0::bigint, 'consent audit belongs to the installation organization');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SELECT lives_ok($query$DELETE FROM users WHERE id = '10000000-0000-7000-8000-000000000003'$query$, 'deleting a user cascades its consents');
SELECT is((SELECT count(*) FROM agent_consents WHERE user_id = '10000000-0000-7000-8000-000000000003'), 0::bigint, 'deleted user leaves no consent');
SELECT is((SELECT count(*) FROM agent_consents), 2::bigint, 'user deletion preserves other users consents');
SET ROLE authenticated;
SELECT lives_ok($query$DELETE FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000002'$query$, 'deleting an installation cascades its children');
RESET ROLE;
SELECT is((SELECT count(*) FROM installation_optional_tables), 0::bigint, 'installation deletion removes optional acceptance');
SELECT is((SELECT count(*) FROM agent_consents), 1::bigint, 'installation deletion preserves other installations consents');
SET ROLE authenticated;
DELETE FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000001';
SELECT lives_ok($query$DELETE FROM apps WHERE id = '80000000-0000-7000-8000-000000000001'$query$, 'deleting an uninstalled app cascades registry children');
RESET ROLE;
SELECT is((SELECT count(*) FROM app_registration_codes), 0::bigint, 'app deletion removes codes');
SELECT is((SELECT count(*) FROM app_list_versions), 0::bigint, 'app deletion removes versions');
SELECT is((SELECT count(*) FROM app_list_entries), 0::bigint, 'app deletion removes entries');
SELECT is((SELECT count(*) FROM agent_consents), 0::bigint, 'installation deletion removes remaining consents');
SELECT is((SELECT count(*) FROM audit_events WHERE table_name = 'agent_consents' AND operation = 'DELETE'), 4::bigint, 'cascade deletions retain each consent audit record');
SELECT * FROM finish();
ROLLBACK;
