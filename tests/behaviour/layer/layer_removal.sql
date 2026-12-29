\set ON_ERROR_STOP 1
SET search_path = public, authz, test_tools;
BEGIN;
\i /schema/tests/fixture.sql
SELECT no_plan();

SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001');
SET ROLE account_service;
SELECT authz.create_login_session('30000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001', sha256('refresh'),
  now() + interval '1 hour', now() + interval '1 day', 'oidc', 'https://issuer.example', NULL);
RESET ROLE;
SET ROLE connetto_sync_service;
INSERT INTO connetto_writers (user_id, device_key) VALUES ('10000000-0000-7000-8000-000000000001', sha256('device'));
INSERT INTO connetto_sync_events (operation, user_id, operator_id)
  VALUES ('data_erased', '10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000003');
RESET ROLE;
\set major 17
\ir ../../../layers/connetto/privileged/add-major.sql
SET ROLE connetto_log_service;
INSERT INTO connetto_oplog_rules (major, table_name, fingerprint) VALUES (17, 'resources', 'f1');
RESET ROLE;
CREATE ROLE layer_test_migration NOLOGIN;
GRANT EXECUTE ON FUNCTION public.connetto_mark_policy_changes() TO layer_test_migration;
SET ROLE layer_test_migration;
SELECT public.connetto_mark_policy_changes();
RESET ROLE;

\i /schema/layers/connetto/007-file-caps/down.sql
\i /schema/layers/connetto/006-files/down.sql
\i /schema/layers/connetto/005-caps/down.sql
\i /schema/layers/connetto/004-oplog/down.sql
\i /schema/layers/connetto/003-sync-events/down.sql
\i /schema/layers/connetto/002-writers/down.sql
\i /schema/layers/connetto/001-state/down.sql

SELECT is_empty($$SELECT relname FROM pg_class JOIN pg_namespace ON pg_namespace.oid = relnamespace
  WHERE nspname = 'public' AND relname LIKE 'connetto\_%'$$, 'no layer relation, index or sequence remains');
SELECT is_empty($$SELECT typname FROM pg_type JOIN pg_namespace ON pg_namespace.oid = typnamespace
  WHERE nspname = 'public' AND typname LIKE 'connetto\_%'$$, 'no layer type remains');
SELECT is_empty($$SELECT proname FROM pg_proc JOIN pg_namespace ON pg_namespace.oid = pronamespace
  WHERE nspname = 'public' AND proname LIKE 'connetto\_%'$$, 'no layer function remains');
SELECT is_empty($$SELECT polname FROM pg_policy WHERE polname LIKE 'connetto\_%'$$, 'no layer policy remains');
SELECT ok(NOT has_schema_privilege('connetto_layer_owner', 'public', 'CREATE'), 'the layer owner creates nothing once removed');
SELECT is_empty($$SELECT FROM pg_shdepend dependency JOIN pg_database base ON base.oid = dependency.dbid
  WHERE base.datname = current_database()
    AND dependency.refobjid IN ('connetto_layer_owner'::regrole, 'connetto_sync_service'::regrole, 'connetto_log_service'::regrole,
      'connetto_file_service'::regrole)$$,
  'no object of this database depends on a layer role');

SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT results_eq('SELECT id FROM login_sessions', $$VALUES ('30000000-0000-7000-8000-000000000001'::UUID)$$,
  'core rows and policies work once the layer is removed');
RESET ROLE;
SET ROLE account_service;
SELECT ok(authz.revoke_login_session('30000000-0000-7000-8000-000000000001','logged_out'), 'core services work once the layer is removed');
RESET ROLE;

\i /schema/layers/connetto/001-state/up.sql
\i /schema/layers/connetto/002-writers/up.sql
\i /schema/layers/connetto/003-sync-events/up.sql
\i /schema/layers/connetto/004-oplog/up.sql
\i /schema/layers/connetto/005-caps/up.sql
\i /schema/layers/connetto/006-files/up.sql
\i /schema/layers/connetto/007-file-caps/up.sql

SELECT results_eq('SELECT singleton, changed FROM connetto_policy_changes', $$VALUES (true, false)$$,
  'reapplying the layer seeds the policy marker');
SELECT is_empty('SELECT FROM connetto_writers', 'reapplying the layer starts with no writer');
SELECT is_empty('SELECT FROM pg_inherits WHERE inhparent = $$connetto_oplog_entries$$::regclass', 'reapplying the layer starts with no major');
SET ROLE connetto_sync_service;
SELECT lives_ok($$INSERT INTO connetto_writers (user_id, device_key) VALUES ('10000000-0000-7000-8000-000000000001', sha256('device'))$$,
  'the reapplied layer serves the sync service');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
