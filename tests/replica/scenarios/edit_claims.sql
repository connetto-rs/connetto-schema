-- tests/behaviour/edit_claims.sql on both engines. Each engine stamps the lease from its own clock.

--! server
INSERT INTO users (id, owned_namespace_id) VALUES ('10000000-0000-7000-8000-000000000001', 'c0000000-0000-7000-8000-000000000001'), ('10000000-0000-7000-8000-000000000002', 'c0000000-0000-7000-8000-000000000002');

-- The server stamps the founding time on the organization.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=organizations
INSERT INTO organizations (namespace_id, id, created_by_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, namespace_id) VALUES (X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001', 'active');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) VALUES (X'50000000000070008000000000000001', 'project', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, created_by_id, namespace_id, parent_namespace_id) VALUES (X'60000000000070008000000000000001', 'ownable', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'50000000000070008000000000000001', 'project', X'10000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO invitations (id, organization_namespace_id, organization_id, email, expires_at, invited_by_id, namespace_id) VALUES (X'71000000000070008000000000000002', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', 'member2@example.com', '2126-01-01 00:00:00.000000+00:00', X'10000000000070008000000000000001', X'C0000000000070008000000000000001');

-- The server accepts the invitation and delivers co-member rows.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 email=member2@example.com expect=ok diverges=invitations,memberships,users
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state, invitation_id, invitation_namespace_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000002', 'active', X'71000000000070008000000000000002', X'C0000000000070008000000000000001');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role) VALUES (X'C0000000000070008000000000000001', X'50000000000070008000000000000001', 'project', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000002', 'writer');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=ok diverges=edit_claims
INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, holding) VALUES (X'C0000000000070008000000000000002', X'B0000000000070008000000000000001', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', X'60000000000070008000000000000001', 'ownable', X'10000000000070008000000000000002', TRUE);

-- An editor cannot claim as another user.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=42501
INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, holding) VALUES (X'C0000000000070008000000000000002', X'B0000000000070008000000000000002', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', X'60000000000070008000000000000001', 'ownable', X'10000000000070008000000000000001', FALSE);

-- An editor cannot choose the start of a claim.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=42501
UPDATE edit_claims SET started_at = '2126-01-01 00:00:00.000000+00:00' WHERE namespace_id = X'C0000000000070008000000000000002' AND id = X'B0000000000070008000000000000001';

--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=ok diverges=edit_claims
UPDATE edit_claims SET expires_at = '2126-01-01 00:00:00.000000+00:00' WHERE namespace_id = X'C0000000000070008000000000000002' AND id = X'B0000000000070008000000000000001';

-- A second holding claim is refused.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=23505
INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, holding) VALUES (X'C0000000000070008000000000000001', X'B0000000000070008000000000000003', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', X'60000000000070008000000000000001', 'ownable', X'10000000000070008000000000000001', TRUE);

-- A claim that does not hold stands beside a holding one.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=edit_claims
INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, holding) VALUES (X'C0000000000070008000000000000001', X'B0000000000070008000000000000004', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', X'60000000000070008000000000000001', 'ownable', X'10000000000070008000000000000001', FALSE);

-- An admin cannot release the claim of another.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
DELETE FROM edit_claims WHERE namespace_id = X'C0000000000070008000000000000002' AND id = X'B0000000000070008000000000000001';

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
DELETE FROM edit_claims WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'B0000000000070008000000000000004';

--! server
SET session_replication_role = replica;
UPDATE edit_claims SET expires_at = now() - interval '1 second';
SET session_replication_role = origin;

-- An expired claim cannot be refreshed.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=ok
UPDATE edit_claims SET expires_at = '2126-01-01 00:00:00.000000+00:00' WHERE namespace_id = X'C0000000000070008000000000000002' AND id = X'B0000000000070008000000000000001';

-- An expired claim gives way to the claim of another editor.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=edit_claims
INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, holding) VALUES (X'C0000000000070008000000000000001', X'B0000000000070008000000000000005', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', X'60000000000070008000000000000001', 'ownable', X'10000000000070008000000000000001', TRUE);

-- A row naming a missing ownable is refused.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=23503
INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, holding) VALUES (X'C0000000000070008000000000000001', X'B0000000000070008000000000000006', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', X'60000000000070008000000000000099', 'ownable', X'10000000000070008000000000000001', FALSE);

-- Only the server carries the archive to the rows below the project.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=resources,user_grants
UPDATE resources SET archived_at = '2026-01-01 00:00:00.000000+00:00' WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'50000000000070008000000000000001';

-- A claim on an ownable archived since cannot be refreshed, and can be released.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=55000
UPDATE edit_claims SET expires_at = '2126-01-01 00:00:00.000000+00:00' WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'B0000000000070008000000000000005';

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
DELETE FROM edit_claims WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'B0000000000070008000000000000005';
