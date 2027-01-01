BEGIN;
SET search_path = public, authz, test_tools;
\i /schema/tests/fixture.sql
SELECT no_plan();
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001','10000000-0000-7000-8000-000000000002');
SET ROLE account_auditor;
SELECT authz.record_account_event('logged_in','30000000-0000-7000-8000-000000000001','10000000-0000-7000-8000-000000000001',NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,'oidc','https://issuer.example',NULL);
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT is((SELECT count(*) FROM account_events),1::bigint,'user reads own account history');
SELECT throws_ok($query$INSERT INTO account_events(operation,user_id) VALUES ('logged_in','10000000-0000-7000-8000-000000000001')$query$,'42501',NULL,'caller cannot fabricate account events');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SELECT is((SELECT count(*) FROM account_events),0::bigint,'account history is private');
RESET ROLE;
INSERT INTO platform_operators VALUES ('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT is((SELECT count(*) FROM account_events),1::bigint,'operator reads account history');
RESET ROLE;
DELETE FROM users WHERE id='10000000-0000-7000-8000-000000000001';
SELECT is((SELECT count(*) FROM account_events),1::bigint,'account events survive user deletion');
SET ROLE account_auditor;
SELECT authz.record_account_event('banned','30000000-0000-7000-8000-000000000003','10000000-0000-7000-8000-000000000002',NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,'failed_renewal 5 per 300s');
SELECT results_eq($query$SELECT operation::text,reason FROM authz.account_events_for_session('30000000-0000-7000-8000-000000000003')$query$,
  $expected$VALUES ('banned','failed_renewal 5 per 300s'::text)$expected$,'the auditor records and reads back an event reason');
SELECT throws_ok($query$SELECT authz.record_account_event('banned',NULL,'10000000-0000-7000-8000-000000000002',NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,'')$query$,'23514',NULL,'an empty event reason is refused');
SELECT throws_ok($query$SELECT authz.record_account_event('banned',NULL,'10000000-0000-7000-8000-000000000002',NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,repeat('x',256))$query$,'23514',NULL,'an event reason over 255 characters is refused');
RESET ROLE;
SELECT ok(label = ANY(enum_range(NULL::authz.account_operation)::text[]),'account operation exists ' || label)
FROM (VALUES ('bot_registered'),('bot_list_registered'),('bot_key_rotated'),('bot_removed'),('bot_login_refused')) AS operations(label);
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='account_events'::regclass AND contype='f'),'account attribution has no foreign keys');
SELECT ok(NOT EXISTS(SELECT FROM pg_roles role JOIN pg_class relation ON relation.oid='account_events'::regclass
  WHERE role.oid<>relation.relowner AND role.rolname<>'pg_write_all_data'
    AND has_table_privilege(role.oid,relation.oid,'UPDATE,DELETE,TRUNCATE')),
  'only the table owner and builtin data writer can rewrite the account audit trail');
SELECT ok(NOT role.rolsuper AND NOT pg_has_role(role.oid,'pg_write_all_data','MEMBER')
  AND NOT pg_has_role(role.oid,'pg_read_all_data','MEMBER') AND NOT pg_has_role(role.oid,'pg_maintain','MEMBER'),
  role.rolname || ' has no builtin data authority or superuser status')
FROM pg_roles role WHERE role.rolname IN ('anon','authenticated','bot','bot_installation','delegated',
  'authz_owner','authz_writer','identity_writer','app_registrar',
  'account_service','enrolment_service','account_auditor','abuse_service','claim_service');
SET ROLE account_service;
SELECT authz.create_login_session('30000000-0000-7000-8000-000000000002','10000000-0000-7000-8000-000000000002',sha256('audit refresh'::bytea),now()+interval '1 hour',now()+interval '1 day','oidc','https://issuer.example',NULL);
SELECT authz.refresh_login_session('30000000-0000-7000-8000-000000000002',sha256('audit refresh'::bytea),sha256('audit next'::bytea),now()+interval '2 hours');
RESET ROLE;
SET ROLE enrolment_service;
SELECT authz.enrol_device('10000000-0000-7000-8000-000000000002','30000000-0000-7000-8000-000000000002','audit public key'::bytea,'unproven','');
SELECT authz.renew_device(sha256('audit public key'::bytea),'10000000-0000-7000-8000-000000000002','30000000-0000-7000-8000-000000000002','*');
RESET ROLE;
SET ROLE account_service;
SELECT authz.revoke_login_session('30000000-0000-7000-8000-000000000002','logged_out');
RESET ROLE;
SELECT is((SELECT count(*) FROM platform_audit_events WHERE table_name='login_sessions' AND operation='INSERT'),1::bigint,'session creation is audited');
SELECT is((SELECT count(*) FROM platform_audit_events WHERE table_name='login_sessions' AND operation='UPDATE'),2::bigint,'session refresh and revocation are audited');
SELECT ok(NOT EXISTS(SELECT FROM platform_audit_events WHERE table_name='login_sessions' AND (old_row ?| ARRAY['current_refresh_hash','previous_refresh_hash','verified_email'] OR new_row ?| ARRAY['current_refresh_hash','previous_refresh_hash','verified_email'])),'session audit rows contain no refresh hash or verified email');
SELECT is((SELECT count(*) FROM platform_audit_events WHERE table_name='device_enrolments'),2::bigint,'enrolment creation and scope change are audited');
SELECT is_empty($query$SELECT format('%s.%s', trigger.tgrelid::regclass, attribute.attname) FROM pg_trigger trigger JOIN pg_attribute attribute ON attribute.attrelid = trigger.tgrelid AND attribute.attnum > 0 AND NOT attribute.attisdropped WHERE trigger.tgfoid = 'authz_write.record_platform_audit_event()'::regprocedure AND NOT has_column_privilege('authenticated', trigger.tgrelid, attribute.attnum, 'SELECT')$query$,'whole-row platform audit covers only tables operators read in full');
SELECT set_eq($query$SELECT attribute.attname::TEXT FROM pg_attribute attribute WHERE attribute.attrelid = 'login_sessions'::regclass AND attribute.attnum > 0 AND NOT attribute.attisdropped AND NOT has_column_privilege('authenticated', 'login_sessions'::regclass, attribute.attnum, 'SELECT')$query$,ARRAY['current_refresh_hash','verified_email'],'the login session audit drops every column operators may not read');
SELECT set_eq($query$SELECT tgname::TEXT FROM pg_trigger WHERE tgfoid = 'authz_write.record_login_session_audit_event()'::regprocedure$query$,ARRAY['login_sessions_row_audit','login_sessions_update_audit'],'login session audit triggers use the redacting function');
SELECT * FROM finish();
ROLLBACK;
