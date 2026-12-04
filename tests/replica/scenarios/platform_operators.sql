-- tests/behaviour/platform_operators.sql on both engines.

--! server
INSERT INTO users (id, owned_namespace_id) VALUES ('10000000-0000-7000-8000-000000000001', 'c0000000-0000-7000-8000-000000000001'), ('10000000-0000-7000-8000-000000000002', 'c0000000-0000-7000-8000-000000000002');

-- The founding grant stamps the organization on the server.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=organizations
INSERT INTO organizations (id, created_by_id, namespace_id) VALUES (X'20000000000070008000000000000001', X'10000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_id, organization_namespace_id, namespace_id) VALUES (X'20000000000070008000000000000001', 'organization', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_id, user_id, state, organization_namespace_id) VALUES (X'20000000000070008000000000000001', X'10000000000070008000000000000001', 'active', X'C0000000000070008000000000000001');

--! server
INSERT INTO platform_operators (id) VALUES ('10000000-0000-7000-8000-000000000002');

-- The platform operator reads their own operator row.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=ok

-- Platform operator rows are hidden from other users.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok

-- Platform operator rows are hidden from installations acting for an operator.
--! client kind=delegated user=10000000-0000-7000-8000-000000000002 installation_namespace=c0000000-0000-7000-8000-000000000001 installation=90000000-0000-7000-8000-000000000099 app_namespace=c0000000-0000-7000-8000-000000000001 app=80000000-0000-7000-8000-000000000099 bot_list=platform_operators:read expect=ok
