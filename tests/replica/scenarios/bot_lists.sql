-- tests/behaviour/bot_list_entries.sql on both engines, through the policies a bot list gates.

--! server
INSERT INTO users (id, owned_namespace_id) VALUES ('10000000-0000-7000-8000-000000000001', 'c0000000-0000-7000-8000-000000000001');

-- The server stamps the founding time on the organization.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=organizations
INSERT INTO organizations (namespace_id, id, created_by_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, namespace_id) VALUES (X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001', 'active');
INSERT INTO apps (id, organization_namespace_id, organization_id, name, namespace_id) VALUES (X'80000000000070008000000000000001', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', 'folder app', X'C0000000000070008000000000000001');

--! server
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version) VALUES ('c0000000-0000-7000-8000-000000000001', '80000000-0000-7000-8000-000000000001', 'c0000000-0000-7000-8000-000000000001', '20000000-0000-7000-8000-000000000001', 1);

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=app_installations
INSERT INTO app_installations (namespace_id, id, app_id, organization_namespace_id, organization_id, app_namespace_id, accepted_version) VALUES (X'C0000000000070008000000000000001', X'90000000000070008000000000000001', X'80000000000070008000000000000001', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', 1);
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role) VALUES (X'C0000000000070008000000000000001', X'90000000000070008000000000000001', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', 'folder', 'admin'), (X'C0000000000070008000000000000001', X'90000000000070008000000000000001', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', 'organization', 'admin');
INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id) VALUES (X'10000000000070008000000000000001', X'C0000000000070008000000000000001', X'90000000000070008000000000000001', X'C0000000000070008000000000000001', X'20000000000070008000000000000001');

-- A well-formed list lets the installation create a folder.
--! client kind=delegated user=10000000-0000-7000-8000-000000000001 installation_namespace=c0000000-0000-7000-8000-000000000001 installation=90000000-0000-7000-8000-000000000001 app_namespace=c0000000-0000-7000-8000-000000000001 app=80000000-0000-7000-8000-000000000001 bot_list=users:read,resources:read,resources:insert expect=ok
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) VALUES (X'40000000000070008000000000000001', 'folder', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

-- A trailing comma refuses the whole list.
--! client kind=delegated user=10000000-0000-7000-8000-000000000001 installation_namespace=c0000000-0000-7000-8000-000000000001 installation=90000000-0000-7000-8000-000000000001 app_namespace=c0000000-0000-7000-8000-000000000001 app=80000000-0000-7000-8000-000000000001 bot_list=users:read,resources:read,resources:insert, expect=42501
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) VALUES (X'40000000000070008000000000000002', 'folder', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

-- An uppercase table name refuses the whole list.
--! client kind=delegated user=10000000-0000-7000-8000-000000000001 installation_namespace=c0000000-0000-7000-8000-000000000001 installation=90000000-0000-7000-8000-000000000001 app_namespace=c0000000-0000-7000-8000-000000000001 app=80000000-0000-7000-8000-000000000001 bot_list=Users:read,resources:read,resources:insert expect=42501
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) VALUES (X'40000000000070008000000000000002', 'folder', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

-- A table name starting with a digit refuses the whole list.
--! client kind=delegated user=10000000-0000-7000-8000-000000000001 installation_namespace=c0000000-0000-7000-8000-000000000001 installation=90000000-0000-7000-8000-000000000001 app_namespace=c0000000-0000-7000-8000-000000000001 app=80000000-0000-7000-8000-000000000001 bot_list=resources:read,resources:insert,1users:read expect=42501
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) VALUES (X'40000000000070008000000000000002', 'folder', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

-- An unknown verb refuses the whole list, reads included.
--! client kind=delegated user=10000000-0000-7000-8000-000000000001 installation_namespace=c0000000-0000-7000-8000-000000000001 installation=90000000-0000-7000-8000-000000000001 app_namespace=c0000000-0000-7000-8000-000000000001 app=80000000-0000-7000-8000-000000000001 bot_list=users:read,resources:read,resources:drop expect=ok
