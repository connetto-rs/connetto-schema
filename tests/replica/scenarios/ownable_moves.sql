-- tests/behaviour/ownable_moves.sql on both engines.

--! server
INSERT INTO users (id, owned_namespace_id) VALUES ('10000000-0000-7000-8000-000000000001', 'c0000000-0000-7000-8000-000000000001'), ('10000000-0000-7000-8000-000000000002', 'c0000000-0000-7000-8000-000000000002');

-- The server stamps the founding time on the organization.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=organizations
INSERT INTO organizations (namespace_id, id, created_by_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, namespace_id) VALUES (X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001', 'active');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) VALUES (X'40000000000070008000000000000001', 'folder', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) SELECT X'40000000000070008000000000000002', 'folder', ancestor.organization_namespace_id, ancestor.organization_id, X'40000000000070008000000000000001', ancestor.kind, X'C0000000000070008000000000000001', X'C0000000000070008000000000000001' FROM resources ancestor WHERE ancestor.namespace_id = X'C0000000000070008000000000000001' AND ancestor.id = X'40000000000070008000000000000001';
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) SELECT X'50000000000070008000000000000001', 'project', ancestor.organization_namespace_id, ancestor.organization_id, X'40000000000070008000000000000002', ancestor.kind, X'C0000000000070008000000000000001', X'C0000000000070008000000000000001' FROM resources ancestor WHERE ancestor.namespace_id = X'C0000000000070008000000000000001' AND ancestor.id = X'40000000000070008000000000000002';
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) SELECT X'50000000000070008000000000000002', 'project', ancestor.organization_namespace_id, ancestor.organization_id, X'20000000000070008000000000000001', ancestor.kind, X'C0000000000070008000000000000001', X'C0000000000070008000000000000001' FROM resources ancestor WHERE ancestor.namespace_id = X'C0000000000070008000000000000001' AND ancestor.id = X'20000000000070008000000000000001';
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, created_by_id, namespace_id, parent_namespace_id) VALUES (X'60000000000070008000000000000001', 'ownable', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'50000000000070008000000000000001', 'project', X'10000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO invitations (id, organization_namespace_id, organization_id, email, expires_at, invited_by_id, namespace_id) VALUES (X'71000000000070008000000000000002', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', 'member2@example.com', '2126-01-01 00:00:00.000000+00:00', X'10000000000070008000000000000001', X'C0000000000070008000000000000001');

-- The server accepts the invitation and delivers co-member rows.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 email=member2@example.com expect=ok diverges=invitations,memberships,users
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state, invitation_id, invitation_namespace_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000002', 'active', X'71000000000070008000000000000002', X'C0000000000070008000000000000001');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role, resource_namespace_id) VALUES (X'40000000000070008000000000000001', 'folder', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000002', 'writer', X'C0000000000070008000000000000001'),
  (X'50000000000070008000000000000002', 'project', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000002', 'writer', X'C0000000000070008000000000000001');
UPDATE resources SET parent_namespace_id = X'C0000000000070008000000000000001', parent_id = X'50000000000070008000000000000002' WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'60000000000070008000000000000001';

--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=ok

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) SELECT X'50000000000070008000000000000003', 'project', ancestor.organization_namespace_id, ancestor.organization_id, X'20000000000070008000000000000001', ancestor.kind, X'C0000000000070008000000000000001', X'C0000000000070008000000000000001' FROM resources ancestor WHERE ancestor.namespace_id = X'C0000000000070008000000000000001' AND ancestor.id = X'20000000000070008000000000000001';

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
INSERT INTO user_grants (resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role, resource_namespace_id) VALUES (X'60000000000070008000000000000001', 'ownable', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000002', 'admin', X'C0000000000070008000000000000001');

-- Moving an ownable requires writer authority on the destination. The check reads block lists the replica may hold in
-- part, so only the server refuses it.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 upload=42501
UPDATE resources SET parent_namespace_id = X'C0000000000070008000000000000001', parent_id = X'50000000000070008000000000000003' WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'60000000000070008000000000000001';

-- An admin can move the ownable.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
UPDATE resources SET parent_namespace_id = X'C0000000000070008000000000000001', parent_id = X'50000000000070008000000000000001' WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'60000000000070008000000000000001';
