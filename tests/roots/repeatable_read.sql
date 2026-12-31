\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN ISOLATION LEVEL REPEATABLE READ;
SELECT plan(7);
SET ROLE authenticated;
SELECT throws_ok($$SELECT connetto_publish('recipes', '10000000-0000-7000-8000-000000000001', '50000000-0000-7000-8000-000000000001')$$,
  '25000', 'row-lock checks require read committed or serializable', 'publish refuses repeatable read');
-- The refusal comes before the lookup, so the keys name no row.
SELECT throws_ok(
  format('SELECT %s_recipes(%L, %L%s)', request, '10000000-0000-7000-8000-000000000001', '50000000-0000-7000-8000-000000000001', rest),
  '25000', 'row-lock checks require read committed or serializable', request || ' refuses repeatable read')
FROM (VALUES ('fork', ', 9'), ('submit', $$, '{}', '{}', '{}'$$), ('refresh', ''), ('accept', ''), ('dismiss', ''), ('withdraw', '')) requests (request, rest);
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
