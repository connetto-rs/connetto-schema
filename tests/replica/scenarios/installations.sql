-- tests/behaviour/installations.sql on both engines.

--! server
INSERT INTO users (id, owned_namespace_id) VALUES ('10000000-0000-7000-8000-000000000001', 'c0000000-0000-7000-8000-000000000001'), ('10000000-0000-7000-8000-000000000002', 'c0000000-0000-7000-8000-000000000002');

-- The server stamps the founding time on the organization.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=organizations
INSERT INTO organizations (namespace_id, id, created_by_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, namespace_id) VALUES (X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001', 'active');
INSERT INTO organizations (namespace_id, id, created_by_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000002', X'10000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, namespace_id) VALUES (X'20000000000070008000000000000002', 'organization', X'C0000000000070008000000000000001', X'20000000000070008000000000000002', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000002', X'10000000000070008000000000000001', 'active');

INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) VALUES (X'40000000000070008000000000000003', 'folder', X'C0000000000070008000000000000001', X'20000000000070008000000000000002', X'20000000000070008000000000000002', 'organization', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO teams (namespace_id, id, organization_namespace_id, organization_id) VALUES (X'C0000000000070008000000000000001', X'30000000000070008000000000000004', X'C0000000000070008000000000000001', X'20000000000070008000000000000002'), (X'C0000000000070008000000000000001', X'30000000000070008000000000000005', X'C0000000000070008000000000000001', X'20000000000070008000000000000001');
INSERT INTO team_members (team_namespace_id, team_id, organization_namespace_id, organization_id, user_id, team_role) VALUES (X'C0000000000070008000000000000001', X'30000000000070008000000000000004', X'C0000000000070008000000000000001', X'20000000000070008000000000000002', X'10000000000070008000000000000001', 'admin');
INSERT INTO apps (id, organization_namespace_id, organization_id, name, namespace_id) VALUES (X'80000000000070008000000000000001', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', 'audit app', X'C0000000000070008000000000000001');

--! server
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version) VALUES ('c0000000-0000-7000-8000-000000000001', '80000000-0000-7000-8000-000000000001', 'c0000000-0000-7000-8000-000000000001', '20000000-0000-7000-8000-000000000001', 1);
INSERT INTO app_list_entries (app_namespace_id, app_id, organization_namespace_id, organization_id, version, table_name, verb, optional)
SELECT 'c0000000-0000-7000-8000-000000000001'::UUID, '80000000-0000-7000-8000-000000000001'::UUID, 'c0000000-0000-7000-8000-000000000001'::UUID, '20000000-0000-7000-8000-000000000001'::UUID, 1, entry.table_name, entry.verb::authz.list_verb, FALSE
FROM (VALUES ('namespaces', 'read'), ('grantees', 'read'), ('users', 'read'), ('organizations', 'read'), ('memberships', 'read'), ('teams', 'read'), ('team_members', 'read'), ('resources', 'read'), ('resource_moves', 'read'), ('grants', 'read'), ('user_grants', 'read'), ('share_links', 'read'), ('user_blocks', 'read'), ('installation_blocks', 'read'), ('audit_events', 'read'), ('resources', 'update')) AS entry(table_name, verb);

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
INSERT INTO app_installations (namespace_id, id, app_id, organization_namespace_id, organization_id, app_namespace_id, accepted_version, owned_namespace_id) VALUES (X'C0000000000070008000000000000001', X'90000000000070008000000000000001', X'80000000000070008000000000000001', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', 1, X'D0000000000070008000000000000001');
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role) VALUES (X'C0000000000070008000000000000001', X'90000000000070008000000000000001', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', 'folder', 'admin'), (X'C0000000000070008000000000000001', X'90000000000070008000000000000001', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', 'organization', 'admin');
INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id) VALUES (X'10000000000070008000000000000001', X'C0000000000070008000000000000001', X'90000000000070008000000000000001', X'C0000000000070008000000000000001', X'20000000000070008000000000000001');

-- Installation cannot read another organization.
-- Membership helper stays in installation organization.
-- Team administration stays in installation organization.
-- Grantees stay in installation organization.
-- installation cannot write another organization.
--! client kind=delegated user=10000000-0000-7000-8000-000000000001 installation_namespace=c0000000-0000-7000-8000-000000000001 installation=90000000-0000-7000-8000-000000000001 app_namespace=c0000000-0000-7000-8000-000000000001 app=80000000-0000-7000-8000-000000000001 bot_list=namespaces:read,grantees:read,users:read,organizations:read,memberships:read,teams:read,team_members:read,resources:read,resource_moves:read,grants:read,user_grants:read,share_links:read,user_blocks:read,installation_blocks:read,audit_events:read,resources:update expect=ok
UPDATE resources SET writers_can_share = TRUE WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'40000000000070008000000000000003' RETURNING *;
