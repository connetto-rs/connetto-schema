-- tests/behaviour/organization_archiving.sql on both engines.

--! server
INSERT INTO users (id, owned_namespace_id) VALUES ('10000000-0000-7000-8000-000000000001', 'c0000000-0000-7000-8000-000000000001'), ('10000000-0000-7000-8000-000000000002', 'c0000000-0000-7000-8000-000000000002');

-- The founding grant stamps the organization on the server.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=organizations
INSERT INTO organizations (namespace_id, id, created_by_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, namespace_id) VALUES (X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001', 'active');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) VALUES (X'40000000000070008000000000000001', 'folder', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) SELECT X'40000000000070008000000000000002', 'folder', ancestor.organization_namespace_id, ancestor.organization_id, X'40000000000070008000000000000001', ancestor.kind, X'C0000000000070008000000000000001', X'C0000000000070008000000000000001' FROM resources ancestor WHERE ancestor.namespace_id = X'C0000000000070008000000000000001' AND ancestor.id = X'40000000000070008000000000000001';
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) SELECT X'50000000000070008000000000000001', 'project', ancestor.organization_namespace_id, ancestor.organization_id, X'40000000000070008000000000000002', ancestor.kind, X'C0000000000070008000000000000001', X'C0000000000070008000000000000001' FROM resources ancestor WHERE ancestor.namespace_id = X'C0000000000070008000000000000001' AND ancestor.id = X'40000000000070008000000000000002';
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) SELECT X'50000000000070008000000000000002', 'project', ancestor.organization_namespace_id, ancestor.organization_id, X'20000000000070008000000000000001', ancestor.kind, X'C0000000000070008000000000000001', X'C0000000000070008000000000000001' FROM resources ancestor WHERE ancestor.namespace_id = X'C0000000000070008000000000000001' AND ancestor.id = X'20000000000070008000000000000001';
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, created_by_id, namespace_id, parent_namespace_id) VALUES (X'60000000000070008000000000000001', 'ownable', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'50000000000070008000000000000001', 'project', X'10000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');

-- The organization archive reaches the nested ownable.
-- Only the server carries the archive into the copies of the rows below it.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=resources,user_grants
UPDATE resources SET archived_at = '2126-01-01 00:00:00.000000+00:00' WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'20000000000070008000000000000001';

-- The organization archive blocks ownable writes.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
UPDATE resource_moves SET parent_namespace_id = X'C0000000000070008000000000000001', parent_id = X'50000000000070008000000000000002' WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'60000000000070008000000000000001';

--! server
UPDATE resources SET archived_at = '2126-01-01 00:00:00.000000+00:00' WHERE namespace_id = 'c0000000-0000-7000-8000-000000000001' AND id = '40000000-0000-7000-8000-000000000001';

-- A restore under an archived organization changes no rows.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
UPDATE resources SET archived_at = NULL WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'40000000000070008000000000000001';
