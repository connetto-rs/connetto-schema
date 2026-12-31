\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir setup/recipes.sql
SELECT plan(12);
UPDATE user_grants SET role = 'writer' WHERE resource_id = :'soup' AND user_id = :'reader';

SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT namespace_id AS fork_namespace, id AS fork_id FROM connetto_fork('recipes', :'namespace', :'soup', 9) \gset
SELECT is((SELECT kind::TEXT FROM recipes WHERE id = :'fork_id'), 'fork', 'connetto_fork answers the key of a fork');
UPDATE recipes SET name = 'broth' WHERE id = :'fork_id';
SELECT id AS savepoint_id FROM connetto_refresh('recipes', :'fork_namespace', :'fork_id') \gset
SELECT is((SELECT kind::TEXT FROM resources WHERE id = :'savepoint_id'), 'savepoint', 'connetto_refresh answers the key of a savepoint');
SELECT id AS proposal_id FROM connetto_submit('recipes', :'fork_namespace', :'fork_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset
SELECT is((SELECT name::TEXT FROM recipes WHERE id = :'proposal_id' AND kind = 'proposal'), 'broth', 'connetto_submit answers the key of a proposal');
RESET ROLE;
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
UPDATE recipes SET name = 'stew' WHERE id = :'soup';
RESET ROLE;
SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT results_eq(format('SELECT * FROM connetto_accept(%L, %L, %L)', 'recipes', :'fork_namespace', :'proposal_id'),
  $$VALUES ('recipes', '{}'::TEXT[], 'name')$$, 'connetto_accept answers the conflicts');
SELECT lives_ok(format('SELECT connetto_dismiss(%L, %L, %L)', 'recipes', :'fork_namespace', :'proposal_id'), 'connetto_dismiss closes a submission');
RESET ROLE;
SELECT is((SELECT outcome::TEXT FROM submission_decisions WHERE proposal_id = :'proposal_id'), 'dismissed', 'a dismissal is recorded');
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT lives_ok(format('SELECT connetto_withdraw(%L, %L, %L)', 'recipes', :'namespace', :'fork'), 'connetto_withdraw closes a submission');
SELECT throws_ok(format('SELECT connetto_fork(%L, %L, %L, 9)', 'recipe_steps', :'namespace', :'soup'), '22023', 'recipe_steps is no table with forks', 'a table inside a root is refused');
SELECT throws_ok(format('SELECT connetto_withdraw(%L, %L, %L)', 'public.recipes', :'namespace', :'fork'), '22023', NULL, 'a qualified name is refused');
SELECT throws_ok(format('SELECT connetto_dismiss(NULL, %L, %L)', :'namespace', :'proposal'), '22023', NULL, 'a missing name is refused');
RESET ROLE;
SELECT is((SELECT outcome::TEXT FROM submission_decisions WHERE proposal_id = :'proposal'), 'withdrawn', 'a withdrawal is recorded');
SELECT is_empty($$SELECT proname FROM pg_proc WHERE pronamespace = 'public'::regnamespace AND proname LIKE 'connetto\_%' AND (prosecdef AND proname <> 'connetto_publication' OR has_function_privilege('public', oid, 'EXECUTE'))$$,
  'the forwarding functions are closed to PUBLIC and all but the publication preview run as their caller');
SELECT * FROM finish();
ROLLBACK;
