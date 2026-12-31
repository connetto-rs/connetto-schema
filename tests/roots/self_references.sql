\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir setup/recipes.sql
SELECT plan(17);
UPDATE user_grants SET role = 'writer' WHERE resource_id = :'soup' AND user_id = :'reader';

CREATE FUNCTION pg_temp.step_id(name TEXT) RETURNS UUID LANGUAGE sql AS $$ SELECT ('b0000000-0000-7000-8000-' || substr(md5(name), 1, 12))::uuid $$;
-- Adds a step to a root after another of its steps.
CREATE FUNCTION pg_temp.add(root UUID, minter UUID, step_name TEXT, previous TEXT) RETURNS VOID LANGUAGE sql AS $$
  INSERT INTO public.recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, root_kind, organization_namespace_id, organization_id, instruction,
    previous_step_namespace_id, previous_step_id)
  SELECT recipe.namespace_id, recipe.id, minter, pg_temp.step_id(step_name), recipe.kind, recipe.organization_namespace_id, recipe.organization_id, step_name,
    step.namespace_id, step.id
  FROM public.recipes recipe LEFT JOIN public.recipe_steps step ON (step.recipe_id, step.instruction) = (recipe.id, previous) WHERE recipe.id = root
$$;
CREATE FUNCTION pg_temp.point(root UUID, name TEXT, previous TEXT) RETURNS VOID LANGUAGE sql AS $$
  UPDATE public.recipe_steps step SET previous_step_namespace_id = other.namespace_id, previous_step_id = other.id
  FROM public.recipe_steps other WHERE step.recipe_id = root AND step.instruction = name AND other.recipe_id = root AND other.instruction = previous
$$;
CREATE FUNCTION pg_temp.fork_soup(OUT fork_namespace UUID, OUT fork UUID) LANGUAGE sql AS $$ SELECT * FROM public.fork_recipes(
  (SELECT namespace_id FROM public.recipes WHERE id = '50000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 20) $$;
GRANT EXECUTE ON FUNCTION pg_temp.step_id(TEXT), pg_temp.add(UUID, UUID, TEXT, TEXT), pg_temp.point(UUID, TEXT, TEXT), pg_temp.fork_soup() TO authenticated;
-- The steps of a root whose instruction starts with `prefix`, each with the step it follows.
CREATE FUNCTION pg_temp.held(root UUID, prefix TEXT) RETURNS SETOF TEXT LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT step.instruction || coalesce(' after ' || other.instruction, '') FROM recipe_steps step LEFT JOIN recipe_steps other
    ON (other.recipe_id, other.id) = (step.recipe_id, step.previous_step_id)
  WHERE step.recipe_id = root AND step.instruction LIKE prefix || '_' ORDER BY 1
$$;
CREATE FUNCTION pg_temp.conflicts(root UUID) RETURNS TABLE (id UUID, live_present BOOLEAN, fork_present BOOLEAN) LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT id, live_present, fork_present FROM recipe_steps_conflicts WHERE recipe_id = root ORDER BY id
$$;
GRANT EXECUTE ON FUNCTION pg_temp.held(UUID, TEXT), pg_temp.conflicts(UUID) TO authenticated;

SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT pg_temp.add(:'soup', :'namespace', name, NULL) FROM unnest('{a1,a2,b1,b2,c1,c2,d1,d2,e1,f1,g1,h1}'::text[]) name;
SELECT pg_temp.add(:'soup', :'namespace', 'g2', 'g1'), pg_temp.add(:'soup', :'namespace', 'h2', 'h1');
SELECT pg_temp.add(:'soup', :'namespace', 'g3', 'g2');

-- A proposal deletes a step the live recipe points another at.
SELECT pg_temp.act(:'author');
SELECT fork_namespace, fork AS id FROM pg_temp.fork_soup() \gset a_
DELETE FROM recipe_steps WHERE recipe_id = :'a_id' AND instruction = 'a1';
SELECT id AS proposal FROM submit_recipes(:'a_fork_namespace', :'a_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset a_
SELECT pg_temp.act(:'admin');
SELECT pg_temp.point(:'soup', 'a2', 'a1');
SELECT pg_temp.act(:'reader');
SELECT results_eq(format('SELECT table_name, row_key[cardinality(row_key)]::uuid FROM accept_recipes(%L, %L) held (table_name, row_key, column_name)', :'a_fork_namespace', :'a_proposal'),
  $$VALUES ('recipe_steps', pg_temp.step_id('a1'))$$, 'a proposal deleting a step a live one follows diverges');

-- The live recipe deletes a step the fork points another at.
SELECT pg_temp.act(:'author');
SELECT fork_namespace, fork AS id FROM pg_temp.fork_soup() \gset b_
SELECT pg_temp.point(:'b_id', 'b2', 'b1');
SELECT id AS proposal FROM submit_recipes(:'b_fork_namespace', :'b_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset b_
SELECT pg_temp.act(:'admin');
DELETE FROM recipe_steps WHERE recipe_id = :'soup' AND instruction = 'b1';
SELECT pg_temp.act(:'reader');
SELECT results_eq(format('SELECT table_name, row_key[cardinality(row_key)]::uuid FROM accept_recipes(%L, %L) held (table_name, row_key, column_name)', :'b_fork_namespace', :'b_proposal'),
  $$VALUES ('recipe_steps', pg_temp.step_id('b1'))$$, 'a proposal pointing a step at one the live recipe deleted diverges');
SELECT pg_temp.act(:'author');
SELECT lives_ok(format('SELECT refresh_recipes(%L, %L)', :'b_fork_namespace', :'b_id'), 'the fork is refreshed');
SELECT results_eq(format('SELECT pg_temp.held(%L, %L)', :'b_id', 'b'), $$VALUES ('b1'), ('b2 after b1')$$, 'it keeps the step it points at');
SELECT results_eq(format('SELECT * FROM pg_temp.conflicts(%L)', :'b_id'), $$VALUES (pg_temp.step_id('b1'), FALSE, TRUE)$$, 'which becomes a conflict');

-- The live recipe points a step at one the fork deleted, or adds steps after it.
SELECT fork_namespace, fork AS id FROM pg_temp.fork_soup() \gset c_
DELETE FROM recipe_steps WHERE recipe_id = :'c_id' AND instruction IN ('c1', 'e1');
SELECT pg_temp.act(:'admin');
SELECT pg_temp.point(:'soup', 'c2', 'c1');
SELECT pg_temp.add(:'soup', :'namespace', 'e2', 'e1');
SELECT pg_temp.add(:'soup', :'namespace', 'e3', 'e2');
SELECT pg_temp.act(:'author');
SELECT lives_ok(format('SELECT refresh_recipes(%L, %L)', :'c_fork_namespace', :'c_id'), 'a fork that deleted steps live ones follow is refreshed');
SELECT results_eq(format('SELECT pg_temp.held(%L, %L)', :'c_id', 'c'), $$VALUES ('c2')$$, 'the step keeps the place the fork gives it');
SELECT is_empty(format('SELECT pg_temp.held(%L, %L)', :'c_id', 'e'), 'the steps added after a deleted one stay out, one after another');
SELECT results_eq(format('SELECT * FROM pg_temp.conflicts(%L)', :'c_id'),
  $$SELECT step, TRUE, FALSE FROM unnest(ARRAY[pg_temp.step_id('c1'), pg_temp.step_id('e1')]) step ORDER BY step$$, 'and the deleted steps become conflicts');

-- Both sides leave the reference alone, and only one of the steps changed.
SELECT fork_namespace, fork AS id FROM pg_temp.fork_soup() \gset g_
UPDATE recipe_steps SET duration = 5 WHERE recipe_id = :'g_id' AND instruction = 'g3';
SELECT id AS proposal FROM submit_recipes(:'g_fork_namespace', :'g_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset g_
SELECT pg_temp.act(:'admin');
DELETE FROM recipe_steps WHERE recipe_id = :'soup' AND instruction IN ('g1', 'g2', 'g3', 'h1', 'h2');
SELECT pg_temp.act(:'author');
SELECT lives_ok(format('SELECT refresh_recipes(%L, %L)', :'g_fork_namespace', :'g_id'), 'a fork that changed the last of three deleted steps is refreshed');
SELECT results_eq(format('SELECT pg_temp.held(%L, %L)', :'g_id', 'g'), $$VALUES ('g1'), ('g2 after g1'), ('g3 after g2')$$, 'it keeps the steps the changed one follows');
SELECT is_empty(format('SELECT pg_temp.held(%L, %L)', :'g_id', 'h'), 'and loses deleted steps no kept one follows');
SELECT ok(EXISTS (SELECT 1 FROM pg_temp.conflicts(:'g_id') held WHERE held.id = pg_temp.step_id('g3')), 'the changed step becomes a conflict');

-- A proposal without a disagreement adds steps after one another and deletes a chain.
SELECT fork_namespace, fork AS id FROM pg_temp.fork_soup() \gset f_
SELECT pg_temp.add(:'f_id', :'author_namespace', 'f2', 'f1');
SELECT pg_temp.add(:'f_id', :'author_namespace', 'f3', 'f2');
SELECT pg_temp.point(:'f_id', 'd2', 'd1');
SELECT pg_temp.point(:'f_id', 'f1', 'd2');
DELETE FROM recipe_steps WHERE recipe_id = :'f_id' AND instruction IN ('a1', 'a2');
SELECT id AS proposal FROM submit_recipes(:'f_fork_namespace', :'f_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset f_
SELECT pg_temp.act(:'reader');
SELECT is_empty(format('SELECT * FROM accept_recipes(%L, %L)', :'f_fork_namespace', :'f_proposal'), 'a proposal that chains and deletes steps is accepted');
SELECT results_eq(format('SELECT pg_temp.held(%L, %L)', :'soup', 'f'), $$VALUES ('f1 after d2'), ('f2 after f1'), ('f3 after f2')$$, 'the live recipe holds the added steps in order');
SELECT results_eq(format('SELECT pg_temp.held(%L, %L)', :'soup', 'd'), $$VALUES ('d1'), ('d2 after d1')$$, 'and the moved one');
SELECT is_empty(format('SELECT pg_temp.held(%L, %L)', :'soup', 'a'), 'and no deleted one');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
