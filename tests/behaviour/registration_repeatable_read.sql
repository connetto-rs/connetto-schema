\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN ISOLATION LEVEL REPEATABLE READ;
SELECT plan(2);
SET LOCAL ROLE app_registrar;
SELECT throws_ok($query$SELECT authz.redeem_registration_code(NULL, NULL, NULL, NULL, '[]'::JSONB)$query$,
  '25000', 'row-lock checks require read committed or serializable', 'Redemption refuses a repeatable-read snapshot before locking');
SELECT throws_ok($query$SELECT authz.publish_list_version(NULL, NULL, 1, '[]'::JSONB)$query$,
  '25000', 'row-lock checks require read committed or serializable', 'Publication refuses a repeatable-read snapshot before locking');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
