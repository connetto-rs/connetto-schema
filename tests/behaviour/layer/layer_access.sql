\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
SELECT no_plan();

CREATE TEMP TABLE layer_relations (name TEXT PRIMARY KEY);
INSERT INTO layer_relations VALUES ('connetto_epoch'), ('connetto_policy_changes'), ('connetto_writers'), ('connetto_settlements'),
  ('connetto_session_writers'), ('connetto_courier_notices'), ('connetto_sync_events'), ('connetto_oplog_entries'),
  ('connetto_oplog_commits'), ('connetto_oplog_xids'), ('connetto_oplog_refusals'), ('connetto_oplog_rules');

SELECT is(relation.relowner::regrole::text, 'connetto_layer_owner', 'connetto_layer_owner owns ' || relation.relname)
FROM pg_class relation JOIN pg_namespace namespace ON namespace.oid = relation.relnamespace
WHERE namespace.nspname = 'public' AND relation.relname LIKE 'connetto\_%' AND relation.relkind IN ('r', 'p', 'S');
SELECT is(function.proowner::regrole::text, 'connetto_layer_owner', 'connetto_layer_owner owns function ' || function.proname)
FROM pg_proc function JOIN pg_namespace namespace ON namespace.oid = function.pronamespace
WHERE namespace.nspname = 'public' AND function.proname LIKE 'connetto\_%';
SELECT set_eq(
  $$SELECT relname::TEXT FROM pg_class JOIN pg_namespace ON pg_namespace.oid = relnamespace
    WHERE nspname = 'public' AND relname LIKE 'connetto\_%' AND relkind IN ('r', 'p')$$,
  'SELECT name FROM layer_relations', 'the layer holds exactly its twelve relations');

SELECT ok(relation.relrowsecurity AND relation.relforcerowsecurity, 'row security is forced on ' || relation.relname)
FROM layer_relations JOIN pg_class relation ON relation.oid = ('public.' || name)::regclass;

SELECT ok(NOT role.rolcanlogin AND NOT role.rolsuper AND NOT role.rolbypassrls AND NOT role.rolcreaterole AND NOT role.rolcreatedb,
  role.rolname || ' cannot log in, bypass row security or create roles')
FROM pg_roles role WHERE role.rolname IN ('connetto_layer_owner', 'connetto_sync_service', 'connetto_log_service');

SELECT ok(NOT has_table_privilege(kind, ('public.' || name)::regclass, privilege), format('%s cannot %s %s', kind, privilege, name))
FROM layer_relations
CROSS JOIN unnest(ARRAY['anon', 'authenticated', 'bot', 'bot_installation', 'delegated', 'authz_owner', 'authz_writer', 'authz_mover',
  'identity_writer', 'app_registrar', 'account_service', 'enrolment_service', 'account_auditor', 'abuse_service']) AS kinds(kind)
CROSS JOIN unnest(ARRAY['SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER', 'MAINTAIN']) AS privileges(privilege);
SELECT ok(NOT has_any_column_privilege(kind, ('public.' || name)::regclass, 'SELECT,INSERT,UPDATE,REFERENCES'),
  format('%s reaches no column of %s', kind, name))
FROM layer_relations
CROSS JOIN unnest(ARRAY['anon', 'authenticated', 'bot', 'bot_installation', 'delegated', 'authz_owner', 'authz_writer', 'authz_mover',
  'identity_writer', 'app_registrar', 'account_service', 'enrolment_service', 'account_auditor', 'abuse_service']) AS kinds(kind);

SELECT ok(NOT has_function_privilege(kind, function.oid, 'EXECUTE'), format('%s cannot execute %s', kind, function.proname))
FROM pg_proc function JOIN pg_namespace namespace ON namespace.oid = function.pronamespace
CROSS JOIN unnest(ARRAY['anon', 'authenticated', 'bot', 'bot_installation', 'delegated', 'authz_owner', 'authz_writer', 'authz_mover',
  'identity_writer', 'app_registrar', 'account_service', 'enrolment_service', 'account_auditor', 'abuse_service', 'connetto_sync_service']) AS kinds(kind)
WHERE namespace.nspname = 'public' AND function.proname LIKE 'connetto\_%';
SELECT ok(NOT has_function_privilege('connetto_log_service', 'public.connetto_mark_policy_changes()', 'EXECUTE'),
  'the log service cannot flip the policy marker');

SELECT ok(NOT has_table_privilege('connetto_sync_service', ('public.' || name)::regclass, 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE')
  AND NOT has_any_column_privilege('connetto_sync_service', ('public.' || name)::regclass, 'SELECT,INSERT,UPDATE,REFERENCES'),
  'the sync service has no access to ' || name)
FROM layer_relations WHERE name LIKE 'connetto\_oplog%';
SELECT ok(NOT has_table_privilege('connetto_log_service', ('public.' || name)::regclass, 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE')
  AND NOT has_any_column_privilege('connetto_log_service', ('public.' || name)::regclass, 'SELECT,INSERT,UPDATE,REFERENCES'),
  'the log service has no access to ' || name)
FROM layer_relations WHERE name NOT LIKE 'connetto\_oplog%';
SELECT ok(NOT has_table_privilege(role, ('public.' || name)::regclass, 'TRUNCATE,REFERENCES,TRIGGER,MAINTAIN'),
  format('%s holds no maintenance privilege on %s', role, name))
FROM layer_relations CROSS JOIN unnest(ARRAY['connetto_sync_service', 'connetto_log_service']) AS roles(role);
SELECT ok(NOT has_table_privilege(role, relation.oid, 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE')
  AND NOT has_any_column_privilege(role, relation.oid, 'SELECT,INSERT,UPDATE,REFERENCES'),
  format('%s cannot reach core table %s', role, relation.relname))
FROM pg_class relation JOIN pg_namespace namespace ON namespace.oid = relation.relnamespace
CROSS JOIN unnest(ARRAY['connetto_sync_service', 'connetto_log_service', 'connetto_layer_owner']) AS roles(role)
WHERE namespace.nspname = 'public' AND relation.relkind IN ('r', 'p') AND relation.relname NOT LIKE 'connetto\_%';

SELECT is(relation.relreplident, 'f'::"char", 'replica identity is full on published ' || relation.relname)
FROM pg_class relation
WHERE relation.oid IN ('connetto_policy_changes'::regclass, 'connetto_writers'::regclass, 'connetto_settlements'::regclass, 'connetto_sync_events'::regclass);

SELECT * FROM finish();
ROLLBACK;
