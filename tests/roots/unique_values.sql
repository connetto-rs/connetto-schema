\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir setup/recipes.sql
SELECT plan(28);
UPDATE user_grants SET role = 'writer' WHERE resource_id = :'soup' AND user_id = :'reader';

CREATE FUNCTION pg_temp.choice_id(number INTEGER) RETURNS UUID LANGUAGE sql AS $$ SELECT ('a1000000-0000-7000-8000-' || lpad(number::text, 12, '0'))::uuid $$;
-- Adds a choice of salt to a root.
CREATE FUNCTION pg_temp.add(root UUID, minter UUID, number INTEGER, choice TEXT) RETURNS VOID LANGUAGE sql AS $$
  INSERT INTO public.parameter_choices (owner_namespace_id, owner_id, namespace_id, id, owner_kind, parameter_namespace_id, parameter_id,
    organization_namespace_id, organization_id, choice)
  SELECT parameter.owner_namespace_id, parameter.owner_id, minter, pg_temp.choice_id(number), parameter.owner_kind, parameter.namespace_id, parameter.id,
    parameter.organization_namespace_id, parameter.organization_id, choice FROM public.parameters parameter WHERE parameter.owner_id = root
$$;
CREATE FUNCTION pg_temp.fork_soup(OUT fork_namespace UUID, OUT fork UUID) LANGUAGE sql AS $$ SELECT * FROM public.fork_recipes(
  (SELECT namespace_id FROM public.recipes WHERE id = '50000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 9) $$;
CREATE FUNCTION pg_temp.held(root UUID, prefix TEXT) RETURNS TABLE (id UUID, choice TEXT) LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT id, choice FROM parameter_choices WHERE owner_id = root AND choice LIKE prefix || '%' ORDER BY choice
$$;
CREATE FUNCTION pg_temp.conflicts(root UUID) RETURNS TABLE (id UUID, base TEXT, live TEXT, fork TEXT) LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT id, base_choice, live_choice, fork_choice FROM parameter_choices_conflicts WHERE owner_id = root ORDER BY id
$$;
CREATE FUNCTION pg_temp.write(root UUID, old TEXT, new TEXT) RETURNS VOID LANGUAGE sql AS $$
  UPDATE public.parameter_choices SET choice = new WHERE owner_id = root AND choice = old
$$;
CREATE FUNCTION pg_temp.move(root UUID, choice TEXT, rank INTEGER) RETURNS VOID LANGUAGE sql AS $$
  UPDATE public.parameter_choices held SET rank = move.rank WHERE held.owner_id = root AND held.choice = move.choice
$$;
CREATE FUNCTION pg_temp.ranks(root UUID, prefix TEXT) RETURNS TABLE (choice TEXT, rank INTEGER) LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT choice, rank FROM parameter_choices WHERE owner_id = root AND choice LIKE prefix || '%' ORDER BY choice
$$;
GRANT EXECUTE ON FUNCTION pg_temp.move(UUID, TEXT, INTEGER), pg_temp.ranks(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION pg_temp.choice_id(INTEGER), pg_temp.add(UUID, UUID, INTEGER, TEXT), pg_temp.fork_soup(), pg_temp.held(UUID, TEXT),
  pg_temp.conflicts(UUID), pg_temp.write(UUID, TEXT, TEXT) TO authenticated;

SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT pg_temp.add(:'soup', :'namespace', 21, 'a reused'), pg_temp.add(:'soup', :'namespace', 22, 'a moved'), pg_temp.add(:'soup', :'namespace', 23, 'a next'),
  pg_temp.add(:'soup', :'namespace', 24, 'b left'), pg_temp.add(:'soup', :'namespace', 25, 'b right'), pg_temp.add(:'soup', :'namespace', 26, 'c');

-- A proposal gives the value of a deleted choice and those of changed ones to other choices.
SELECT pg_temp.act(:'author');
SELECT fork_namespace, fork AS id FROM pg_temp.fork_soup() \gset late_
SELECT fork_namespace, fork AS id FROM pg_temp.fork_soup() \gset a_
DELETE FROM parameter_choices WHERE owner_id = :'a_id' AND choice = 'a reused';
SELECT pg_temp.add(:'a_id', :'author_namespace', 31, 'a reused'), pg_temp.write(:'a_id', 'a next', 'a last'),
  pg_temp.write(:'a_id', 'a moved', 'a next'), pg_temp.add(:'a_id', :'author_namespace', 32, 'a moved');
SELECT id AS proposal FROM submit_recipes(:'a_fork_namespace', :'a_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset a_
SELECT pg_temp.act(:'reader');
SELECT is_empty(format('SELECT * FROM accept_recipes(%L, %L)', :'a_fork_namespace', :'a_proposal'), 'a proposal giving unique values to other rows is accepted');
PREPARE moved AS VALUES (pg_temp.choice_id(23), 'a last'), (pg_temp.choice_id(32), 'a moved'), (pg_temp.choice_id(22), 'a next'), (pg_temp.choice_id(31), 'a reused');
SELECT results_eq(format('SELECT * FROM pg_temp.held(%L, %L)', :'soup', 'a'), 'moved', 'and the live recipe holds each value where the proposal put it');
SELECT pg_temp.act(:'author');
SELECT lives_ok(format('SELECT refresh_recipes(%L, %L)', :'late_fork_namespace', :'late_id'), 'a fork is refreshed onto it');
SELECT results_eq(format('SELECT * FROM pg_temp.held(%L, %L)', :'late_id', 'a'), 'moved', 'and holds the same values');
SELECT is_empty(format('SELECT 1 FROM pg_temp.conflicts(%L)', :'late_id'), 'without a conflict');

-- A proposal swaps two values.
SELECT pg_temp.write(:'late_id', 'b left', 'b'), pg_temp.write(:'late_id', 'b right', 'b left'), pg_temp.write(:'late_id', 'b', 'b right');
SELECT id AS proposal FROM submit_recipes(:'late_fork_namespace', :'late_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset late_
SELECT pg_temp.act(:'reader');
SELECT results_eq(format('SELECT row_key[2]::uuid, column_name FROM accept_recipes(%L, %L) ORDER BY 1', :'late_fork_namespace', :'late_proposal'),
  $$VALUES (pg_temp.choice_id(24), 'choice'), (pg_temp.choice_id(25), 'choice')$$, 'swapped values diverge');
SELECT results_eq(format('SELECT * FROM pg_temp.held(%L, %L)', :'soup', 'b'), $$VALUES (pg_temp.choice_id(24), 'b left'), (pg_temp.choice_id(25), 'b right')$$,
  'and the live recipe keeps them');

-- The live recipe swaps two values, and both sides add one value and move another choice to it.
SELECT pg_temp.act(:'author');
SELECT fork_namespace, fork AS id FROM pg_temp.fork_soup() \gset c_
SELECT fork_namespace, fork AS id FROM pg_temp.fork_soup() \gset d_
SELECT pg_temp.add(:'c_id', :'author_namespace', 41, 'c both'), pg_temp.add(:'c_id', :'author_namespace', 42, 'c mine'),
  pg_temp.add(:'d_id', :'author_namespace', 43, 'c both');
SELECT pg_temp.act(:'admin');
SELECT pg_temp.write(:'soup', 'b left', 'b'), pg_temp.write(:'soup', 'b right', 'b left'), pg_temp.write(:'soup', 'b', 'b right');
SELECT pg_temp.add(:'soup', :'namespace', 51, 'c both'), pg_temp.write(:'soup', 'c', 'c mine'), pg_temp.add(:'soup', :'namespace', 52, 'c');
SELECT pg_temp.act(:'author');
SELECT id AS proposal FROM submit_recipes(:'d_fork_namespace', :'d_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset d_
SELECT pg_temp.act(:'reader');
SELECT results_eq(format('SELECT table_name, row_key[2]::uuid, column_name FROM accept_recipes(%L, %L)', :'d_fork_namespace', :'d_proposal'),
  $$VALUES ('parameter_choices', pg_temp.choice_id(43), NULL::text)$$, 'an added choice with a value the live recipe added too diverges');
SELECT pg_temp.act(:'author');
SELECT lives_ok(format('SELECT refresh_recipes(%L, %L)', :'c_fork_namespace', :'c_id'), 'a fork holding values the live recipe gave to other rows is refreshed');
SELECT results_eq(format('SELECT * FROM pg_temp.held(%L, %L)', :'c_id', 'b'), $$VALUES (pg_temp.choice_id(24), 'b left'), (pg_temp.choice_id(25), 'b right')$$,
  'it keeps the values the live recipe swapped');
SELECT results_eq(format('SELECT * FROM pg_temp.held(%L, %L)', :'c_id', 'c '), $$VALUES (pg_temp.choice_id(41), 'c both'), (pg_temp.choice_id(42), 'c mine')$$,
  'and those it added');
SELECT results_eq(format('SELECT * FROM pg_temp.conflicts(%L)', :'c_id'), $$VALUES (pg_temp.choice_id(24), 'b left', 'b right', 'b left'),
  (pg_temp.choice_id(25), 'b right', 'b left', 'b right'), (pg_temp.choice_id(26), 'c', 'c mine', 'c'), (pg_temp.choice_id(51), NULL, 'c both', NULL),
  (pg_temp.choice_id(52), NULL, 'c', NULL)$$, 'and each value that found no place becomes a conflict');
RESET ROLE;

-- A value held in a frozen copy or another root holds no row back.
SELECT is((SELECT count(*) FROM parameter_choices WHERE choice = 'c both' AND owner_id IN (:'soup', :'c_id', :'d_id')), 3::bigint, 'each root holds its own value');
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
DELETE FROM parameter_choices_conflicts WHERE owner_id = :'c_id';
SELECT pg_temp.write(:'c_id', 'c both', 'c ours');
SELECT lives_ok(format('SELECT refresh_recipes(%L, %L)', :'c_fork_namespace', :'c_id'), 'a fork whose conflicts are settled is refreshed again');
SELECT is_empty(format('SELECT 1 FROM pg_temp.conflicts(%L)', :'c_id'), 'without a new conflict');
SELECT results_eq(format('SELECT * FROM pg_temp.held(%L, %L)', :'c_id', 'c '), $$VALUES (pg_temp.choice_id(42), 'c mine'), (pg_temp.choice_id(41), 'c ours')$$,
  'and keeps what its author chose');

-- A proposal reorders three choices, which pass their ranks around.
SELECT pg_temp.act(:'admin');
SELECT pg_temp.add(:'soup', :'namespace', 60 + place, 'r' || place), pg_temp.move(:'soup', 'r' || place, place),
  pg_temp.add(:'soup', :'namespace', 70 + place, 's' || place), pg_temp.move(:'soup', 's' || place, 10 + place) FROM generate_series(1, 3) place;
SELECT pg_temp.act(:'author');
SELECT fork_namespace, fork AS id FROM pg_temp.fork_soup() \gset e_
SELECT fork_namespace, fork AS id FROM pg_temp.fork_soup() \gset f_
SELECT pg_temp.move(:'f_id', 'r1', 90), pg_temp.move(:'f_id', 'r3', 1), pg_temp.move(:'f_id', 'r2', 3), pg_temp.move(:'f_id', 'r1', 2);
SELECT id AS proposal FROM submit_recipes(:'f_fork_namespace', :'f_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset f_
SELECT pg_temp.act(:'reader');
SELECT is_empty(format('SELECT * FROM accept_recipes(%L, %L)', :'f_fork_namespace', :'f_proposal'), 'a proposal reordering choices is accepted');
SELECT results_eq(format('SELECT * FROM pg_temp.ranks(%L, %L)', :'soup', 'r'), $$VALUES ('r1', 2), ('r2', 3), ('r3', 1)$$, 'and the live recipe holds the new order');

-- A fork takes that order beside ranks that wait for one it gave to a choice of its own.
SELECT pg_temp.act(:'author');
DELETE FROM parameter_choices WHERE owner_id = :'e_id' AND choice = 's3';
SELECT pg_temp.add(:'e_id', :'author_namespace', 81, 'mine'), pg_temp.move(:'e_id', 'mine', 14);
SELECT pg_temp.act(:'admin');
SELECT pg_temp.move(:'soup', 's2', 14), pg_temp.move(:'soup', 's1', 12);
SELECT pg_temp.act(:'author');
SELECT lives_ok(format('SELECT refresh_recipes(%L, %L)', :'e_fork_namespace', :'e_id'), 'a fork is refreshed onto the new order');
SELECT results_eq(format('SELECT * FROM pg_temp.ranks(%L, %L)', :'e_id', 'r'), $$VALUES ('r1', 2), ('r2', 3), ('r3', 1)$$, 'and holds it');
SELECT results_eq(format('SELECT * FROM pg_temp.ranks(%L, %L)', :'e_id', 's'), $$VALUES ('s1', 11), ('s2', 12)$$, 'ranks that wait for its own choice stay');
RESET ROLE;
SELECT results_eq(format('SELECT id, base_rank, live_rank, fork_rank FROM parameter_choices_conflicts WHERE owner_id = %L ORDER BY id', :'e_id'),
  $$VALUES (pg_temp.choice_id(71), 11, 12, 11), (pg_temp.choice_id(72), 12, 14, 12)$$, 'and become conflicts');

-- One proposal reorders choices and swaps the texts of two.
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT fork_namespace, fork AS id FROM pg_temp.fork_soup() \gset g_
SELECT pg_temp.move(:'g_id', 'r1', 90), pg_temp.move(:'g_id', 'r2', 2), pg_temp.move(:'g_id', 'r1', 3);
SELECT pg_temp.write(:'g_id', 'b left', 'b'), pg_temp.write(:'g_id', 'b right', 'b left'), pg_temp.write(:'g_id', 'b', 'b right');
SELECT id AS proposal FROM submit_recipes(:'g_fork_namespace', :'g_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset g_
SELECT pg_temp.act(:'reader');
SELECT results_eq(format('SELECT row_key[2]::uuid, column_name FROM accept_recipes(%L, %L) ORDER BY 1', :'g_fork_namespace', :'g_proposal'),
  $$VALUES (pg_temp.choice_id(24), 'choice'), (pg_temp.choice_id(25), 'choice')$$, 'only the swapped texts diverge');
SELECT results_eq(format('SELECT * FROM pg_temp.ranks(%L, %L)', :'soup', 'r'), $$VALUES ('r1', 2), ('r2', 3), ('r3', 1)$$, 'and nothing is written');
RESET ROLE;

-- A proposal gives the step a row follows to another row, and the next one leaves both rows following none.
CREATE FUNCTION pg_temp.followed(root UUID) RETURNS TABLE (step UUID, used UUID) LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT step_id, used_step_id FROM recipe_step_recipes WHERE recipe_id = root ORDER BY step_id
$$;
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT fork_namespace, fork AS id FROM pg_temp.fork_soup() \gset h_
UPDATE recipe_step_recipes SET used_step_namespace_id = NULL, used_step_id = NULL WHERE recipe_id = :'h_id' AND step_id = :'season';
INSERT INTO recipe_step_recipes (recipe_namespace_id, recipe_id, step_namespace_id, step_id, used_recipe_namespace_id, used_recipe_id, root_kind,
  organization_namespace_id, organization_id, used_step_namespace_id, used_step_id)
VALUES (:'h_fork_namespace', :'h_id', :'namespace', :'boil', :'namespace', :'bread_revision', 'fork', :'namespace', :'organization', :'namespace', :'boil');
SELECT id AS proposal FROM submit_recipes(:'h_fork_namespace', :'h_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset h_
SELECT pg_temp.act(:'reader');
SELECT is_empty(format('SELECT * FROM accept_recipes(%L, %L)', :'h_fork_namespace', :'h_proposal'), 'a proposal giving a followed step to another row is accepted');
RESET ROLE;
SELECT results_eq(format('SELECT * FROM pg_temp.followed(%L)', :'soup'), format('VALUES (%1$L::uuid, %1$L::uuid), (%2$L, NULL)', :'boil', :'season'),
  'and the live recipe follows it from there');
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT fork_namespace, fork AS id FROM pg_temp.fork_soup() \gset i_
UPDATE recipe_step_recipes SET used_step_namespace_id = NULL, used_step_id = NULL WHERE recipe_id = :'i_id' AND step_id = :'boil';
SELECT id AS proposal FROM submit_recipes(:'i_fork_namespace', :'i_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset i_
SELECT pg_temp.act(:'reader');
SELECT is_empty(format('SELECT * FROM accept_recipes(%L, %L)', :'i_fork_namespace', :'i_proposal'), 'a second row following none is accepted');
RESET ROLE;
SELECT results_eq(format('SELECT * FROM pg_temp.followed(%L)', :'soup'), format('VALUES (%L::uuid, NULL::uuid), (%L, NULL)', :'boil', :'season'),
  'and stands beside the first');

SELECT * FROM finish();
ROLLBACK;
