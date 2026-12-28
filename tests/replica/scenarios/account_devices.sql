--! server
INSERT INTO users(id,owned_namespace_id) VALUES
('10000000-0000-7000-8000-000000000001','c0000000-0000-7000-8000-000000000001'),
('10000000-0000-7000-8000-000000000002','c0000000-0000-7000-8000-000000000002');
SELECT authz.create_login_session('30000000-0000-7000-8000-000000000001','10000000-0000-7000-8000-000000000001',sha256('refresh'::bytea),now()+interval '1 hour',now()+interval '1 day','oidc','https://issuer.example',NULL);
SELECT authz.store_provider_tokens('30000000-0000-7000-8000-000000000001','https://issuer.example','access secret','refresh secret',now()+interval '1 hour');
SELECT authz.enrol_device('10000000-0000-7000-8000-000000000001','30000000-0000-7000-8000-000000000001','public key'::bytea,'unproven','resources:read');
SELECT authz.issue_device_certificate(decode(repeat('01',16),'hex'),sha256('public key'::bytea),sha256('issuer'::bytea),now()+interval '1 hour');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok

--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=ok

--! client kind=anon expect=ok

--! client kind=bot app_namespace=c0000000-0000-7000-8000-000000000001 app=80000000-0000-7000-8000-000000000001 bot_list=login_sessions:read,device_enrolments:read expect=ok

--! client kind=bot_installation installation_namespace=c0000000-0000-7000-8000-000000000001 installation=90000000-0000-7000-8000-000000000001 app_namespace=c0000000-0000-7000-8000-000000000001 app=80000000-0000-7000-8000-000000000001 bot_list=login_sessions:read,device_enrolments:read expect=ok

--! client kind=delegated user=10000000-0000-7000-8000-000000000001 installation_namespace=c0000000-0000-7000-8000-000000000001 installation=90000000-0000-7000-8000-000000000001 app_namespace=c0000000-0000-7000-8000-000000000001 app=80000000-0000-7000-8000-000000000001 bot_list=login_sessions:read,device_enrolments:read expect=ok

--! server
SELECT authz.revoke_device(sha256('public key'::bytea));
INSERT INTO platform_user_blocks(id,reason) VALUES ('10000000-0000-7000-8000-000000000001','operator review');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok

--! server
UPDATE platform_user_blocks SET expires_at=now() WHERE id='10000000-0000-7000-8000-000000000001';

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok

--! server
DELETE FROM users WHERE id='10000000-0000-7000-8000-000000000001';

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
