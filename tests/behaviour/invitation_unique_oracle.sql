\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(9);

SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000003', '10000000-0000-7000-8000-000000000004');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
INSERT INTO invitations (namespace_id, id, organization_namespace_id, organization_id, email, expires_at, invited_by_id)
VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '70000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'recipient@example.com', now() + interval '1 day', '10000000-0000-7000-8000-000000000001');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SELECT set_config('app.verified_email', 'recipient@example.com', true);
SET ROLE authenticated;
SELECT pg_temp.accept_invitation(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '70000000-0000-7000-8000-000000000001');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000003');
SELECT set_config('app.verified_email', 'recipient@example.com', true);
SET ROLE authenticated;
SELECT is_empty('SELECT * FROM memberships', 'the other recipient cannot read the existing membership');
SELECT throws_ok($statement$SELECT pg_temp.accept_invitation(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '70000000-0000-7000-8000-000000000001')$statement$, '42501', NULL, 'consumed invitation is refused before hidden uniqueness');
SELECT throws_ok($statement$INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state, invitation_namespace_id, invitation_id)
VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000003', 'active', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '70000000-0000-7000-8000-000000000099')$statement$, '42501', NULL, 'absent invitation is refused by the same policy');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
DELETE FROM invitations WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '70000000-0000-7000-8000-000000000001';
SELECT throws_ok($statement$INSERT INTO invitations (namespace_id, id, organization_namespace_id, organization_id, email, expires_at, invited_by_id)
VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '70000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'recipient@example.com', now() + interval '1 day', '10000000-0000-7000-8000-000000000001')$statement$, '23514', 'invitation key still belongs to a membership', 'admin reissue is refused while the historical membership survives');
SELECT is((SELECT invitation_id FROM memberships WHERE user_id = '10000000-0000-7000-8000-000000000002'), '70000000-0000-7000-8000-000000000001'::uuid, 'deleting an invitation preserves membership provenance');
INSERT INTO invitations (namespace_id, id, organization_namespace_id, organization_id, email, expires_at, invited_by_id)
VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '70000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'recipient@example.com', now() + interval '1 day', '10000000-0000-7000-8000-000000000001');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000004');
SELECT set_config('app.verified_email', 'recipient@example.com', true);
SET ROLE authenticated;
SELECT throws_ok($statement$INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state, invitation_namespace_id, invitation_id)
VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000004', 'active', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '70000000-0000-7000-8000-000000000001')$statement$, '42501', NULL, 'refused reissue cannot expose hidden membership uniqueness');
SELECT lives_ok($statement$SELECT pg_temp.accept_invitation(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '70000000-0000-7000-8000-000000000002')$statement$, 'a fresh invitation key remains usable');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
DELETE FROM memberships WHERE user_id = '10000000-0000-7000-8000-000000000002';
SELECT lives_ok($statement$INSERT INTO invitations (namespace_id, id, organization_namespace_id, organization_id, email, expires_at, invited_by_id)
VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '70000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'recipient@example.com', now() + interval '1 day', '10000000-0000-7000-8000-000000000001')$statement$, 'admin reissue succeeds after membership deletion');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000003');
SELECT set_config('app.verified_email', 'recipient@example.com', true);
SET ROLE authenticated;
SELECT lives_ok($statement$SELECT pg_temp.accept_invitation(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '70000000-0000-7000-8000-000000000001')$statement$, 'the recipient can accept the administrator reissue');
SET CONSTRAINTS ALL IMMEDIATE;
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
