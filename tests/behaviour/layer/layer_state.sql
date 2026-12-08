\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
SELECT no_plan();

SELECT results_eq('SELECT singleton, changed FROM connetto_policy_changes', $$VALUES (true, false)$$, 'the policy marker is seeded unflipped');
SELECT is((SELECT count(*) FROM connetto_epoch), 0::bigint, 'no cluster is confirmed before a server records one');

SET ROLE connetto_sync_service;
INSERT INTO connetto_epoch (system_identifier) VALUES ('7300000000000000001');
INSERT INTO connetto_epoch (system_identifier) VALUES ('7300000000000000002')
  ON CONFLICT (singleton) DO UPDATE SET system_identifier = EXCLUDED.system_identifier;
SELECT results_eq('SELECT system_identifier FROM connetto_epoch', $$VALUES ('7300000000000000002'::TEXT)$$, 'the sync service records the confirmed cluster');
SELECT throws_ok($$INSERT INTO connetto_epoch (singleton, system_identifier) VALUES (false, '1')$$, '42501', NULL,
  'the sync service never chooses the epoch row');
SELECT throws_ok($$UPDATE connetto_epoch SET system_identifier = 'cluster'$$, '23514', NULL, 'a cluster identifier is decimal');
SELECT is((SELECT changed FROM connetto_policy_changes), false, 'the sync service reads the policy marker');
SELECT throws_ok('UPDATE connetto_policy_changes SET changed = true', '42501', NULL, 'the sync service cannot flip the policy marker');
SELECT throws_ok('SELECT public.connetto_mark_policy_changes()', '42501', NULL, 'the marker function runs only once granted');
RESET ROLE;
SELECT throws_ok($$INSERT INTO connetto_epoch (singleton, system_identifier) VALUES (false, '1')$$, '23514', NULL,
  'the epoch holds one row');

CREATE ROLE layer_test_migration NOLOGIN;
GRANT EXECUTE ON FUNCTION public.connetto_mark_policy_changes() TO layer_test_migration;
SET ROLE layer_test_migration;
SELECT public.connetto_mark_policy_changes();
RESET ROLE;
SELECT is((SELECT changed FROM connetto_policy_changes), true, 'a granted migration flips the policy marker');
SET ROLE layer_test_migration;
SELECT public.connetto_mark_policy_changes();
RESET ROLE;
SELECT is((SELECT changed FROM connetto_policy_changes), false, 'each flip publishes a change');
SELECT throws_ok($$INSERT INTO connetto_policy_changes VALUES (false, true)$$, '23514', NULL, 'the policy marker holds one row');

SELECT * FROM finish();
ROLLBACK;
