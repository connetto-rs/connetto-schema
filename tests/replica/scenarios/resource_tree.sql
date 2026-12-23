-- tests/behaviour/resource_tree.sql on both engines.

--! server
INSERT INTO users (id, owned_namespace_id) VALUES ('10000000-0000-7000-8000-000000000001', 'c0000000-0000-7000-8000-000000000001'), ('10000000-0000-7000-8000-000000000002', 'c0000000-0000-7000-8000-000000000002');

-- The founding grant stamps the organization on the server.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=organizations
INSERT INTO organizations (id, created_by_id, namespace_id) VALUES (X'20000000000070008000000000000001', X'10000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_id, organization_namespace_id, namespace_id) VALUES (X'20000000000070008000000000000001', 'organization', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_id, user_id, state, organization_namespace_id) VALUES (X'20000000000070008000000000000001', X'10000000000070008000000000000001', 'active', X'C0000000000070008000000000000001');

-- A top-level folder has an organization parent.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
INSERT INTO resources (organization_id, id, parent_id, parent_kind, kind, organization_namespace_id, namespace_id, parent_namespace_id) VALUES (X'20000000000070008000000000000001', X'40000000000070008000000000000001', X'20000000000070008000000000000001', 'organization', 'folder', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO resources (organization_id, id, parent_id, parent_kind, kind, organization_namespace_id, namespace_id, parent_namespace_id) VALUES (X'20000000000070008000000000000001', X'40000000000070008000000000000002', X'40000000000070008000000000000001', 'folder', 'folder', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO resources (organization_id, id, parent_id, parent_kind, kind, organization_namespace_id, namespace_id, parent_namespace_id) VALUES (X'20000000000070008000000000000001', X'50000000000070008000000000000002', X'20000000000070008000000000000001', 'organization', 'project', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

-- The founding grant stamps the organization on the server.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=organizations
INSERT INTO organizations (id, created_by_id, namespace_id) VALUES (X'20000000000070008000000000000002', X'10000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_id, organization_namespace_id, namespace_id) VALUES (X'20000000000070008000000000000002', 'organization', X'20000000000070008000000000000002', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_id, user_id, state, organization_namespace_id) VALUES (X'20000000000070008000000000000002', X'10000000000070008000000000000001', 'active', X'C0000000000070008000000000000001');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
INSERT INTO resources (organization_id, id, parent_id, parent_kind, kind, organization_namespace_id, namespace_id, parent_namespace_id) VALUES (X'20000000000070008000000000000002', X'40000000000070008000000000000003', X'20000000000070008000000000000002', 'organization', 'folder', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO invitations (id, organization_id, email, expires_at, invited_by_id, organization_namespace_id, namespace_id) VALUES (X'71000000000070008000000000000002', X'20000000000070008000000000000001', 'member2@example.com', '2126-01-01 00:00:00.000000+00:00', X'10000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

-- The server accepts the invitation and delivers co-member rows.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 email=member2@example.com expect=ok diverges=invitations,memberships,users
INSERT INTO memberships (organization_id, user_id, state, invitation_id, organization_namespace_id, invitation_namespace_id) VALUES (X'20000000000070008000000000000001', X'10000000000070008000000000000002', 'active', X'71000000000070008000000000000002', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

-- A folder requires a parent.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=42501
INSERT INTO resources (id, kind, organization_id, organization_namespace_id, namespace_id) VALUES (X'40000000000070008000000000000099', 'folder', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

-- A project cannot parent a resource.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=23514
UPDATE resource_moves SET parent_namespace_id = X'C0000000000070008000000000000001', parent_id = X'50000000000070008000000000000002' WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'40000000000070008000000000000001';

-- App cannot delete through the move view.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=42501
DELETE FROM resource_moves WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'40000000000070008000000000000002';

-- A resource cannot cross organizations. The key reaches into resources a policy hides,
-- so only the server refuses it.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 upload=23503
UPDATE resource_moves SET parent_namespace_id = X'C0000000000070008000000000000001', parent_id = X'20000000000070008000000000000001' WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'40000000000070008000000000000003';

-- A resource cycle is rejected.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=23514
UPDATE resource_moves SET parent_namespace_id = X'C0000000000070008000000000000001', parent_id = X'40000000000070008000000000000002' WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'40000000000070008000000000000001';

-- A folder can move to the organization.
-- Only the server copies the new parent's kind into the moved folder.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=resources
UPDATE resource_moves SET parent_namespace_id = X'C0000000000070008000000000000001', parent_id = X'20000000000070008000000000000001' WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'40000000000070008000000000000002';

-- An ownable requires a parent and creator.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=42501
INSERT INTO resources (id, kind, organization_id, organization_namespace_id, namespace_id) VALUES (X'6000000000007000800000000000000A', 'ownable', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
INSERT INTO user_grants (resource_id, resource_kind, organization_id, role, organization_namespace_id, user_id, resource_namespace_id) VALUES (X'40000000000070008000000000000002', 'folder', X'20000000000070008000000000000001', 'admin', X'C0000000000070008000000000000001', X'10000000000070008000000000000002', X'C0000000000070008000000000000001');

-- A folder admin creates a child folder.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=ok
INSERT INTO resources (organization_id, id, parent_id, parent_kind, kind, organization_namespace_id, namespace_id, parent_namespace_id) VALUES (X'20000000000070008000000000000001', X'4000000000007000800000000000000A', X'40000000000070008000000000000002', 'folder', 'folder', X'C0000000000070008000000000000001', X'C0000000000070008000000000000002', X'C0000000000070008000000000000001');

-- A folder admin cannot create at the organization root. The policy reads the kind of a parent
-- the folder admin cannot read, so only the server refuses it.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 upload=42501
INSERT INTO resources (organization_id, id, parent_id, parent_kind, kind, organization_namespace_id, namespace_id, parent_namespace_id) VALUES (X'20000000000070008000000000000001', X'4000000000007000800000000000000B', X'20000000000070008000000000000001', 'organization', 'folder', X'C0000000000070008000000000000001', X'C0000000000070008000000000000002', X'C0000000000070008000000000000001');
