\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT no_plan();
\set admin 10000000-0000-7000-8000-000000000001
\set issuer 10000000-0000-7000-8000-000000000002
\set organization 20000000-0000-7000-8000-000000000001
\set app 80000000-0000-7000-8000-000000000001
SELECT pg_temp.provision(:'admin', :'issuer');
SELECT pg_temp.namespace_of(:'admin') AS namespace \gset
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT pg_temp.found_organization(:'namespace', :'organization');
SELECT pg_temp.add_member(:'namespace', :'organization', :'issuer');
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
  VALUES (:'namespace', :'organization', 'organization', :'namespace', :'organization', :'issuer', 'admin');
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name)
  VALUES (:'namespace', :'app', :'namespace', :'organization', 'redeemed');
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;

-- Issues a code whose text is its secret, as the second admin.
CREATE FUNCTION pg_temp.issue(secret TEXT, expiration TIMESTAMPTZ DEFAULT now() + interval '30 minutes') RETURNS VOID LANGUAGE sql AS $$
  INSERT INTO public.app_registration_codes
    (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, code_hash, created_by_id, expires_at)
  SELECT namespace_id, gen_random_uuid(), namespace_id, id, organization_namespace_id, organization_id, sha256(secret::BYTEA),
    '10000000-0000-7000-8000-000000000002', expiration FROM public.apps WHERE name = 'redeemed'
$$;
CREATE FUNCTION pg_temp.key(filler TEXT) RETURNS BYTEA LANGUAGE sql IMMUTABLE AS $$ SELECT decode(repeat(filler, 32), 'hex') $$;
CREATE FUNCTION pg_temp.entries(VARIADIC entries TEXT[]) RETURNS JSONB LANGUAGE sql IMMUTABLE AS $$
  SELECT jsonb_agg(jsonb_build_object('table_name', split_part(entry, ':', 1), 'verb', split_part(entry, ':', 2),
    'optional', split_part(entry, ':', 3) = 'optional')) FROM unnest(entries) entry
$$;
GRANT EXECUTE ON FUNCTION pg_temp.key(TEXT), pg_temp.entries(TEXT[]) TO app_registrar;

SELECT pg_temp.issue('first');
SET ROLE app_registrar;
SELECT results_eq($query$SELECT app_id, key_registration::TEXT, published_version
    FROM authz.redeem_registration_code('first', pg_temp.key('01'), pg_temp.entries('resources:insert'))$query$,
  $expected$VALUES ('80000000-0000-7000-8000-000000000001'::UUID, 'registered', 1::BIGINT)$expected$, 'a first code registers a key and an insert-only list');
RESET ROLE;
SELECT is((SELECT count(*) FROM app_registration_codes), 0::BIGINT, 'a redeemed code is spent');

SELECT set_config('test.namespace', :'namespace', true);
SELECT pg_temp.issue('unchanged');
SELECT ctid::TEXT AS app_tuple FROM apps \gset
SET ROLE app_registrar;
SELECT results_eq($query$SELECT app_namespace_id::TEXT, key_registration::TEXT, published_version
    FROM authz.redeem_registration_code('unchanged', pg_temp.key('01'), pg_temp.entries('resources:insert'))$query$,
  $expected$SELECT current_setting('test.namespace'), 'unchanged', NULL::BIGINT$expected$, 'the stored key with an equal list changes nothing');
RESET ROLE;
SELECT is((SELECT ctid::TEXT FROM apps), :'app_tuple', 'an unchanged key leaves the app row unwritten');
SELECT is((SELECT count(*) FROM app_registration_codes), 0::BIGINT, 'an unchanged registration spends its code');

SELECT pg_temp.issue('rotation');
SET ROLE app_registrar;
SELECT results_eq($query$SELECT key_registration::TEXT, published_version
    FROM authz.redeem_registration_code('rotation', pg_temp.key('02'), pg_temp.entries('resources:insert'))$query$,
  $expected$VALUES ('rotated', NULL::BIGINT)$expected$, 'a new key with an equal list rotates without a version');
RESET ROLE;
SELECT is((SELECT public_key FROM apps), pg_temp.key('02'), 'rotation replaces the stored key');

SET CONSTRAINTS ALL DEFERRED;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
  SELECT namespace_id, '90000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
SET CONSTRAINTS ALL IMMEDIATE;
SELECT pg_temp.issue('relist');
SET ROLE app_registrar;
SELECT results_eq($query$SELECT key_registration::TEXT, published_version
    FROM authz.redeem_registration_code('relist', pg_temp.key('02'), pg_temp.entries('resources:insert', 'users:read:optional'))$query$,
  $expected$VALUES ('unchanged', 2::BIGINT)$expected$, 'a longer list publishes the next version');
RESET ROLE;
SELECT results_eq('SELECT version, table_name, verb::TEXT, optional FROM app_list_entries ORDER BY version, table_name',
  $expected$VALUES (1::BIGINT, 'resources', 'insert', false), (2::BIGINT, 'resources', 'insert', false), (2::BIGINT, 'users', 'read', true)$expected$,
  'the new version holds the presented entries and the earlier one stays');
SELECT is((SELECT accepted_version FROM app_installations), 1::BIGINT, 'installations keep their accepted version');

SELECT pg_temp.issue('reordered');
SET ROLE app_registrar;
SELECT is((SELECT published_version FROM authz.redeem_registration_code('reordered', pg_temp.key('02'),
  pg_temp.entries('users:read:optional', 'resources:insert'))), NULL::BIGINT, 'the order of entries does not matter');
RESET ROLE;
SELECT pg_temp.issue('optionality');
SET ROLE app_registrar;
SELECT is((SELECT published_version FROM authz.redeem_registration_code('optionality', pg_temp.key('02'),
  pg_temp.entries('users:read', 'resources:insert'))), 3::BIGINT, 'a changed optional flag publishes a version');
RESET ROLE;
SELECT pg_temp.issue('shorter');
SET ROLE app_registrar;
SELECT is((SELECT published_version FROM authz.redeem_registration_code('shorter', pg_temp.key('02'), '[]')), 4::BIGINT, 'a shorter list publishes a version');
RESET ROLE;

SELECT pg_temp.issue('refused');
SET ROLE app_registrar;
SELECT throws_ok($query$SELECT authz.redeem_registration_code('refused', pg_temp.key('03'), pg_temp.entries('resources:insert', 'resources:update'))$query$,
  '23514', 'entries other than read and insert require a read entry on the same table', 'an update without a read is refused');
SELECT throws_ok($query$SELECT authz.redeem_registration_code('refused', pg_temp.key('03'), NULL)$query$,
  '23514', 'list entries must be an array', 'a missing list is no empty list');
SELECT throws_ok($query$SELECT authz.redeem_registration_code(NULL, pg_temp.key('03'), '[]')$query$,
  '28000', 'invalid registration code', 'a missing secret names no code');
RESET ROLE;
SELECT is((SELECT public_key FROM apps), pg_temp.key('02'), 'a refused list leaves the key');
SELECT is((SELECT max(version) FROM app_list_versions), 4::BIGINT, 'a refused list leaves the versions');
SELECT is((SELECT count(*) FROM app_registration_codes), 1::BIGINT, 'a refused list leaves the code');

CREATE FUNCTION pg_temp.refused(description TEXT) RETURNS SETOF TEXT LANGUAGE plpgsql AS $$
BEGIN
  SET LOCAL ROLE app_registrar;
  RETURN NEXT throws_ok($query$SELECT authz.redeem_registration_code('refused', pg_temp.key('03'), '[]')$query$,
    '28000', 'invalid registration code', description);
  RESET ROLE;
  RETURN NEXT is((SELECT count(*) FROM public.app_registration_codes), 1::BIGINT, description || ' and keeps the code');
  RETURN NEXT is((SELECT public_key FROM public.apps), pg_temp.key('02'), description || ' and keeps the key');
END
$$;
SAVEPOINT standing;
INSERT INTO app_blocks (app_namespace_id, app_id) SELECT namespace_id, id FROM apps;
SELECT pg_temp.refused('an indefinite app block refuses redemption');
UPDATE app_blocks SET expires_at = now() + interval '1 minute';
SELECT pg_temp.refused('a live app block refuses redemption');
ROLLBACK TO SAVEPOINT standing;
INSERT INTO user_blocks (organization_namespace_id, organization_id, user_id) VALUES (:'namespace', :'organization', :'issuer');
SELECT pg_temp.refused('an organization block on the issuer refuses redemption');
ROLLBACK TO SAVEPOINT standing;
INSERT INTO platform_user_blocks (id, reason) VALUES (:'issuer', 'operator review');
SELECT pg_temp.refused('a platform block on the issuer refuses redemption');
ROLLBACK TO SAVEPOINT standing;
UPDATE user_grants SET role = 'writer' WHERE user_id = :'issuer';
SELECT pg_temp.refused('an issuer demoted from admin refuses redemption');
ROLLBACK TO SAVEPOINT standing;
UPDATE memberships SET state = 'deactivated' WHERE user_id = :'issuer';
SELECT pg_temp.refused('an issuer whose membership is deactivated refuses redemption');
ROLLBACK TO SAVEPOINT standing;

INSERT INTO app_blocks (app_namespace_id, app_id, expires_at) SELECT namespace_id, id, now() FROM apps;
INSERT INTO user_blocks (organization_namespace_id, organization_id, user_id, expires_at) VALUES (:'namespace', :'organization', :'issuer', now());
INSERT INTO platform_user_blocks (id, reason, expires_at) VALUES (:'issuer', 'operator review', now());
ALTER TABLE app_registration_codes DISABLE TRIGGER app_registration_codes_live_update;
UPDATE app_registration_codes SET expires_at = now() - interval '4 minutes';
ALTER TABLE app_registration_codes ENABLE TRIGGER app_registration_codes_live_update;
SELECT set_config('app.user_id', :'admin', true), set_config('app.installation_id', '90000000-0000-7000-8000-000000000001', true),
  set_config('app.installation_namespace_id', :'namespace', true), set_config('app.link_ids', '[]', true);
SET ROLE app_registrar;
SELECT lives_ok($query$SELECT authz.redeem_registration_code('refused', pg_temp.key('03'), '[]')$query$,
  'expired blocks refuse nothing and a code expired within the clock leeway redeems');
RESET ROLE;
SELECT results_eq($query$SELECT current_setting('app.user_id'), current_setting('app.installation_id'), current_setting('app.link_ids')$query$,
  $expected$VALUES ('10000000-0000-7000-8000-000000000001', '90000000-0000-7000-8000-000000000001', '[]')$expected$, 'redemption keeps the session identity');
SELECT * FROM finish();
ROLLBACK;
