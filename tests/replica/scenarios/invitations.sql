-- tests/behaviour/invitations.sql on both engines.

--! server
INSERT INTO users (id, owned_namespace_id) VALUES ('10000000-0000-7000-8000-000000000001', 'c0000000-0000-7000-8000-000000000001'), ('10000000-0000-7000-8000-000000000002', 'c0000000-0000-7000-8000-000000000002');

-- The server stamps the founding time on the organization.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=organizations
INSERT INTO organizations (namespace_id, id, created_by_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, namespace_id) VALUES (X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001', 'active');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) SELECT X'50000000000070008000000000000002', 'project', ancestor.organization_namespace_id, ancestor.organization_id, X'20000000000070008000000000000001', ancestor.kind, X'C0000000000070008000000000000001', X'C0000000000070008000000000000001' FROM resources ancestor WHERE ancestor.namespace_id = X'C0000000000070008000000000000001' AND ancestor.id = X'20000000000070008000000000000001';
INSERT INTO organizations (namespace_id, id, created_by_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000003', X'10000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, namespace_id) VALUES (X'20000000000070008000000000000003', 'organization', X'C0000000000070008000000000000001', X'20000000000070008000000000000003', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000003', X'10000000000070008000000000000001', 'active');
INSERT INTO invitations (id, organization_namespace_id, organization_id, email, expires_at, invited_by_id, namespace_id) VALUES (X'70000000000070008000000000000001', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', 'b@example.com', '2126-01-01 00:00:00.000000+00:00', X'10000000000070008000000000000001', X'C0000000000070008000000000000001');

-- invitee sees invitation.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 email=b@example.com expect=ok

-- Server marks the invitation accepted.
-- Member sees memberships.
-- Member without a grant cannot see projects.
-- The server marks the invitation accepted after membership insertion.
-- Acceptance reveals the other organization memberships after delivery.
-- Acceptance reveals the other organization users after delivery.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 email=b@example.com expect=ok diverges=invitations,memberships,users
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state, invitation_id, invitation_namespace_id) SELECT pending.organization_namespace_id, pending.organization_id, X'10000000000070008000000000000002', 'active', X'70000000000070008000000000000001', X'C0000000000070008000000000000001' FROM invitations pending WHERE pending.namespace_id = X'C0000000000070008000000000000001' AND pending.id = X'70000000000070008000000000000001';

-- invitation acceptance cannot be forged.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=42501
INSERT INTO invitations (id, organization_namespace_id, organization_id, email, expires_at, invited_by_id, accepted_by_id, namespace_id) VALUES (X'70000000000070008000000000000002', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', 'forged@example.com', '2126-01-01 00:00:00.000000+00:00', X'10000000000070008000000000000001', X'10000000000070008000000000000002', X'C0000000000070008000000000000001');

-- accepted invitation stays while its member stays.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=17:23503,18:23001
DELETE FROM invitations WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'70000000000070008000000000000001';

-- accepted invitation can be deleted once its member leaves.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
DELETE FROM memberships WHERE organization_namespace_id = X'C0000000000070008000000000000001' AND organization_id = X'20000000000070008000000000000001' AND user_id = X'10000000000070008000000000000002';
DELETE FROM invitations WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'70000000000070008000000000000001';
