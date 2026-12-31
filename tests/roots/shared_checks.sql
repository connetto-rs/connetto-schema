\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir setup/recipes.sql
SELECT plan(8);

CREATE FUNCTION pg_temp.fork_soup(OUT fork_namespace UUID, OUT fork UUID) LANGUAGE sql AS $$ SELECT * FROM public.fork_recipes(
  (SELECT namespace_id FROM public.recipes WHERE id = '50000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 9) $$;
GRANT EXECUTE ON FUNCTION pg_temp.fork_soup() TO authenticated;
CREATE FUNCTION pg_temp.held(root UUID) RETURNS TABLE (unit TEXT, minimum INTEGER, maximum INTEGER) LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT unit, minimum, maximum FROM parameters WHERE owner_id = root
$$;
UPDATE user_grants SET role = 'writer' WHERE resource_id = :'soup' AND user_id = :'reader';
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
UPDATE parameters SET minimum = 1, maximum = 9 WHERE owner_id = :'soup';

-- One side changes a range, the other the unit beside it.
SELECT pg_temp.act(:'author');
SELECT fork_namespace, fork AS fork_id FROM pg_temp.fork_soup() \gset a_
UPDATE parameters SET minimum = 2, maximum = 8 WHERE owner_id = :'a_fork_id';
SELECT id AS proposal FROM submit_recipes(:'a_fork_namespace', :'a_fork_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset a_
SELECT pg_temp.act(:'admin');
UPDATE parameters SET unit = 'kilo' WHERE owner_id = :'soup';
SELECT pg_temp.act(:'reader');
SELECT is_empty(format('SELECT * FROM accept_recipes(%L, %L)', :'a_fork_namespace', :'a_proposal'), 'a range one side changed is accepted beside a unit changed live');
RESET ROLE;
SELECT results_eq(format('SELECT * FROM pg_temp.held(%L)', :'soup'), $$VALUES ('kilo', 2, 8)$$, 'and both changes are kept');

-- Each side moves one end of the range past the end the other holds.
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT fork_namespace, fork AS fork_id FROM pg_temp.fork_soup() \gset b_
SELECT fork_namespace, fork AS fork_id FROM pg_temp.fork_soup() \gset c_
UPDATE parameters SET minimum = 7, unit = 'pound' WHERE owner_id IN (:'b_fork_id', :'c_fork_id');
SELECT id AS proposal FROM submit_recipes(:'b_fork_namespace', :'b_fork_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset b_
SELECT pg_temp.act(:'admin');
UPDATE parameters SET maximum = 5 WHERE owner_id = :'soup';
SELECT pg_temp.act(:'reader');
SELECT results_eq(format('SELECT column_name FROM accept_recipes(%L, %L) ORDER BY 1', :'b_fork_namespace', :'b_proposal'), $$VALUES ('maximum'), ('minimum')$$,
  'a range each side changed one end of diverges');
RESET ROLE;
SELECT results_eq(format('SELECT * FROM pg_temp.held(%L)', :'soup'), $$VALUES ('kilo', 2, 5)$$, 'and stays as the live recipe holds it');
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT lives_ok(format('SELECT refresh_recipes(%L, %L)', :'c_fork_namespace', :'c_fork_id'), 'a fork is refreshed onto the other end');
RESET ROLE;
SELECT results_eq(format('SELECT * FROM pg_temp.held(%L)', :'c_fork_id'), $$VALUES ('pound', 7, 8)$$, 'and keeps its range');
SELECT results_eq(format('SELECT base_minimum, base_maximum, live_minimum, live_maximum, fork_minimum, fork_maximum FROM parameters_conflicts WHERE owner_id = %L', :'c_fork_id'),
  $$VALUES (2, 8, 2, 5, 7, 8)$$, 'with a conflict');

-- The author settles it with a range holding both ends.
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
UPDATE parameters SET minimum = 3, maximum = 5 WHERE owner_id = :'c_fork_id';
DELETE FROM parameters_conflicts WHERE owner_id = :'c_fork_id';
SELECT id AS proposal FROM submit_recipes(:'c_fork_namespace', :'c_fork_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset c_
SELECT pg_temp.act(:'reader');
SELECT is_empty(format('SELECT * FROM accept_recipes(%L, %L)', :'c_fork_namespace', :'c_proposal'), 'the settled range is accepted');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
