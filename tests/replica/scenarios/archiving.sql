-- tests/behaviour/archiving.sql on both engines.

--! server
INSERT INTO users (id, owned_namespace_id) VALUES ('10000000-0000-7000-8000-000000000001', 'c0000000-0000-7000-8000-000000000001'), ('10000000-0000-7000-8000-000000000002', 'c0000000-0000-7000-8000-000000000002');

-- The server stamps the founding grant in `organizations`.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=organizations
INSERT INTO organizations (namespace_id, id, created_by_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, namespace_id) VALUES (X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001', 'active');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok

INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) VALUES (X'40000000000070008000000000000001', 'folder', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) VALUES (X'40000000000070008000000000000002', 'folder', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'40000000000070008000000000000001', 'folder', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) VALUES (X'50000000000070008000000000000001', 'project', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'40000000000070008000000000000002', 'folder', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) VALUES (X'50000000000070008000000000000002', 'project', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, created_by_id, namespace_id, parent_namespace_id) VALUES (X'60000000000070008000000000000001', 'ownable', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'50000000000070008000000000000001', 'project', X'10000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

-- An ownable moves to the destination project.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
UPDATE resource_moves SET parent_namespace_id = X'C0000000000070008000000000000001', parent_id = X'50000000000070008000000000000002' WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'60000000000070008000000000000001';

-- Archived projects cannot enable sharing.
-- Only the server carries the archive into the copies of the rows below it.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=resources,grants
UPDATE resources SET archived_at = '2000-01-01 00:00:00.000000+00:00' WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'40000000000070008000000000000001';
UPDATE resources SET writers_can_share = TRUE WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'50000000000070008000000000000001';

-- Restored projects can enable sharing.
-- Only the server clears the archive from the copies of the rows below it.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=resources,grants
UPDATE resources SET archived_at = NULL WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'40000000000070008000000000000001';
UPDATE resources SET writers_can_share = TRUE WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'50000000000070008000000000000001';

