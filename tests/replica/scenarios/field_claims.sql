-- tests/behaviour/field_claims.sql on both engines. Each engine stamps the lease from its own clock.

--! server
INSERT INTO users (id, owned_namespace_id) VALUES ('10000000-0000-7000-8000-000000000001', 'c0000000-0000-7000-8000-000000000001'), ('10000000-0000-7000-8000-000000000002', 'c0000000-0000-7000-8000-000000000002');

-- The server stamps the founding time on the organization.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=organizations
INSERT INTO organizations (namespace_id, id, created_by_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, namespace_id) VALUES (X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000001', 'active');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, namespace_id, parent_namespace_id) VALUES (X'50000000000070008000000000000001', 'project', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'20000000000070008000000000000001', 'organization', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, created_by_id, namespace_id, parent_namespace_id) VALUES (X'60000000000070008000000000000001', 'ownable', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'50000000000070008000000000000001', 'project', X'10000000000070008000000000000001', X'C0000000000070008000000000000001', X'C0000000000070008000000000000001');
INSERT INTO invitations (id, organization_namespace_id, organization_id, email, expires_at, invited_by_id, namespace_id) VALUES (X'71000000000070008000000000000002', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', 'member2@example.com', '2126-01-01 00:00:00.000000+00:00', X'10000000000070008000000000000001', X'C0000000000070008000000000000001');

-- The server accepts the invitation and delivers co-member rows.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 email=member2@example.com expect=ok diverges=invitations,memberships,users
INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state, invitation_id, invitation_namespace_id) VALUES (X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000002', 'active', X'71000000000070008000000000000002', X'C0000000000070008000000000000001');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role) VALUES (X'C0000000000070008000000000000001', X'50000000000070008000000000000001', 'project', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'10000000000070008000000000000002', 'writer');

-- An application table with one co-edited column. Its rows are checked by the trigger the generator writes.
--! server
INSERT INTO claimable_tables (table_schema, table_name, namespace_column, id_column) VALUES ('public', 'notes', 'owner_namespace_id', 'owner_id');
INSERT INTO co_edited_columns (table_schema, table_name, column_name) VALUES ('public', 'notes', 'body');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=ok diverges=field_claims
INSERT INTO field_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, table_schema, table_name, column_name, row_namespace_id, row_id) VALUES (X'C0000000000070008000000000000002', X'B0000000000070008000000000000001', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', X'60000000000070008000000000000001', 'ownable', X'10000000000070008000000000000002', 'public', 'notes', 'body', X'C0000000000070008000000000000001', X'D0000000000070008000000000000001');

-- An editor holds one claim on a field.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=23505
INSERT INTO field_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, table_schema, table_name, column_name, row_namespace_id, row_id) VALUES (X'C0000000000070008000000000000002', X'B0000000000070008000000000000002', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', X'60000000000070008000000000000001', 'ownable', X'10000000000070008000000000000002', 'public', 'notes', 'body', X'C0000000000070008000000000000001', X'D0000000000070008000000000000001');

-- An editor cannot claim as another user.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=42501
INSERT INTO field_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, table_schema, table_name, column_name, row_namespace_id, row_id) VALUES (X'C0000000000070008000000000000002', X'B0000000000070008000000000000002', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', X'60000000000070008000000000000001', 'ownable', X'10000000000070008000000000000001', 'public', 'notes', 'body', X'C0000000000070008000000000000001', X'D0000000000070008000000000000002');

-- A claim cannot name a column that is not co-edited. The trigger the generator writes refuses it on the replica too.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 upload=23503
INSERT INTO field_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, table_schema, table_name, column_name, row_namespace_id, row_id) VALUES (X'C0000000000070008000000000000002', X'B0000000000070008000000000000002', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', X'60000000000070008000000000000001', 'ownable', X'10000000000070008000000000000002', 'public', 'notes', 'title', X'C0000000000070008000000000000001', X'D0000000000070008000000000000001');

-- Another editor claims the same field.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok diverges=field_claims
INSERT INTO field_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, table_schema, table_name, column_name, row_namespace_id, row_id) VALUES (X'C0000000000070008000000000000001', X'B0000000000070008000000000000003', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', X'60000000000070008000000000000001', 'ownable', X'10000000000070008000000000000001', 'public', 'notes', 'body', X'C0000000000070008000000000000001', X'D0000000000070008000000000000001');

--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=ok diverges=field_claims
UPDATE field_claims SET expires_at = '2126-01-01 00:00:00.000000+00:00' WHERE namespace_id = X'C0000000000070008000000000000002' AND id = X'B0000000000070008000000000000001';

-- An admin cannot release the claim of another.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
DELETE FROM field_claims WHERE namespace_id = X'C0000000000070008000000000000002' AND id = X'B0000000000070008000000000000001';

--! client kind=authenticated user=10000000-0000-7000-8000-000000000001 expect=ok
DELETE FROM field_claims WHERE namespace_id = X'C0000000000070008000000000000001' AND id = X'B0000000000070008000000000000003';

--! server
SET session_replication_role = replica;
UPDATE field_claims SET expires_at = now() - interval '1 second';
SET session_replication_role = origin;

-- An expired claim cannot be refreshed, and gives way to a new one.
--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=ok
UPDATE field_claims SET expires_at = '2126-01-01 00:00:00.000000+00:00' WHERE namespace_id = X'C0000000000070008000000000000002' AND id = X'B0000000000070008000000000000001';

--! client kind=authenticated user=10000000-0000-7000-8000-000000000002 expect=ok diverges=field_claims
INSERT INTO field_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, table_schema, table_name, column_name, row_namespace_id, row_id) VALUES (X'C0000000000070008000000000000002', X'B0000000000070008000000000000004', X'C0000000000070008000000000000001', X'20000000000070008000000000000001', X'C0000000000070008000000000000001', X'60000000000070008000000000000001', 'ownable', X'10000000000070008000000000000002', 'public', 'notes', 'body', X'C0000000000070008000000000000001', X'D0000000000070008000000000000001');
