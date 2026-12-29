BEGIN;
SET search_path = public, authz, test_tools;
\i /schema/tests/fixture.sql
SELECT no_plan();
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001','10000000-0000-7000-8000-000000000002',
  '10000000-0000-7000-8000-000000000003','10000000-0000-7000-8000-000000000004');
INSERT INTO platform_operators VALUES ('10000000-0000-7000-8000-000000000004');
-- The events that end the sessions of a user, by the last two digits of the session.
CREATE FUNCTION pg_temp.ends_of(principal UUID) RETURNS TABLE(session TEXT, operation TEXT) LANGUAGE sql STABLE SECURITY DEFINER AS $$
  SELECT right(event.session_id::text,2),event.operation::text FROM public.account_events event
    WHERE event.user_id=principal AND event.operation NOT IN ('logged_in','banned','ban_lifted')
$$;
SET ROLE account_service;
SELECT authz.create_login_session(session_id::uuid,user_id::uuid,sha256(session_id::bytea),now()+interval '1 hour',now()+interval '1 day','oidc','https://issuer.example',NULL)
FROM (VALUES ('30000000-0000-7000-8000-000000000011','10000000-0000-7000-8000-000000000001'),
  ('30000000-0000-7000-8000-000000000012','10000000-0000-7000-8000-000000000001'),
  ('30000000-0000-7000-8000-000000000013','10000000-0000-7000-8000-000000000001'),
  ('30000000-0000-7000-8000-000000000014','10000000-0000-7000-8000-000000000001'),
  ('30000000-0000-7000-8000-000000000015','10000000-0000-7000-8000-000000000001'),
  ('30000000-0000-7000-8000-000000000016','10000000-0000-7000-8000-000000000001'),
  ('30000000-0000-7000-8000-000000000017','10000000-0000-7000-8000-000000000001'),
  ('30000000-0000-7000-8000-000000000021','10000000-0000-7000-8000-000000000002'),
  ('30000000-0000-7000-8000-000000000022','10000000-0000-7000-8000-000000000002'),
  ('30000000-0000-7000-8000-000000000031','10000000-0000-7000-8000-000000000003'),
  ('30000000-0000-7000-8000-000000000032','10000000-0000-7000-8000-000000000003')) AS sessions(session_id,user_id);

SELECT is(authz.refresh_login_session('30000000-0000-7000-8000-000000000012',sha256('stale'::bytea),sha256('next'::bytea),now()+interval '2 hours'),
  'replayed'::authz.login_refresh,'a stale refresh hash is a replay');
SELECT is(authz.refresh_login_session('30000000-0000-7000-8000-000000000012',sha256('stale'::bytea),sha256('next'::bytea),now()+interval '2 hours'),
  'revoked'::authz.login_refresh,'a second replay meets a revoked session');
RESET ROLE;
SELECT results_eq($query$SELECT * FROM pg_temp.ends_of('10000000-0000-7000-8000-000000000001')$query$,
  $expected$VALUES ('12','token_replayed')$expected$,'a replay records one token_replayed event');

SET ROLE abuse_service;
SELECT authz.impose_platform_user_block('10000000-0000-7000-8000-000000000002',NULL,'spam','30000000-0000-7000-8000-000000000021');
RESET ROLE;
SELECT set_eq($query$SELECT * FROM pg_temp.ends_of('10000000-0000-7000-8000-000000000002')$query$,
  $expected$VALUES ('21','ended_by_ban'),('22','ended_by_ban')$expected$,'an imposed block records ended_by_ban for each session it ends');
SELECT is((SELECT count(*) FROM pg_temp.ends_of('10000000-0000-7000-8000-000000000002')),2::bigint,'an imposed block records one event per ended session');
SELECT results_eq($query$SELECT session_id,reason FROM account_events WHERE operation='banned'$query$,
  $expected$VALUES ('30000000-0000-7000-8000-000000000021'::uuid,'spam'::text)$expected$,'the block keeps its own banned event');
SET ROLE abuse_service;
SELECT authz.lift_platform_user_block('10000000-0000-7000-8000-000000000002');
RESET ROLE;

SET ROLE account_service;
SELECT authz.create_login_session('30000000-0000-7000-8000-000000000023','10000000-0000-7000-8000-000000000002',sha256('returning'::bytea),now()+interval '1 hour',now()+interval '1 day','oidc','https://issuer.example',NULL);
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000004');
SET ROLE authenticated;
INSERT INTO platform_user_blocks(id,expires_at,reason) VALUES ('10000000-0000-7000-8000-000000000002',now()-interval '1 hour','operator review');
RESET ROLE;
SELECT is((SELECT count(*) FROM pg_temp.ends_of('10000000-0000-7000-8000-000000000002')),2::bigint,'an expired block ends no session and records no end');
SET ROLE authenticated;
UPDATE platform_user_blocks SET expires_at=NULL WHERE id='10000000-0000-7000-8000-000000000002';
INSERT INTO platform_user_blocks(id,reason) VALUES ('10000000-0000-7000-8000-000000000003','operator review');
RESET ROLE;
SELECT results_eq($query$SELECT operation FROM pg_temp.ends_of('10000000-0000-7000-8000-000000000002') WHERE session='23'$query$,
  $expected$VALUES ('ended_by_ban')$expected$,'a changed expiration that activates a block records ended_by_ban');
SELECT set_eq($query$SELECT * FROM pg_temp.ends_of('10000000-0000-7000-8000-000000000003')$query$,
  $expected$VALUES ('31','ended_by_ban'),('32','ended_by_ban')$expected$,'an operator''s direct block records ended_by_ban for each session it ends');
SELECT is((SELECT count(*) FROM pg_temp.ends_of('10000000-0000-7000-8000-000000000003')),2::bigint,'an operator''s direct block records one event per ended session');

SET ROLE account_service;
SELECT throws_ok(format('SELECT authz.revoke_login_session(%L,%L)','30000000-0000-7000-8000-000000000011',operation),'23514',NULL,
  'revoking one session refuses the operation ' || operation)
FROM unnest(enum_range(NULL::authz.account_operation)) AS operation
WHERE operation NOT IN ('logged_out','session_revoked','token_replayed','ended_by_owner','ended_all','ended_others','ended_by_ban');
SELECT throws_ok(format('SELECT authz.revoke_login_sessions(%L,%L)','10000000-0000-7000-8000-000000000001',operation),'23514',NULL,
  'revoking a user''s sessions refuses the operation ' || operation)
FROM unnest(enum_range(NULL::authz.account_operation)) AS operation
WHERE operation NOT IN ('logged_out','session_revoked','token_replayed','ended_by_owner','ended_all','ended_others','ended_by_ban');
SELECT throws_ok($query$SELECT authz.revoke_login_session('30000000-0000-7000-8000-000000000011',NULL)$query$,'23514',NULL,'revoking one session refuses a missing cause');
SELECT throws_ok($query$SELECT authz.revoke_login_sessions('10000000-0000-7000-8000-000000000001',NULL)$query$,'23514',NULL,'revoking a user''s sessions refuses a missing cause');
SELECT is((SELECT count(*) FROM authz.login_sessions_of('10000000-0000-7000-8000-000000000001')),6::bigint,'a refused cause revokes nothing');

SELECT ok(authz.revoke_login_session('30000000-0000-7000-8000-000000000011','logged_out'),'a logout revokes its session');
SELECT ok(authz.revoke_login_session('30000000-0000-7000-8000-000000000013','ended_by_owner'::authz.account_operation),'the cause is an account operation value');
SELECT ok(NOT authz.revoke_login_session('30000000-0000-7000-8000-000000000011','ended_by_owner'),'a revoked session is not revoked again');
SELECT ok(NOT authz.revoke_login_session('30000000-0000-7000-8000-000000000099','logged_out'),'an unknown session is not revoked');
RESET ROLE;
UPDATE login_sessions SET created_at=now()-interval '3 hours',idle_deadline=now()-interval '1 hour' WHERE id='30000000-0000-7000-8000-000000000014';
SET ROLE account_service;
SELECT set_eq($query$SELECT authz.revoke_login_sessions('10000000-0000-7000-8000-000000000001','ended_others','30000000-0000-7000-8000-000000000017')$query$,
  $expected$VALUES ('30000000-0000-7000-8000-000000000014'::uuid),('30000000-0000-7000-8000-000000000015'::uuid),('30000000-0000-7000-8000-000000000016'::uuid)$expected$,
  'signing out everywhere else answers the sessions it revoked');
SELECT is_empty($query$SELECT authz.revoke_login_sessions('10000000-0000-7000-8000-000000000001','ended_others','30000000-0000-7000-8000-000000000017')$query$,
  'signing out everywhere else again revokes nothing');
SELECT results_eq($query$SELECT authz.revoke_login_sessions('10000000-0000-7000-8000-000000000001','ended_all')$query$,
  $expected$VALUES ('30000000-0000-7000-8000-000000000017'::uuid)$expected$,'signing out everywhere answers the last session');
RESET ROLE;
SELECT results_eq($query$SELECT * FROM pg_temp.ends_of('10000000-0000-7000-8000-000000000001') ORDER BY session,operation$query$,
  $expected$VALUES ('11','logged_out'),('12','token_replayed'),('13','ended_by_owner'),('14','ended_others'),('15','ended_others'),
    ('16','ended_others'),('17','ended_all')$expected$,
  'each ended session, lapsed included, has one event carrying its cause');

SET ROLE account_service;
SELECT authz.create_login_session(session_id::uuid,'10000000-0000-7000-8000-000000000004',sha256(session_id::bytea),now()+interval '1 hour',now()+interval '1 day','oidc','https://issuer.example',NULL)
FROM (VALUES ('30000000-0000-7000-8000-000000000041'),('30000000-0000-7000-8000-000000000042')) AS sessions(session_id);
RESET ROLE;
SET ROLE enrolment_service;
SELECT authz.enrol_device('10000000-0000-7000-8000-000000000004','30000000-0000-7000-8000-000000000041','cause public key'::bytea,'unproven','');
SELECT results_eq($query$SELECT device_revoked,ended_session FROM authz.revoke_device(sha256('cause public key'::bytea))$query$,
  $expected$VALUES (true,'30000000-0000-7000-8000-000000000041'::uuid)$expected$,'device revocation answers the session it ended');
SELECT authz.revoke_device(sha256('cause public key'::bytea));
RESET ROLE;
SELECT results_eq($query$SELECT * FROM pg_temp.ends_of('10000000-0000-7000-8000-000000000004')$query$,
  $expected$VALUES ('41','session_revoked')$expected$,'device revocation records one session_revoked event');
SET ROLE account_service;
SELECT results_eq($query$SELECT user_id,session_id FROM authz.revoke_every_login_session()$query$,
  $expected$VALUES ('10000000-0000-7000-8000-000000000004'::uuid,'30000000-0000-7000-8000-000000000042'::uuid)$expected$,
  'revoking every session answers the unrevoked one');
SELECT is_empty($query$SELECT * FROM authz.revoke_every_login_session()$query$,'revoking every session again revokes nothing');
RESET ROLE;
SELECT results_eq($query$SELECT * FROM pg_temp.ends_of('10000000-0000-7000-8000-000000000004') ORDER BY session$query$,
  $expected$VALUES ('41','session_revoked'),('42','session_revoked')$expected$,'revoking every session records one session_revoked event each');
SELECT * FROM finish();
ROLLBACK;
