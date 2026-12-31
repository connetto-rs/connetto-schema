\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir setup/recipes.sql
SELECT plan(14);
\set flakes 'a1000000-0000-7000-8000-000000000011'
\set smoked 'a1000000-0000-7000-8000-000000000012'

CREATE FUNCTION pg_temp.choices(root UUID) RETURNS SETOF TEXT LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT choice FROM parameter_choices WHERE owner_id = root
$$;
CREATE FUNCTION pg_temp.fork_soup(OUT fork_namespace UUID, OUT fork UUID) LANGUAGE sql AS $$ SELECT * FROM public.fork_recipes(
  (SELECT namespace_id FROM public.recipes WHERE id = '50000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 9) $$;
GRANT EXECUTE ON FUNCTION pg_temp.choices(UUID), pg_temp.fork_soup() TO authenticated;
UPDATE user_grants SET role = 'writer' WHERE resource_id = :'soup' AND user_id = :'reader';

-- Writes of frozen copies.
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT is(pg_temp.affected_rows(format('UPDATE parameter_choices SET choice = %L WHERE owner_id = %L', 'ground', :'proposal')), 0::bigint,
  'a proposal''s creator edits none of its choices');
SELECT throws_ok(format($statement$INSERT INTO parameter_choices (owner_namespace_id, owner_id, namespace_id, id, owner_kind, parameter_namespace_id, parameter_id,
  organization_namespace_id, organization_id, choice) VALUES (%L, %L, %L, %L, 'proposal', %L, %L, %L, %L, 'ground')$statement$,
  :'namespace', :'proposal', :'author_namespace', :'flakes', :'namespace', :'salt', :'namespace', :'organization'), '42501', NULL, 'nor adds one to it');

-- A proposal that changes, adds and deletes choices beside another live change.
SELECT fork_namespace, fork AS fork_id FROM pg_temp.fork_soup() \gset a_
SELECT set_eq(format('SELECT pg_temp.choices(%L)', :'a_fork_id'), $$VALUES ('fine'), ('coarse')$$, 'a fork holds the choices of its live root');
UPDATE parameter_choices SET choice = 'powder' WHERE owner_id = :'a_fork_id' AND id = :'fine';
DELETE FROM parameter_choices WHERE owner_id = :'a_fork_id' AND id = :'coarse';
INSERT INTO parameter_choices (owner_namespace_id, owner_id, namespace_id, id, owner_kind, parameter_namespace_id, parameter_id,
  organization_namespace_id, organization_id, choice)
VALUES (:'a_fork_namespace', :'a_fork_id', :'author_namespace', :'flakes', 'fork', :'namespace', :'salt', :'namespace', :'organization', 'flakes');
SELECT id AS proposal FROM submit_recipes(:'a_fork_namespace', :'a_fork_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset a_
RESET ROLE;
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
INSERT INTO parameter_choices (owner_namespace_id, owner_id, namespace_id, id, parameter_namespace_id, parameter_id,
  organization_namespace_id, organization_id, choice)
VALUES (:'namespace', :'soup', :'namespace', :'smoked', :'namespace', :'salt', :'namespace', :'organization', 'smoked');
RESET ROLE;
SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT is_empty(format('SELECT * FROM accept_recipes(%L, %L)', :'a_fork_namespace', :'a_proposal'), 'a proposal changing choices is accepted');
RESET ROLE;
SELECT set_eq(format('SELECT pg_temp.choices(%L)', :'soup'), $$VALUES ('powder'), ('flakes'), ('smoked')$$,
  'acceptance takes the choices the proposal changed, added and deleted and keeps the live one');

-- Publication.
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT id AS first FROM connetto_publish('recipes', :'namespace', :'soup') \gset
SELECT is_empty(format('SELECT * FROM connetto_publication(%L, %L, %L)', 'recipes', :'namespace', :'soup'), 'a published recipe has nothing to publish');
UPDATE parameter_choices SET choice = 'dust' WHERE owner_id = :'soup' AND id = :'fine';
SELECT results_eq(format('SELECT id FROM connetto_publication(%L, %L, %L)', 'recipes', :'namespace', :'soup'), format('VALUES (%L::uuid)', :'soup'),
  'a changed choice alone changes its recipe');
RESET ROLE;
SELECT set_eq(format('SELECT pg_temp.choices(%L)', :'first'), $$VALUES ('powder'), ('flakes'), ('smoked')$$, 'a revision keeps its choices');

-- A choice both changed, and one added under a parameter the live row lost.
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT fork_namespace, fork AS fork_id FROM pg_temp.fork_soup() \gset b_
UPDATE parameter_choices SET choice = 'crushed' WHERE owner_id = :'b_fork_id' AND id = :'fine';
SELECT id AS proposal FROM submit_recipes(:'b_fork_namespace', :'b_fork_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset b_
RESET ROLE;
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
UPDATE parameter_choices SET choice = 'grains' WHERE owner_id = :'soup' AND id = :'fine';
RESET ROLE;
SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT results_eq(format('SELECT * FROM accept_recipes(%L, %L)', :'b_fork_namespace', :'b_proposal'),
  format('VALUES (%L, ARRAY[%L, %L], %L)', 'parameter_choices', :'namespace', :'fine', 'choice'), 'acceptance answers a choice both changed');
RESET ROLE;
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT lives_ok(format('SELECT refresh_recipes(%L, %L)', :'b_fork_namespace', :'b_fork_id'), 'a fork with a diverging choice is refreshed');
SELECT results_eq(format('SELECT id, base_choice, live_choice, fork_choice FROM parameter_choices_conflicts WHERE owner_id = %L', :'b_fork_id'),
  format('VALUES (%L::uuid, %L, %L, %L)', :'fine', 'dust', 'grains', 'crushed'), 'a choice both changed becomes a conflict its fork''s creator reads');
DELETE FROM parameter_choices_conflicts WHERE owner_id = :'b_fork_id';
INSERT INTO parameter_choices (owner_namespace_id, owner_id, namespace_id, id, owner_kind, parameter_namespace_id, parameter_id,
  organization_namespace_id, organization_id, choice)
VALUES (:'b_fork_namespace', :'b_fork_id', :'author_namespace', 'a1000000-0000-7000-8000-000000000013', 'fork', :'namespace', :'salt', :'namespace', :'organization', 'pearls');
SELECT id AS resubmitted FROM submit_recipes(:'b_fork_namespace', :'b_fork_id', '{}', '{}', '{}') \gset b_
RESET ROLE;
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
DELETE FROM parameters WHERE owner_id = :'soup' AND id = :'salt';
RESET ROLE;
SELECT is_empty(format('SELECT pg_temp.choices(%L)', :'soup'), 'a deleted parameter takes its choices');
SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT ok(EXISTS (SELECT 1 FROM accept_recipes(:'b_fork_namespace', :'b_resubmitted') WHERE table_name = 'parameters' AND column_name IS NULL),
  'acceptance answers a parameter the live row lost under a new choice');
RESET ROLE;
SELECT is_empty(format('SELECT pg_temp.choices(%L)', :'soup'), 'a refused acceptance writes no choice');

SELECT * FROM finish();
ROLLBACK;
