-- tests/behaviour/organization_founding.sql on both engines.

--! server
INSERT INTO users (id, owned_namespace_id) VALUES ('10000000-0000-7000-8000-000000000001', 'c0000000-0000-7000-8000-000000000001'), ('10000000-0000-7000-8000-000000000002', 'c0000000-0000-7000-8000-000000000002');

-- The founder sees the organization. The founding grant stamps the organization on the server.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=organizations
INSERT INTO organizations (namespace_id, id, created_by_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, namespace_id) VALUES (X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001', 'active');

-- The last admin cannot be deleted.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 upload=23514
DELETE FROM user_grants WHERE user_id = X'10000000000070008000000000000001';

-- An organization without an admin is refused.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 upload=23514
INSERT INTO organizations (namespace_id, id, created_by_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000005', X'10000000000070008000000000000001');

-- The organization creator must be the caller.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=42501
INSERT INTO organizations (namespace_id, id, created_by_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000005', X'10000000000070008000000000000002');

-- The creator cannot mark the organization founded.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=42501
INSERT INTO organizations (namespace_id, id, created_by_id, founded_at) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000005', X'10000000000070008000000000000001', '2126-01-01 00:00:00.000000+00:00');

-- The founding grant marks the organization founded. The founding grant stamps the organization on the server.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=organizations
INSERT INTO organizations (namespace_id, id, created_by_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000006', X'10000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, namespace_id) VALUES (X'20000000000070008000000000000006', 'organization', X'C0000000000070008000000000000001', X'20000000000070008000000000000006', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000006', X'10000000000070008000000000000001', 'active');

--! server
WITH members AS (DELETE FROM memberships WHERE organization_namespace_id = 'c0000000-0000-7000-8000-000000000001' AND organization_id = '20000000-0000-7000-8000-000000000001'),
  roots AS (DELETE FROM resources WHERE organization_namespace_id = 'c0000000-0000-7000-8000-000000000001' AND organization_id = '20000000-0000-7000-8000-000000000001')
DELETE FROM organizations WHERE namespace_id = 'c0000000-0000-7000-8000-000000000001' AND id = '20000000-0000-7000-8000-000000000001';

-- Retained audit events retire the identifier at upload.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 upload=23505
INSERT INTO organizations (namespace_id, id, created_by_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, namespace_id) VALUES (X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001', 'active');

-- Another namespace can use the retired local identifier.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=ok diverges=organizations
INSERT INTO organizations (namespace_id, id, created_by_id) VALUES (X'C0000000000070008000000000000002', X'20000000000070008000000000000001', X'10000000000070008000000000000002');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, namespace_id) VALUES (X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000002', X'20000000000070008000000000000001', X'C0000000000070008000000000000002');
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES (X'C0000000000070008000000000000002', X'20000000000070008000000000000001', X'10000000000070008000000000000002', 'active');
