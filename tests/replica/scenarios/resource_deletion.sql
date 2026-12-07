-- tests/behaviour/resource_deletion.sql on both engines.

--! server
INSERT INTO users (id, owned_namespace_id) VALUES ('10000000-0000-7000-8000-000000000001', 'c0000000-0000-7000-8000-000000000001'), ('10000000-0000-7000-8000-000000000002', 'c0000000-0000-7000-8000-000000000002'), ('10000000-0000-7000-8000-000000000003', 'c0000000-0000-7000-8000-000000000003');

-- The founding grant stamps the organization on the server.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=organizations
INSERT INTO organizations (id, created_by_id, namespace_id) VALUES (X'20000000000070008000000000000001', X'10000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_id, organization_namespace_id, namespace_id) VALUES (X'20000000000070008000000000000001', 'organization', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_id, user_id, state, organization_namespace_id) VALUES (X'20000000000070008000000000000001', X'10000000000070008000000000000001', 'active', X'C0000000000070008000000000000001');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
INSERT INTO resources (organization_id, id, kind, parent_id, parent_kind, organization_namespace_id, namespace_id, parent_namespace_id) VALUES (X'20000000000070008000000000000001', X'50000000000070008000000000000001', 'project', X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO resources (organization_id, id, kind, parent_id, parent_kind, organization_namespace_id, namespace_id, parent_namespace_id) VALUES (X'20000000000070008000000000000001', X'50000000000070008000000000000002', 'project', X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO resources (organization_id, id, kind, parent_id, parent_kind, organization_namespace_id, namespace_id, parent_namespace_id) VALUES (X'20000000000070008000000000000001', X'40000000000070008000000000000001', 'folder', X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO resources (organization_id, id, kind, parent_id, parent_kind, organization_namespace_id, namespace_id, parent_namespace_id) VALUES (X'20000000000070008000000000000001', X'50000000000070008000000000000003', 'project', X'40000000000070008000000000000001', 'folder', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO invitations (id, organization_id, email, expires_at, invited_by_id, organization_namespace_id, namespace_id) VALUES (X'71000000000070008000000000000002', X'20000000000070008000000000000001', 'member2@example.com', '2126-01-01 00:00:00.000000+00:00', X'10000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

-- The server accepts the invitation and delivers co-member rows.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 email=member2@example.com expect=ok diverges=invitations,memberships,users
INSERT INTO memberships (organization_id, user_id, state, invitation_id, organization_namespace_id, invitation_namespace_id) VALUES (X'20000000000070008000000000000001', X'10000000000070008000000000000002', 'active', X'71000000000070008000000000000002', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
INSERT INTO invitations (id, organization_id, email, expires_at, invited_by_id, organization_namespace_id, namespace_id) VALUES (X'71000000000070008000000000000003', X'20000000000070008000000000000001', 'member3@example.com', '2126-01-01 00:00:00.000000+00:00', X'10000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

-- The server accepts the invitation and delivers co-member rows.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000003 email=member3@example.com expect=ok diverges=invitations,memberships,users
INSERT INTO memberships (organization_id, user_id, state, invitation_id, organization_namespace_id, invitation_namespace_id) VALUES (X'20000000000070008000000000000001', X'10000000000070008000000000000003', 'active', X'71000000000070008000000000000003', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
INSERT INTO resources (id, organization_id, parent_id, created_by_id, kind, parent_kind, organization_namespace_id, namespace_id, parent_namespace_id) VALUES (X'60000000000070008000000000000001', X'20000000000070008000000000000001', X'50000000000070008000000000000001', X'10000000000070008000000000000001', 'ownable', 'project', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO user_grants (resource_id, resource_kind, organization_id, role, organization_namespace_id, user_id, resource_namespace_id) VALUES (X'60000000000070008000000000000001', 'ownable', X'20000000000070008000000000000001', 'admin', X'C0000000000070008000000000000001', X'10000000000070008000000000000002', X'C0000000000070008000000000000001');
INSERT INTO user_grants (resource_id, resource_kind, organization_id, role, organization_namespace_id, user_id, resource_namespace_id) VALUES (X'60000000000070008000000000000001', 'ownable', X'20000000000070008000000000000001', 'reader', X'C0000000000070008000000000000001', X'10000000000070008000000000000003', X'C0000000000070008000000000000001');
INSERT INTO user_grants (resource_id, resource_kind, organization_id, role, organization_namespace_id, user_id, resource_namespace_id) VALUES (X'50000000000070008000000000000002', 'project', X'20000000000070008000000000000001', 'reader', X'C0000000000070008000000000000001', X'10000000000070008000000000000003', X'C0000000000070008000000000000001');
INSERT INTO user_grants (resource_id, resource_kind, organization_id, role, organization_namespace_id, user_id, resource_namespace_id) VALUES (X'50000000000070008000000000000003', 'project', X'20000000000070008000000000000001', 'admin', X'C0000000000070008000000000000001', X'10000000000070008000000000000002', X'C0000000000070008000000000000001');

-- The move view cannot delete a resource.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=42501
DELETE FROM resource_moves WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'60000000000070008000000000000001';

-- A direct admin deletes an ownable and the server removes its grants.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=ok diverges=user_grants
DELETE FROM resources WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'60000000000070008000000000000001';

-- An organization admin deletes a project and its grants.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
DELETE FROM resources WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'50000000000070008000000000000002';

-- A member without organization admin cannot delete the folder.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=ok
DELETE FROM resources WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'40000000000070008000000000000001';

-- A project admin without organization admin cannot delete the project.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=ok
DELETE FROM resources WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'50000000000070008000000000000003';

-- An organization admin deletes the project.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
DELETE FROM resources WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'50000000000070008000000000000003';

-- The folder is empty.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
DELETE FROM resources WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'40000000000070008000000000000001';

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
INSERT INTO resources (organization_id, id, kind, parent_id, parent_kind, organization_namespace_id, namespace_id, parent_namespace_id) VALUES (X'20000000000070008000000000000001', X'40000000000070008000000000000002', 'folder', X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO resources (organization_id, id, kind, parent_id, parent_kind, organization_namespace_id, namespace_id, parent_namespace_id) VALUES (X'20000000000070008000000000000001', X'50000000000070008000000000000004', 'project', X'40000000000070008000000000000002', 'folder', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO resources (id, organization_id, parent_id, created_by_id, kind, parent_kind, organization_namespace_id, namespace_id, parent_namespace_id) VALUES (X'60000000000070008000000000000002', X'20000000000070008000000000000001', X'50000000000070008000000000000004', X'10000000000070008000000000000001', 'ownable', 'project', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=resources
DELETE FROM resources WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'40000000000070008000000000000002';
