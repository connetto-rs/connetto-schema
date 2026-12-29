BEGIN;
SET search_path = public, authz, test_tools;
\i /schema/tests/fixture.sql
SELECT no_plan();
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001','10000000-0000-7000-8000-000000000002');
SET ROLE account_service;
SELECT authz.create_login_session(session_id::uuid,user_id::uuid,sha256(session_id::bytea),now()+interval '1 hour',now()+interval '1 day','oidc','https://issuer.example',email)
FROM (VALUES ('30000000-0000-7000-8000-000000000001','10000000-0000-7000-8000-000000000001','Alice@Example.com'),
  ('30000000-0000-7000-8000-000000000002','10000000-0000-7000-8000-000000000001','alice@work.example'),
  ('30000000-0000-7000-8000-000000000003','10000000-0000-7000-8000-000000000001','lapsed@example.com'),
  ('30000000-0000-7000-8000-000000000004','10000000-0000-7000-8000-000000000001','revoked@example.com'),
  ('30000000-0000-7000-8000-000000000005','10000000-0000-7000-8000-000000000002','blocked@example.com'),
  ('30000000-0000-7000-8000-000000000006','10000000-0000-7000-8000-000000000001',NULL)) AS sessions(session_id,user_id,email);
SELECT is((SELECT verified_email FROM authz.login_session('30000000-0000-7000-8000-000000000001')),'Alice@Example.com','a session answers its login''s verified email with its case');
SELECT ok((SELECT verified_email IS NULL FROM authz.login_session('30000000-0000-7000-8000-000000000006')),'a session created without an email answers none');
SELECT throws_ok(format($query$SELECT authz.create_login_session('30000000-0000-7000-8000-000000000007','10000000-0000-7000-8000-000000000001',sha256('seven'::bytea),now()+interval '1 hour',now()+interval '1 day','oidc','https://issuer.example',%L)$query$,email),
  '23514','new row for relation "login_sessions" violates check constraint "login_sessions_verified_email_check"',description)
FROM (VALUES ('','an empty verified email is refused'),(repeat('a',321),'a verified email over 320 characters is refused')) AS refused(email,description);
SELECT authz.store_provider_tokens(session_id::uuid,'https://issuer.example','access secret','refresh secret',now()+interval '1 hour')
FROM (VALUES ('30000000-0000-7000-8000-000000000001'),('30000000-0000-7000-8000-000000000002'),('30000000-0000-7000-8000-000000000006')) AS sessions(session_id);
SELECT authz.revoke_login_session('30000000-0000-7000-8000-000000000004','logged_out');
RESET ROLE;
UPDATE login_sessions SET created_at=now()-interval '3 hours', idle_deadline=now()-interval '1 hour' WHERE id='30000000-0000-7000-8000-000000000003';
UPDATE login_sessions SET created_at=now()-interval '2 hours' WHERE id='30000000-0000-7000-8000-000000000006';
SET ROLE account_service;
SELECT results_eq($query$SELECT id,verified_email FROM authz.login_sessions_of('10000000-0000-7000-8000-000000000001')$query$,
  $expected$VALUES ('30000000-0000-7000-8000-000000000006'::uuid,NULL::text),('30000000-0000-7000-8000-000000000001'::uuid,'Alice@Example.com'),
    ('30000000-0000-7000-8000-000000000002'::uuid,'alice@work.example')$expected$,
  'a user''s sessions list only the live ones with their emails, oldest first');
SELECT ok(authz.lock_login_session('30000000-0000-7000-8000-000000000001'),'locking a live session answers true');
SELECT ok(NOT authz.lock_login_session('30000000-0000-7000-8000-000000000004'),'locking a revoked session answers false');
SELECT ok(NOT authz.lock_login_session('30000000-0000-7000-8000-000000000003'),'locking a session past its idle deadline answers false');
SELECT ok(NOT authz.lock_login_session('30000000-0000-7000-8000-000000000009'),'locking a session that was never created answers false');
SELECT is(authz.refresh_login_session('30000000-0000-7000-8000-000000000009',sha256('any'::bytea),sha256('next'::bytea),now()+interval '2 hours'),
  'unknown'::authz.login_refresh,'refreshing a session that was never created answers unknown');
SELECT is(authz.refresh_login_session('30000000-0000-7000-8000-000000000004',sha256('30000000-0000-7000-8000-000000000004'::bytea),sha256('next'::bytea),now()+interval '2 hours'),
  'revoked'::authz.login_refresh,'refreshing a revoked session answers revoked');
SELECT is(authz.refresh_login_session('30000000-0000-7000-8000-000000000003',sha256('30000000-0000-7000-8000-000000000003'::bytea),sha256('next'::bytea),now()+interval '2 hours'),
  'lapsed'::authz.login_refresh,'refreshing past the idle deadline answers lapsed');
SELECT is(authz.refresh_login_session('30000000-0000-7000-8000-000000000002',sha256('30000000-0000-7000-8000-000000000002'::bytea),sha256('rotated'::bytea),now()+interval '2 hours'),
  'rotated'::authz.login_refresh,'refreshing with the current hash rotates');
SELECT is(authz.refresh_login_session('30000000-0000-7000-8000-000000000002',sha256('30000000-0000-7000-8000-000000000002'::bytea),sha256('stolen'::bytea),now()+interval '2 hours'),
  'replayed'::authz.login_refresh,'refreshing with a rotated-out hash answers replayed');
SELECT ok((SELECT revoked_at IS NOT NULL FROM authz.login_session('30000000-0000-7000-8000-000000000002')),'a replay revokes the session');
SELECT is_empty($query$SELECT * FROM authz.provider_tokens('30000000-0000-7000-8000-000000000002')$query$,'a replay deletes the session''s provider tokens');
SELECT is(authz.refresh_login_session('30000000-0000-7000-8000-000000000002',sha256('rotated'::bytea),sha256('next'::bytea),now()+interval '2 hours'),
  'revoked'::authz.login_refresh,'the current hash no longer rotates a replayed session');
RESET ROLE;
INSERT INTO platform_user_blocks(id,reason) VALUES ('10000000-0000-7000-8000-000000000002','operator review');
UPDATE login_sessions SET revoked_at=NULL WHERE id='30000000-0000-7000-8000-000000000005';
SET ROLE account_service;
SELECT is(authz.refresh_login_session('30000000-0000-7000-8000-000000000005',sha256('30000000-0000-7000-8000-000000000005'::bytea),sha256('next'::bytea),now()+interval '2 hours'),
  'blocked'::authz.login_refresh,'refreshing an unrevoked session of a blocked user answers blocked');
SELECT set_eq($query$SELECT authz.revoke_login_sessions('10000000-0000-7000-8000-000000000001','ended_others','30000000-0000-7000-8000-000000000001')$query$,
  $expected$VALUES ('30000000-0000-7000-8000-000000000003'::uuid),('30000000-0000-7000-8000-000000000006'::uuid)$expected$,
  'revoking a user''s other sessions answers the unrevoked ones it revoked, lapsed included');
SELECT is_empty($query$SELECT * FROM authz.provider_tokens('30000000-0000-7000-8000-000000000006')$query$,'revoked sessions lose their provider tokens');
SELECT isnt_empty($query$SELECT * FROM authz.provider_tokens('30000000-0000-7000-8000-000000000001')$query$,'the kept session keeps its provider tokens');
SELECT set_eq($query$SELECT user_id,session_id FROM authz.revoke_every_login_session()$query$,
  $expected$VALUES ('10000000-0000-7000-8000-000000000001'::uuid,'30000000-0000-7000-8000-000000000001'::uuid),
    ('10000000-0000-7000-8000-000000000002'::uuid,'30000000-0000-7000-8000-000000000005'::uuid)$expected$,
  'revoking every session answers each unrevoked session with its user');
RESET ROLE;
SELECT is((SELECT count(*) FROM login_sessions WHERE revoked_at IS NULL),0::bigint,'no session survives revoking every session');
SELECT is((SELECT count(*) FROM login_provider_tokens),0::bigint,'revoking every session deletes every provider token');
SELECT results_eq($query$SELECT id,verified_email FROM login_sessions ORDER BY id$query$,
  $expected$VALUES ('30000000-0000-7000-8000-000000000001'::uuid,'Alice@Example.com'),('30000000-0000-7000-8000-000000000002'::uuid,'alice@work.example'),
    ('30000000-0000-7000-8000-000000000003'::uuid,'lapsed@example.com'),('30000000-0000-7000-8000-000000000004'::uuid,'revoked@example.com'),
    ('30000000-0000-7000-8000-000000000005'::uuid,'blocked@example.com'),('30000000-0000-7000-8000-000000000006'::uuid,NULL::text)$expected$,
  'every refresh case and revocation leaves each session''s verified email unchanged');
SET ROLE account_service;
SELECT is_empty($query$SELECT * FROM authz.revoke_every_login_session()$query$,'revoking every session again revokes nothing');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
