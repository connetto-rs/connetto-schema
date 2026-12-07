-- tests/behaviour/share_links.sql on both engines.

--! server
INSERT INTO users (id, owned_namespace_id) VALUES ('10000000-0000-7000-8000-000000000001', 'c0000000-0000-7000-8000-000000000001'), ('10000000-0000-7000-8000-000000000002', 'c0000000-0000-7000-8000-000000000002');

-- The founding grant stamps the organization on the server.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=organizations
INSERT INTO organizations (id, created_by_id, namespace_id) VALUES (X'20000000000070008000000000000001', X'10000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_id, organization_namespace_id, namespace_id) VALUES (X'20000000000070008000000000000001', 'organization', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_id, user_id, state, organization_namespace_id) VALUES (X'20000000000070008000000000000001', X'10000000000070008000000000000001', 'active', X'C0000000000070008000000000000001');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
INSERT INTO resources (organization_id, id, parent_id, parent_kind, kind, organization_namespace_id, namespace_id, parent_namespace_id) VALUES (X'20000000000070008000000000000001', X'40000000000070008000000000000001', X'20000000000070008000000000000001', 'organization', 'folder', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO invitations (id, organization_id, email, expires_at, invited_by_id, organization_namespace_id, namespace_id) VALUES (X'71000000000070008000000000000002', X'20000000000070008000000000000001', 'member2@example.com', '2126-01-01 00:00:00.000000+00:00', X'10000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

-- The server accepts the invitation and delivers co-member rows.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 email=member2@example.com expect=ok diverges=invitations,memberships,users
INSERT INTO memberships (organization_id, user_id, state, invitation_id, organization_namespace_id, invitation_namespace_id) VALUES (X'20000000000070008000000000000001', X'10000000000070008000000000000002', 'active', X'71000000000070008000000000000002', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
INSERT INTO user_grants (resource_id, resource_kind, organization_id, role, organization_namespace_id, user_id, resource_namespace_id) VALUES (X'40000000000070008000000000000001', 'folder', X'20000000000070008000000000000001', 'writer', X'C0000000000070008000000000000001', X'10000000000070008000000000000002', X'C0000000000070008000000000000001');
INSERT INTO apps (id, organization_id, name, organization_namespace_id, namespace_id) VALUES (X'70000000000070008000000000000001', X'20000000000070008000000000000001', 'reader app', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

--! server
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version) VALUES ('c0000000-0000-7000-8000-000000000001', '70000000-0000-7000-8000-000000000001', 'c0000000-0000-7000-8000-000000000001', '20000000-0000-7000-8000-000000000001', 1);
INSERT INTO app_list_entries (app_namespace_id, app_id, organization_namespace_id, organization_id, version, table_name, verb, optional)
SELECT 'c0000000-0000-7000-8000-000000000001'::UUID, '70000000-0000-7000-8000-000000000001'::UUID, 'c0000000-0000-7000-8000-000000000001'::UUID, '20000000-0000-7000-8000-000000000001'::UUID, 1, entry.table_name, entry.verb::authz.list_verb, FALSE
FROM (VALUES ('namespaces', 'read'), ('grantees', 'read'), ('users', 'read'), ('organizations', 'read'), ('memberships', 'read'), ('teams', 'read'), ('team_members', 'read'), ('resources', 'read'), ('resource_moves', 'read'), ('grants', 'read'), ('user_grants', 'read'), ('share_links', 'read'), ('user_blocks', 'read'), ('installation_blocks', 'read'), ('audit_events', 'read'), ('share_links', 'update'), ('share_links', 'insert')) AS entry(table_name, verb);

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=app_installations,namespaces
INSERT INTO app_installations (id, app_id, organization_id, organization_namespace_id, namespace_id, app_namespace_id, accepted_version) VALUES (X'80000000000070008000000000000001', X'70000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001', 1);
INSERT INTO installation_permissions (installation_id, organization_id, kind, max_role, organization_namespace_id, installation_namespace_id) VALUES (X'80000000000070008000000000000001', X'20000000000070008000000000000001', 'organization', 'reader', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=ok
INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id) VALUES (X'10000000000070008000000000000002', X'C0000000000070008000000000000001', X'80000000000070008000000000000001', X'C0000000000070008000000000000001', X'20000000000070008000000000000001');
INSERT INTO share_links (namespace_id, id, organization_namespace_id, organization_id, created_by_id) VALUES
  (X'C0000000000070008000000000000002', X'A0000000000070008000000000000001', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000002'),
  (X'C0000000000070008000000000000002', X'A0000000000070008000000000000002', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000002');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
UPDATE share_links SET revoked_at = '2126-01-01 00:00:00.000000+00:00' WHERE namespace_id = X'C0000000000070008000000000000002' AND id = X'A0000000000070008000000000000001';

-- A creator cannot undo admin revocation.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=ok
UPDATE share_links SET revoked_at = NULL WHERE namespace_id = X'C0000000000070008000000000000002' AND id = X'A0000000000070008000000000000001';

-- A delegated installation holds no privilege on share links, so it cannot revoke the creator's link.
--! client kind=delegated user=10000000-0000-7000-8000-000000000002 installation_namespace=c0000000-0000-7000-8000-000000000001 installation=80000000-0000-7000-8000-000000000001 app_namespace=c0000000-0000-7000-8000-000000000001 app=70000000-0000-7000-8000-000000000001 bot_list=namespaces:read,grantees:read,users:read,organizations:read,memberships:read,teams:read,team_members:read,resources:read,resource_moves:read,grants:read,user_grants:read,share_links:read,user_blocks:read,installation_blocks:read,audit_events:read,share_links:update,share_links:insert expect=42501
UPDATE share_links SET revoked_at = '2126-01-01 00:00:00.000000+00:00' WHERE namespace_id = X'C0000000000070008000000000000002' AND id = X'A0000000000070008000000000000002';

-- A reader installation cannot create a link.
--! client kind=delegated user=10000000-0000-7000-8000-000000000002 installation_namespace=c0000000-0000-7000-8000-000000000001 installation=80000000-0000-7000-8000-000000000001 app_namespace=c0000000-0000-7000-8000-000000000001 app=70000000-0000-7000-8000-000000000001 bot_list=namespaces:read,grantees:read,users:read,organizations:read,memberships:read,teams:read,team_members:read,resources:read,resource_moves:read,grants:read,user_grants:read,share_links:read,user_blocks:read,installation_blocks:read,audit_events:read,share_links:update,share_links:insert expect=42501
INSERT INTO share_links (id, organization_id, created_by_id, organization_namespace_id, namespace_id) VALUES (X'A0000000000070008000000000000003', X'20000000000070008000000000000001', X'10000000000070008000000000000002', X'C0000000000070008000000000000001', X'C0000000000070008000000000000002');

-- A link cannot hold admin.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=23514
INSERT INTO grants (resource_id, resource_kind, organization_id, grantee_id, grantee_kind, role, organization_namespace_id, grantee_namespace_id, resource_namespace_id) VALUES (X'40000000000070008000000000000001', 'folder', X'20000000000070008000000000000001', X'A0000000000070008000000000000002', 'link', 'admin', X'C0000000000070008000000000000001', X'C0000000000070008000000000000002', X'C0000000000070008000000000000001');

-- An admin can delete a share link.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
DELETE FROM share_links WHERE namespace_id = X'C0000000000070008000000000000002' AND id = X'A0000000000070008000000000000002';
