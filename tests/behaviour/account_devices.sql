BEGIN;
SET search_path = public, authz, test_tools;
\i /schema/tests/fixture.sql
SELECT no_plan();
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001','10000000-0000-7000-8000-000000000002');
SET ROLE account_service;
SELECT authz.create_login_session('30000000-0000-7000-8000-000000000001','10000000-0000-7000-8000-000000000001',sha256('refresh'::bytea),now()+interval '1 hour',now()+interval '1 day','oidc','https://issuer.example',NULL);
SELECT authz.store_provider_tokens('30000000-0000-7000-8000-000000000001','https://issuer.example','access secret','refresh secret',now()+interval '1 hour');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT is((SELECT count(id) FROM login_sessions),1::bigint,'user reads own session metadata');
SELECT throws_ok('SELECT current_refresh_hash FROM login_sessions','42501',NULL,'refresh hashes are not caller readable');
SELECT throws_ok('SELECT access_token FROM login_provider_tokens','42501',NULL,'provider tokens are not caller readable');
SELECT throws_ok('UPDATE login_sessions SET absolute_deadline=now()+interval ''2 days''','42501',NULL,'user cannot extend deadlines');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SELECT is((SELECT count(id) FROM login_sessions),0::bigint,'user cannot read another session');
RESET ROLE;
SET ROLE enrolment_service;
SELECT authz.enrol_device('10000000-0000-7000-8000-000000000001','30000000-0000-7000-8000-000000000001','public key'::bytea,'unproven','resources:read');
SELECT authz.issue_device_certificate(decode(repeat('01',16),'hex'),sha256('public key'::bytea),sha256('issuer'::bytea),now()+interval '1 hour');
SELECT is(authz.next_device_certificate_number(sha256('issuer'::bytea)),1::bigint,'issuer starts at one');
SELECT is(authz.next_device_certificate_number(sha256('issuer'::bytea)),2::bigint,'issuer numbers increase');
SELECT throws_ok($query$SELECT authz.enrol_device('10000000-0000-7000-8000-000000000002','30000000-0000-7000-8000-000000000001','public key'::bytea,'unproven','resources:read')$query$,'23514',NULL,'key ownership cannot change');
SELECT authz.renew_device(sha256('public key'::bytea),'10000000-0000-7000-8000-000000000001','30000000-0000-7000-8000-000000000001','resources:read,resources:update');
RESET ROLE;
SELECT is((SELECT id FROM device_enrolments),sha256('public key'::bytea),'enrolment function derives the key hash');
SET ROLE anon;
SELECT throws_ok('INSERT INTO device_enrolments DEFAULT VALUES','42501',NULL,'anon cannot insert an enrolment');
RESET ROLE;
SET ROLE authenticated;
SELECT throws_ok('INSERT INTO device_enrolments DEFAULT VALUES','42501',NULL,'authenticated cannot insert an enrolment');
RESET ROLE;
SET ROLE bot;
SELECT throws_ok('INSERT INTO device_enrolments DEFAULT VALUES','42501',NULL,'bot cannot insert an enrolment');
RESET ROLE;
SET ROLE bot_installation;
SELECT throws_ok('INSERT INTO device_enrolments DEFAULT VALUES','42501',NULL,'bot_installation cannot insert an enrolment');
RESET ROLE;
SET ROLE delegated;
SELECT throws_ok('INSERT INTO device_enrolments DEFAULT VALUES','42501',NULL,'delegated cannot insert an enrolment');
RESET ROLE;
SELECT is((SELECT attestation::text FROM device_enrolments),'unproven','renewal preserves first attestation');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT is((SELECT count(id) FROM device_enrolments),1::bigint,'owner reads device metadata');
SELECT throws_ok('UPDATE device_enrolments SET revoked_at=now()','42501',NULL,'device revocation requires service');
RESET ROLE;
SELECT ok(NOT has_table_privilege(kind,table_name,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE'),kind || ' has no credential grant on ' || table_name)
FROM (VALUES ('anon'),('bot'),('bot_installation'),('delegated')) AS kinds(kind)
CROSS JOIN (VALUES ('login_sessions'),('login_provider_tokens'),('device_enrolments'),('device_enrolment_scopes'),('device_certificates'),('device_certificate_numbers'),('revoked_device_certificates')) AS tables(table_name);
SELECT ok(NOT has_table_privilege(service,table_name,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE'),service || ' accesses ' || table_name || ' through functions')
FROM (VALUES ('account_service'),('enrolment_service'),('account_auditor'),('abuse_service')) AS services(service)
CROSS JOIN (VALUES ('login_sessions'),('login_provider_tokens'),('device_enrolments'),('device_enrolment_scopes'),('device_certificates'),('device_certificate_numbers'),('revoked_device_certificates'),('account_events')) AS tables(table_name);
SELECT is((SELECT count(*) FROM device_enrolment_scopes),2::bigint,'restricted scope has typed rows');
SELECT throws_ok('UPDATE device_enrolments SET unrestricted=true',
  CASE WHEN current_setting('server_version_num')::integer >= 180000 THEN '23001' ELSE '23503' END,
  NULL,'scope children prohibit unrestricted parent');
SET ROLE enrolment_service;
SELECT results_eq($query$SELECT table_name,verb::text FROM authz.device_enrolment_scopes(sha256('public key'::bytea)) ORDER BY table_name,verb$query$,$query$VALUES ('resources'::text,'read'::text),('resources'::text,'update'::text)$query$,'service reads exactly the restricted scope');
SELECT is((SELECT count(*) FROM authz.device_enrolment_scopes(sha256('unknown key'::bytea))),0::bigint,'unknown enrolment has no scope rows');
SELECT authz.renew_device(sha256('public key'::bytea),'10000000-0000-7000-8000-000000000001','30000000-0000-7000-8000-000000000001','*');
SELECT is((SELECT count(*) FROM authz.device_enrolment_scopes(sha256('public key'::bytea))),0::bigint,'unrestricted enrolment has no scope rows');
RESET ROLE;
SELECT ok((SELECT unrestricted FROM device_enrolments),'wildcard scope sets unrestricted flag');
SELECT is((SELECT count(*) FROM device_enrolment_scopes),0::bigint,'wildcard scope clears child rows');
SELECT throws_ok($query$INSERT INTO device_enrolment_scopes(enrolment_id,table_name,verb) VALUES (sha256('public key'::bytea),'resources','read')$query$,'23503',NULL,'unrestricted enrolment refuses child scope');
SET ROLE enrolment_service;
SELECT lives_ok($query$SELECT authz.renew_device(sha256('public key'::bytea),'10000000-0000-7000-8000-000000000001','30000000-0000-7000-8000-000000000001','resources:insert')$query$,'device scope admits an insert without a read');
SELECT authz.renew_device(sha256('public key'::bytea),'10000000-0000-7000-8000-000000000001','30000000-0000-7000-8000-000000000001','');
SELECT throws_ok($query$SELECT authz.renew_device(sha256('public key'::bytea),'10000000-0000-7000-8000-000000000001','30000000-0000-7000-8000-000000000001','resources:update')$query$,'23514',NULL,'device scope refuses blind updates');
RESET ROLE;
SELECT ok((SELECT NOT unrestricted FROM device_enrolments),'empty scope is restricted');
SELECT is((SELECT count(*) FROM device_enrolment_scopes),0::bigint,'empty scope grants no verbs');
CREATE TABLE test_session_descriptors (
  id UUID PRIMARY KEY REFERENCES login_sessions(id) ON DELETE CASCADE,
  label TEXT NOT NULL
);
CREATE TABLE test_device_descriptors (
  id BYTEA PRIMARY KEY REFERENCES device_enrolments(id) ON DELETE CASCADE,
  label TEXT NOT NULL
);
INSERT INTO test_session_descriptors VALUES ('30000000-0000-7000-8000-000000000001','browser');
INSERT INTO test_device_descriptors VALUES (sha256('public key'::bytea),'phone');
SELECT lives_ok($query$UPDATE test_device_descriptors SET label='renewed phone'$query$,'deployment descriptor can change independently');
SET ROLE enrolment_service;
SELECT results_eq($query$SELECT device_revoked,ended_session FROM authz.revoke_device(sha256('public key'::bytea))$query$,
  $query$VALUES (true,'30000000-0000-7000-8000-000000000001'::uuid)$query$,'device revocation answers the live session it ends');
SELECT results_eq($query$SELECT device_revoked,ended_session FROM authz.revoke_device(sha256('public key'::bytea))$query$,
  $query$VALUES (false,NULL::uuid)$query$,'repeated device revocation changes nothing');
SELECT results_eq($query$SELECT device_revoked,ended_session FROM authz.revoke_device(sha256('unknown key'::bytea))$query$,
  $query$VALUES (false,NULL::uuid)$query$,'unknown device revocation changes nothing');
SELECT throws_ok($query$SELECT authz.renew_device(sha256('public key'::bytea),'10000000-0000-7000-8000-000000000001','30000000-0000-7000-8000-000000000001','resources:read')$query$,'23514',NULL,'revoked devices cannot renew');
SELECT throws_ok($query$SELECT authz.purge_revoked_device_certificates(interval '-1 second')$query$,'23514',NULL,'purge refuses negative skew');
SELECT throws_ok($query$SELECT authz.purge_revoked_device_certificates(interval '1 month')$query$,'23514',NULL,'purge refuses calendar months');
SELECT throws_ok($query$SELECT authz.purge_revoked_device_certificates(interval '1 day')$query$,'23514',NULL,'purge refuses calendar days');
SELECT throws_ok($query$SELECT * FROM authz.revoked_device_certificates(sha256('issuer'::bytea),interval '1 month')$query$,'23514',NULL,'revoked list refuses calendar months');
SELECT throws_ok($query$SELECT * FROM authz.revoked_device_certificates(sha256('issuer'::bytea),interval '1 day')$query$,'23514',NULL,'revoked list refuses calendar days');
SELECT lives_ok($query$SELECT authz.purge_revoked_device_certificates(interval '90 seconds')$query$,'purge accepts clock seconds');
SELECT lives_ok($query$SELECT * FROM authz.revoked_device_certificates(sha256('issuer'::bytea),interval '90 seconds')$query$,'revoked list accepts clock seconds');
RESET ROLE;
SELECT ok((SELECT revoked_at IS NOT NULL FROM login_sessions),'device revocation ends its session');
SELECT is((SELECT count(*) FROM login_provider_tokens),0::bigint,'session revocation erases provider credentials');
SELECT is((SELECT count(*) FROM revoked_device_certificates),1::bigint,'revocation retains certificate evidence');
UPDATE revoked_device_certificates SET expires_at=now()-interval '1 minute';
DELETE FROM users WHERE id='10000000-0000-7000-8000-000000000001';
SELECT is((SELECT count(*) FROM login_sessions),0::bigint,'user deletion cascades sessions');
SELECT is((SELECT count(*) FROM device_enrolments),0::bigint,'user deletion cascades enrolments');
SELECT is((SELECT count(*) FROM device_certificates),0::bigint,'user deletion cascades certificates');
SELECT is((SELECT count(*) FROM revoked_device_certificates),1::bigint,'revocation evidence survives user deletion');
SELECT is((SELECT count(*) FROM test_session_descriptors),0::bigint,'session descriptor follows session lifetime');
SELECT is((SELECT count(*) FROM test_device_descriptors),0::bigint,'device descriptor follows enrolment lifetime');
SET ROLE enrolment_service;
SELECT is((SELECT count(*) FROM authz.revoked_device_certificates(sha256('issuer'::bytea),interval '5 minutes')),1::bigint,'revoked serial remains listed inside acceptance window');
SELECT is(authz.purge_revoked_device_certificates(interval '5 minutes'),0::bigint,'purge keeps serial inside acceptance window');
SELECT is(authz.purge_revoked_device_certificates(interval '0 seconds'),1::bigint,'purge removes serial outside acceptance window');
RESET ROLE;
SELECT ok(NOT has_function_privilege(kind,procedure.oid,'EXECUTE'),kind || ' cannot execute ' || procedure.proname)
FROM pg_proc procedure JOIN pg_namespace namespace ON namespace.oid=procedure.pronamespace
CROSS JOIN (VALUES ('anon'),('authenticated'),('bot'),('bot_installation'),('delegated')) AS kinds(kind)
WHERE namespace.nspname='authz' AND procedure.proname = ANY(ARRAY[
  'account_events_for_session','create_login_session','delete_provider_tokens','device_certificates_for_key',
  'device_enrolment','device_enrolment_scopes','devices_for_user','enrol_device','impose_platform_user_block','issue_device_certificate',
  'lift_platform_user_block','lock_login_session','login_session','login_sessions_of','next_device_certificate_number','platform_user_block',
  'provider_tokens','purge_revoked_device_certificates','record_account_event','refresh_login_session',
  'renew_device','revoke_device','revoke_every_login_session','revoke_login_session','revoke_login_sessions','revoked_device_certificates',
  'store_provider_tokens'
]);
SET ROLE account_service;
SELECT authz.create_login_session('30000000-0000-7000-8000-000000000002','10000000-0000-7000-8000-000000000002',sha256('boundary refresh'::bytea),now()+interval '1 hour',now()+interval '1 day','oidc','https://issuer.example',NULL);
RESET ROLE;
SET ROLE enrolment_service;
SELECT lives_ok($query$SELECT authz.enrol_device('10000000-0000-7000-8000-000000000002','30000000-0000-7000-8000-000000000002',decode(repeat('01',4096),'hex'),'unproven','')$query$,'4096-byte public keys are accepted');
SELECT throws_ok($query$SELECT authz.enrol_device('10000000-0000-7000-8000-000000000002','30000000-0000-7000-8000-000000000002',decode(repeat('01',4097),'hex'),'unproven','')$query$,'23514',NULL,'4097-byte public keys are refused');
RESET ROLE;
SET ROLE account_service;
SELECT authz.revoke_login_session('30000000-0000-7000-8000-000000000002','logged_out');
RESET ROLE;
SET ROLE enrolment_service;
SELECT results_eq($query$SELECT device_revoked,ended_session FROM authz.revoke_device(sha256(decode(repeat('01',4096),'hex')))$query$,
  $query$VALUES (true,NULL::uuid)$query$,'device revocation answers no session when its session already ended');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
