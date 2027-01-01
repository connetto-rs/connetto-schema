\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
SELECT no_plan();

-- Without triggers and foreign keys, each claim keeps the lease written here and needs no resource.
SET session_replication_role = replica;
CREATE TEMP TABLE leases (id UUID PRIMARY KEY, expires_at TIMESTAMPTZ NOT NULL);
INSERT INTO leases VALUES
  ('b0000000-0000-7000-8000-000000000001', now() + interval '1 second'),
  ('b0000000-0000-7000-8000-000000000002', now()),
  ('b0000000-0000-7000-8000-000000000003', now() - interval '1 day');
INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, holding, started_at, expires_at)
  SELECT id, id, id, id, id, id, 'ownable', id, TRUE, expires_at - interval '60 seconds', expires_at FROM leases;
INSERT INTO field_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, table_schema, table_name, column_name, row_namespace_id, row_id, started_at, expires_at)
  SELECT id, id, id, id, id, id, 'fork', id, 'public', 'notes', 'body', id, id, expires_at - interval '60 seconds', expires_at FROM leases;
SET session_replication_role = origin;

SELECT set_eq(
  $query$SELECT rolname::TEXT FROM pg_roles WHERE NOT rolsuper AND has_function_privilege(oid, 'authz.purge_expired_claims()', 'EXECUTE')$query$,
  ARRAY['authz_writer', 'claim_service'], 'only the claim service and the owner of the function purge claims');
SELECT is_empty(
  $query$SELECT relation.oid::regclass FROM pg_class relation JOIN pg_namespace namespace ON namespace.oid = relation.relnamespace
    WHERE namespace.nspname = 'public' AND relation.relkind IN ('r', 'p', 'v')
      AND has_table_privilege('claim_service', relation.oid, 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE')$query$,
  'the claim service reads and writes no table');

SET ROLE claim_service;
SELECT is(authz.purge_expired_claims(), 4::BIGINT, 'a purge counts the expired claims of both tables');
SELECT is(authz.purge_expired_claims(), 0::BIGINT, 'a second purge finds nothing');
RESET ROLE;
SELECT results_eq('SELECT id FROM edit_claims', $$VALUES ('b0000000-0000-7000-8000-000000000001'::UUID)$$, 'a purge keeps a live edit claim');
SELECT results_eq('SELECT id FROM field_claims', $$VALUES ('b0000000-0000-7000-8000-000000000001'::UUID)$$, 'a purge keeps a live field claim');

SELECT * FROM finish();
ROLLBACK;
