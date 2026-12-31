\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir setup/recipes.sql
SELECT plan(17);

CREATE FUNCTION pg_temp.fork_soup(OUT fork_namespace UUID, OUT fork UUID) LANGUAGE sql AS $$ SELECT * FROM public.fork_recipes(
  (SELECT namespace_id FROM public.recipes WHERE id = '50000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 9) $$;
GRANT EXECUTE ON FUNCTION pg_temp.fork_soup() TO authenticated;
-- The bread a step of `root` uses, with the position it repeats.
CREATE FUNCTION pg_temp.used(root UUID, step UUID) RETURNS TABLE (factor INTEGER, step_position INTEGER) LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT factor, step_position FROM recipe_step_recipes WHERE recipe_id = root AND step_id = step
$$;
UPDATE user_grants SET role = 'writer' WHERE resource_id = :'soup' AND user_id = :'reader';

-- A row added under a step whose position the other side changed.
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT fork_namespace, fork AS fork_id FROM pg_temp.fork_soup() \gset a_
SELECT fork_namespace, fork AS fork_id FROM pg_temp.fork_soup() \gset b_
INSERT INTO recipe_step_recipes (recipe_namespace_id, recipe_id, step_namespace_id, step_id, used_recipe_namespace_id, used_recipe_id,
  root_kind, organization_namespace_id, organization_id, factor)
VALUES (:'a_fork_namespace', :'a_fork_id', :'namespace', :'boil', :'namespace', :'bread_revision', 'fork', :'namespace', :'organization', 5);
SELECT id AS proposal FROM submit_recipes(:'a_fork_namespace', :'a_fork_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset a_
UPDATE recipe_steps SET position = 4 WHERE recipe_id = :'b_fork_id' AND id = :'boil';
SELECT pg_temp.act(:'admin');
UPDATE recipe_steps SET position = 7 WHERE recipe_id = :'soup' AND id = :'boil';
SELECT pg_temp.act(:'reader');
SELECT is_empty(format('SELECT * FROM accept_recipes(%L, %L)', :'a_fork_namespace', :'a_proposal'), 'an added row under a step moved live is accepted');
RESET ROLE;
SELECT results_eq(format('SELECT * FROM pg_temp.used(%L, %L)', :'soup', :'boil'), 'VALUES (5, 7)', 'and holds the position of the live step');
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT lives_ok(format('SELECT refresh_recipes(%L, %L)', :'b_fork_namespace', :'b_fork_id'), 'a fork that moved the step takes the row added live');
RESET ROLE;
SELECT results_eq(format('SELECT * FROM pg_temp.used(%L, %L)', :'b_fork_id', :'boil'), 'VALUES (5, 4)', 'under the position the fork holds');
SELECT is_empty(format('SELECT 1 FROM recipe_step_recipes_conflicts WHERE recipe_id = %L', :'b_fork_id'), 'without a conflict');

-- A deleted row under a step whose position one side changed.
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT fork_namespace, fork AS fork_id FROM pg_temp.fork_soup() \gset c_
SELECT fork_namespace, fork AS fork_id FROM pg_temp.fork_soup() \gset d_
SELECT fork_namespace, fork AS fork_id FROM pg_temp.fork_soup() \gset e_
DELETE FROM recipe_step_recipes WHERE recipe_id = :'c_fork_id' AND step_id = :'boil';
UPDATE recipe_steps SET position = 9 WHERE recipe_id = :'c_fork_id' AND id = :'boil';
SELECT id AS proposal FROM submit_recipes(:'c_fork_namespace', :'c_fork_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset c_
DELETE FROM recipe_step_recipes WHERE recipe_id = :'d_fork_id' AND step_id = :'season';
SELECT id AS proposal FROM submit_recipes(:'d_fork_namespace', :'d_fork_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset d_
UPDATE recipe_steps SET position = 6 WHERE recipe_id = :'e_fork_id' AND id = :'season';
SELECT pg_temp.act(:'reader');
SELECT is_empty(format('SELECT * FROM accept_recipes(%L, %L)', :'c_fork_namespace', :'c_proposal'), 'a row deleted under a step the proposal moves is accepted');
RESET ROLE;
SELECT is_empty(format('SELECT * FROM pg_temp.used(%L, %L)', :'soup', :'boil'), 'and deleted');
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
UPDATE recipe_steps SET position = 3 WHERE recipe_id = :'soup' AND id = :'season';
SELECT pg_temp.act(:'reader');
SELECT is_empty(format('SELECT * FROM accept_recipes(%L, %L)', :'d_fork_namespace', :'d_proposal'), 'a row deleted under a step moved live is accepted');
RESET ROLE;
SELECT is_empty(format('SELECT * FROM pg_temp.used(%L, %L)', :'soup', :'season'), 'and deleted');
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT refresh_recipes(:'e_fork_namespace', :'e_fork_id');
RESET ROLE;
SELECT is_empty(format('SELECT 1 FROM pg_temp.used(%1$L, %2$L) UNION ALL SELECT 1 FROM recipe_step_recipes_conflicts WHERE recipe_id = %1$L', :'e_fork_id', :'season'),
  'a refresh deletes the row under a step the fork moved, without a conflict');

-- A step that measures another parameter once the unit of the first changed.
CREATE FUNCTION pg_temp.measured(root UUID) RETURNS TABLE (instruction TEXT, parameter UUID, unit TEXT) LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT instruction, measured_id, measured_unit FROM recipe_steps WHERE recipe_id = root ORDER BY instruction
$$;
CREATE FUNCTION pg_temp.measure(root UUID, step UUID, parameter UUID) RETURNS VOID LANGUAGE sql AS $$
  UPDATE public.recipe_steps held SET (measured_namespace_id, measured_id, measured_unit) =
    (SELECT target.namespace_id, target.id, target.unit FROM public.parameters target WHERE target.owner_id = root AND target.id = parameter)
  WHERE held.recipe_id = root AND held.id = step
$$;
GRANT EXECUTE ON FUNCTION pg_temp.measure(UUID, UUID, UUID) TO authenticated;
\set water 'a0000000-0000-7000-8000-000000000009'
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
INSERT INTO parameters (owner_namespace_id, owner_id, namespace_id, id, organization_namespace_id, organization_id, unit)
VALUES (:'namespace', :'soup', :'namespace', :'water', :'namespace', :'organization', 'litre');
SELECT pg_temp.measure(:'soup', :'boil', :'salt'), pg_temp.measure(:'soup', :'season', :'salt');
SELECT pg_temp.act(:'author');
SELECT fork_namespace, fork AS fork_id FROM pg_temp.fork_soup() \gset f_
SELECT fork_namespace, fork AS fork_id FROM pg_temp.fork_soup() \gset g_
SELECT fork_namespace, fork AS fork_id FROM pg_temp.fork_soup() \gset h_
UPDATE parameters SET unit = 'kilo' WHERE owner_id = :'f_fork_id' AND id = :'salt';
SELECT pg_temp.measure(:'f_fork_id', :'boil', :'water'), pg_temp.measure(:'f_fork_id', :'season', NULL);
SELECT id AS proposal FROM submit_recipes(:'f_fork_namespace', :'f_fork_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset f_
SELECT pg_temp.act(:'reader');
SELECT is_empty(format('SELECT * FROM accept_recipes(%L, %L)', :'f_fork_namespace', :'f_proposal'), 'steps leaving a parameter whose unit the proposal changes are accepted');
RESET ROLE;
SELECT results_eq(format('SELECT * FROM pg_temp.measured(%L)', :'soup'), format('VALUES (%L, %L::uuid, %L), (%L, NULL, NULL)', 'boil', :'water', 'litre', 'season'), 'and leave it');
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
UPDATE parameters SET unit = 'pound' WHERE owner_id = :'g_fork_id' AND id = :'salt';
SELECT lives_ok(format('SELECT refresh_recipes(%L, %L)', :'g_fork_namespace', :'g_fork_id'), 'a fork that changed the unit takes the steps leaving the parameter');
RESET ROLE;
SELECT results_eq(format('SELECT * FROM pg_temp.measured(%L)', :'g_fork_id'), format('VALUES (%L, %L::uuid, %L), (%L, NULL, NULL)', 'boil', :'water', 'litre', 'season'), 'which leave it there');
SELECT is_empty(format('SELECT 1 FROM recipe_steps_conflicts WHERE recipe_id = %L', :'g_fork_id'), 'without a conflict');
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT pg_temp.measure(:'h_fork_id', :'season', :'water');
SELECT id AS proposal FROM submit_recipes(:'h_fork_namespace', :'h_fork_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset h_
SELECT pg_temp.act(:'reader');
SELECT results_eq(format('SELECT row_key[2]::uuid, column_name FROM accept_recipes(%L, %L) ORDER BY 1, 2', :'h_fork_namespace', :'h_proposal'),
  format('VALUES (%1$L::uuid, %2$L), (%1$L, %3$L)', :'season', 'measured_id', 'measured_namespace_id'), 'a step both sides moved diverges');
RESET ROLE;
SELECT results_eq(format('SELECT * FROM pg_temp.measured(%L)', :'soup'), format('VALUES (%L, %L::uuid, %L), (%L, NULL, NULL)', 'boil', :'water', 'litre', 'season'), 'and stays');

SELECT * FROM finish();
ROLLBACK;
