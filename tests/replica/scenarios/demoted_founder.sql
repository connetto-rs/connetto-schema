-- tests/behaviour/demoted_founder.sql on both engines.

--! server
INSERT INTO users (id, owned_namespace_id) VALUES ('10000000-0000-7000-8000-000000000001', 'c0000000-0000-7000-8000-000000000001'), ('10000000-0000-7000-8000-000000000002', 'c0000000-0000-7000-8000-000000000002');

-- The server stamps the founding grant in `organizations`.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=organizations
INSERT INTO organizations (namespace_id, id, created_by_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, namespace_id) VALUES (X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001', 'active');
INSERT INTO organizations (namespace_id, id, created_by_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000006', X'10000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, namespace_id) VALUES (X'20000000000070008000000000000006', 'organization', X'C0000000000070008000000000000001', X'20000000000070008000000000000006', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000006', X'10000000000070008000000000000001', 'active');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
INSERT INTO invitations (id, organization_namespace_id, organization_id, email, expires_at, invited_by_id, namespace_id) VALUES (X'71000000000070008000000000000002', X'C0000000000070008000000000000001', X'20000000000070008000000000000006', 'member2@example.com', '2126-01-01 00:00:00.000000+00:00', X'10000000000070008000000000000001', X'C0000000000070008000000000000001');

-- The server accepts the invitation and delivers co-member rows.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 email=member2@example.com expect=ok diverges=invitations,memberships,users
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state, invitation_id, invitation_namespace_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000006', X'10000000000070008000000000000002', 'active', X'71000000000070008000000000000002', X'C0000000000070008000000000000001');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, role, user_id, resource_namespace_id) VALUES (X'20000000000070008000000000000006', 'organization', X'C0000000000070008000000000000001', X'20000000000070008000000000000006', 'admin', X'10000000000070008000000000000002', X'C0000000000070008000000000000001');
DELETE FROM user_grants WHERE resource_namespace_id = X'C0000000000070008000000000000001' AND resource_id = X'20000000000070008000000000000006' AND user_id = X'10000000000070008000000000000001';

-- A demoted founder cannot grant itself admin again.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=42501
INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, role, user_id, resource_namespace_id) VALUES (X'20000000000070008000000000000006', 'organization', X'C0000000000070008000000000000001', X'20000000000070008000000000000006', 'admin', X'10000000000070008000000000000001', X'C0000000000070008000000000000001');

