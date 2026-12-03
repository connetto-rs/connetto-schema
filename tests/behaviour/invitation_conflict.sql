\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(2);
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
INSERT INTO invitations (namespace_id, id, organization_namespace_id, organization_id, email, expires_at, invited_by_id)
SELECT pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), invitation_id, pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'recipient@example.com', now() + interval '1 day', '10000000-0000-7000-8000-000000000001'
FROM (VALUES ('70000000-0000-7000-8000-000000000001'::uuid), ('70000000-0000-7000-8000-000000000002'::uuid)) invitation(invitation_id);
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SELECT set_config('app.verified_email', 'recipient@example.com', true);
SET ROLE authenticated;
SELECT throws_ok($statement$UPDATE invitations SET accepted_by_id = '10000000-0000-7000-8000-000000000002' WHERE id = '70000000-0000-7000-8000-000000000002'$statement$, '42501', NULL, 'an invitee cannot consume an invitation without inserting a membership');
SELECT pg_temp.accept_invitation(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '70000000-0000-7000-8000-000000000001');
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state, invitation_namespace_id, invitation_id)
VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'active', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '70000000-0000-7000-8000-000000000002')
ON CONFLICT (organization_namespace_id, organization_id, user_id) DO NOTHING;
SELECT is((SELECT accepted_by_id FROM invitations WHERE id = '70000000-0000-7000-8000-000000000002'), NULL::uuid, 'a skipped membership insertion leaves its invitation pending');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
