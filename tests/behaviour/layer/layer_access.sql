\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
SELECT no_plan();

-- Each layer relation, the one service role that works it, and whether caller kinds reach it.
CREATE TEMP TABLE layer_relations (name TEXT PRIMARY KEY, service TEXT, callers BOOLEAN NOT NULL DEFAULT false);
INSERT INTO layer_relations (name, service) VALUES ('connetto_epoch', 'connetto_sync_service'),
  ('connetto_policy_changes', 'connetto_sync_service'), ('connetto_writers', 'connetto_sync_service'),
  ('connetto_settlements', 'connetto_sync_service'), ('connetto_session_writers', 'connetto_sync_service'),
  ('connetto_courier_notices', 'connetto_sync_service'), ('connetto_sync_events', 'connetto_sync_service'),
  ('connetto_sync_event_writes', 'connetto_sync_service'), ('connetto_sync_event_downloads', 'connetto_sync_service'),
  ('connetto_durable_retirements', 'connetto_log_service'), ('connetto_durable_notified_changes', 'connetto_log_service'),
  ('connetto_oplog_entries', 'connetto_log_service'), ('connetto_oplog_commits', 'connetto_log_service'),
  ('connetto_oplog_xids', 'connetto_log_service'), ('connetto_oplog_refusals', 'connetto_log_service'),
  ('connetto_oplog_rules', 'connetto_log_service'), ('connetto_durable_receipts', 'connetto_log_service'),
  ('connetto_durable_instances', 'connetto_log_service'), ('connetto_durable_unread_changes', 'connetto_log_service'),
  ('connetto_durable_failures', 'connetto_log_service'), ('connetto_file_manifest_chunks', 'connetto_file_service'),
  ('connetto_file_chunks', 'connetto_file_service'), ('connetto_file_traffic_days', 'connetto_file_service');
INSERT INTO layer_relations (name, service, callers) VALUES ('connetto_file_manifests', 'connetto_file_service', true),
  ('connetto_file_principal_keys', 'connetto_file_service', true), ('connetto_file_attachments', NULL, true);

-- The roles that hold EXECUTE on each layer function.
CREATE TEMP TABLE layer_functions (name TEXT PRIMARY KEY, executors TEXT[] NOT NULL);
INSERT INTO layer_functions VALUES ('connetto_mark_policy_changes', '{}'), ('connetto_writers_stamp_retirement', '{}'),
  ('connetto_sync_events_check_subtype', '{}'),
  ('connetto_durable_retirements_stamp_retirement', '{}'), ('connetto_file_owner', '{authenticated,delegated}'),
  ('connetto_share_links_create_key', '{}'), ('connetto_app_installations_create_key', '{}');

CREATE TEMP TABLE checked_roles (name TEXT PRIMARY KEY, kind BOOLEAN NOT NULL);
INSERT INTO checked_roles SELECT role, true FROM unnest(ARRAY['anon', 'authenticated', 'bot', 'bot_installation', 'delegated']) AS roles(role);
INSERT INTO checked_roles SELECT role, false FROM unnest(ARRAY['authz_owner', 'authz_writer', 'identity_writer', 'app_registrar',
  'account_service', 'enrolment_service', 'account_auditor', 'abuse_service', 'claim_service', 'connetto_sync_service', 'connetto_log_service',
  'connetto_file_service']) AS roles(role);

SELECT is(relation.relowner::regrole::text, 'connetto_layer_owner', 'connetto_layer_owner owns ' || relation.relname)
FROM pg_class relation JOIN pg_namespace namespace ON namespace.oid = relation.relnamespace
WHERE namespace.nspname = 'public' AND relation.relname LIKE 'connetto\_%' AND relation.relkind IN ('r', 'p', 'S');
SELECT is(function.proowner::regrole::text, 'connetto_layer_owner', 'connetto_layer_owner owns function ' || function.proname)
FROM pg_proc function JOIN pg_namespace namespace ON namespace.oid = function.pronamespace
WHERE namespace.nspname = 'public' AND function.proname LIKE 'connetto\_%';
SELECT set_eq(
  $$SELECT relname::TEXT FROM pg_class JOIN pg_namespace ON pg_namespace.oid = relnamespace
    WHERE nspname = 'public' AND relname LIKE 'connetto\_%' AND relkind IN ('r', 'p')$$,
  'SELECT name FROM layer_relations', 'the layer holds exactly its declared relations');
SELECT set_eq(
  $$SELECT proname::TEXT FROM pg_proc JOIN pg_namespace ON pg_namespace.oid = pronamespace
    WHERE nspname = 'public' AND proname LIKE 'connetto\_%'$$,
  'SELECT name FROM layer_functions', 'the layer holds exactly its declared functions');

SELECT ok(relation.relrowsecurity AND relation.relforcerowsecurity, 'row security is forced on ' || relation.relname)
FROM layer_relations JOIN pg_class relation ON relation.oid = ('public.' || name)::regclass;

SELECT ok(NOT role.rolcanlogin AND NOT role.rolsuper AND NOT role.rolbypassrls AND NOT role.rolcreaterole AND NOT role.rolcreatedb,
  role.rolname || ' cannot log in, bypass row security or create roles')
FROM pg_roles role WHERE role.rolname IN ('connetto_layer_owner', 'connetto_sync_service', 'connetto_log_service', 'connetto_file_service');

-- Caller kinds reach only the relations open to them, which kind_catalog.sql checks column by column.
SELECT ok(NOT has_table_privilege(role.name, ('public.' || relation.name)::regclass, 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN')
  AND NOT has_any_column_privilege(role.name, ('public.' || relation.name)::regclass, 'SELECT,INSERT,UPDATE,REFERENCES'),
  format('%s reaches nothing of %s', role.name, relation.name))
FROM layer_relations relation CROSS JOIN checked_roles role
WHERE role.name IS DISTINCT FROM relation.service AND NOT (role.kind AND relation.callers);

SELECT is(has_function_privilege(role.name, ('public.' || function.name)::regproc, 'EXECUTE'), role.name = ANY(function.executors),
  format('%s executes %s only when granted', role.name, function.name))
FROM layer_functions function CROSS JOIN checked_roles role;

SELECT ok(NOT has_table_privilege(relation.service, ('public.' || relation.name)::regclass, 'TRUNCATE,REFERENCES,TRIGGER,MAINTAIN'),
  format('%s holds no maintenance privilege on %s', relation.service, relation.name))
FROM layer_relations relation WHERE relation.service IS NOT NULL;
SELECT ok(NOT has_table_privilege(role, relation.oid, 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE')
  AND NOT has_any_column_privilege(role, relation.oid, 'SELECT,INSERT,UPDATE,REFERENCES'),
  format('%s cannot reach core table %s', role, relation.relname))
FROM pg_class relation JOIN pg_namespace namespace ON namespace.oid = relation.relnamespace
CROSS JOIN unnest(ARRAY['connetto_sync_service', 'connetto_log_service', 'connetto_file_service', 'connetto_layer_owner']) AS roles(role)
WHERE namespace.nspname = 'public' AND relation.relkind IN ('r', 'p') AND relation.relname NOT LIKE 'connetto\_%';

SELECT is(relation.relreplident, 'f'::"char", 'replica identity is full on published ' || relation.relname)
FROM pg_class relation
WHERE relation.oid IN ('connetto_policy_changes'::regclass, 'connetto_writers'::regclass, 'connetto_settlements'::regclass, 'connetto_sync_events'::regclass, 'connetto_sync_event_writes'::regclass, 'connetto_sync_event_downloads'::regclass);

SELECT * FROM finish();
ROLLBACK;
