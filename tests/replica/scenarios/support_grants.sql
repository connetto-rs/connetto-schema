-- tests/behaviour/support_grants.sql on both engines.

--! server
INSERT INTO users (id, owned_namespace_id) VALUES ('10000000-0000-7000-8000-000000000001', 'c0000000-0000-7000-8000-000000000001'), ('10000000-0000-7000-8000-000000000002', 'c0000000-0000-7000-8000-000000000002');

-- The founding grant stamps the organization on the server.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=organizations
INSERT INTO organizations (id, created_by_id, namespace_id) VALUES (X'20000000000070008000000000000001', X'10000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_id, organization_namespace_id, namespace_id) VALUES (X'20000000000070008000000000000001', 'organization', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_id, user_id, state, organization_namespace_id) VALUES (X'20000000000070008000000000000001', X'10000000000070008000000000000001', 'active', X'C0000000000070008000000000000001');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
INSERT INTO invitations (id, organization_id, email, expires_at, invited_by_id, organization_namespace_id, namespace_id) VALUES (X'71000000000070008000000000000002', X'20000000000070008000000000000001', 'member2@example.com', '2126-01-01 00:00:00.000000+00:00', X'10000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

-- The server accepts the invitation and delivers co-member rows.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 email=member2@example.com expect=ok diverges=invitations,memberships,users
INSERT INTO memberships (organization_id, user_id, state, invitation_id, organization_namespace_id, invitation_namespace_id) VALUES (X'20000000000070008000000000000001', X'10000000000070008000000000000002', 'active', X'71000000000070008000000000000002', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

--! server
INSERT INTO platform_operators (id) VALUES ('10000000-0000-7000-8000-000000000002');

-- A support operator cannot receive a permanent grant. The replica never holds another user's
-- platform_operators row, so only the server refuses the support grants below.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 upload=23514
INSERT INTO user_grants (resource_id, resource_kind, organization_id, role, organization_namespace_id, user_id, resource_namespace_id) VALUES (X'20000000000070008000000000000001', 'organization', X'20000000000070008000000000000001', 'reader', X'C0000000000070008000000000000001', X'10000000000070008000000000000002', X'C0000000000070008000000000000001');

-- A support grant rejects an infinite expiry.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 upload=23514
INSERT INTO user_grants (resource_id, resource_kind, organization_id, role, expires_at, organization_namespace_id, user_id, resource_namespace_id) VALUES (X'20000000000070008000000000000001', 'organization', X'20000000000070008000000000000001', 'reader', 'infinity', X'C0000000000070008000000000000001', X'10000000000070008000000000000002', X'C0000000000070008000000000000001');

-- A support grant accepts any finite expiry.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
INSERT INTO user_grants (resource_id, resource_kind, organization_id, role, expires_at, organization_namespace_id, user_id, resource_namespace_id) VALUES (X'20000000000070008000000000000001', 'organization', X'20000000000070008000000000000001', 'reader', '2126-01-01 00:00:00.000000+00:00', X'C0000000000070008000000000000001', X'10000000000070008000000000000002', X'C0000000000070008000000000000001');

-- A support grant's expiry cannot be removed.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 upload=23514
UPDATE user_grants SET expires_at = NULL WHERE resource_namespace_id = X'C0000000000070008000000000000001' AND resource_id = X'20000000000070008000000000000001' AND user_id = X'10000000000070008000000000000002';
