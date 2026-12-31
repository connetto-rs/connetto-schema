\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir setup/recipes.sql
SELECT plan(31);
-- The soup uses the first revision of the bread, which matches the live bread, and has no revision itself.
CREATE FUNCTION pg_temp.revisions_of(root UUID) RETURNS BIGINT LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT count(*) FROM revisions WHERE root_id = root
$$;
CREATE FUNCTION pg_temp.newest(root UUID) RETURNS UUID LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT id FROM revisions WHERE root_id = root ORDER BY number DESC LIMIT 1
$$;
CREATE FUNCTION pg_temp.used(root UUID) RETURNS UUID[] LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT array_agg(used_recipe_id ORDER BY used_recipe_id) FROM recipe_step_recipes WHERE recipe_id = root
$$;
CREATE FUNCTION pg_temp.planned(root UUID) RETURNS UUID[] LANGUAGE sql AS $$
  SELECT coalesce(array_agg(id ORDER BY place), '{}') FROM public.connetto_publication('recipes', (SELECT namespace_id FROM public.resources WHERE id = root), root)
    WITH ORDINALITY planned (root_table, namespace_id, id, place)
$$;
GRANT EXECUTE ON FUNCTION pg_temp.revisions_of(UUID), pg_temp.newest(UUID), pg_temp.used(UUID), pg_temp.planned(UUID) TO authenticated;

SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT is(pg_temp.planned(:'soup'), ARRAY[:'soup']::uuid[], 'an unchanged used recipe is not frozen');
SELECT id AS first FROM connetto_publish('recipes', :'namespace', :'soup') \gset
SELECT is(pg_temp.newest(:'soup'), :'first'::uuid, 'a publication answers the new revision');
SELECT results_eq(format('SELECT kind::TEXT, name::TEXT, live_id FROM recipes WHERE id = %L', :'first'), format('VALUES (%L, %L, %L::uuid)', 'revision', 'soup', :'soup'),
  'a revision holds the live row');
SELECT is(pg_temp.planned(:'soup'), '{}'::uuid[], 'a published recipe has nothing to publish');
SELECT is((SELECT id FROM connetto_publish('recipes', :'namespace', :'soup')), :'first'::uuid, 'publishing an unchanged recipe answers its newest revision');
SELECT is(pg_temp.revisions_of(:'soup'), 1::bigint, 'and freezes nothing');

-- A changed used recipe freezes first.
UPDATE recipes SET name = 'rye' WHERE id = :'bread';
SELECT is(pg_temp.planned(:'soup'), ARRAY[:'bread', :'soup']::uuid[], 'a changed used recipe is frozen before the recipe using it');
SELECT id AS second FROM connetto_publish('recipes', :'namespace', :'soup') \gset
SELECT is(pg_temp.revisions_of(:'bread'), 2::bigint, 'the used recipe is published');
SELECT is(pg_temp.used(:'soup'), ARRAY[pg_temp.newest(:'bread')], 'the live row names its new revision');
SELECT is(pg_temp.used(:'second'), pg_temp.used(:'soup'), 'and so does the published copy');
SELECT is((SELECT factor FROM recipe_step_recipes WHERE recipe_id = :'soup'), 3, 'a moved reference keeps its other columns');
RESET ROLE;
SELECT is((SELECT count(*) FROM audit_events WHERE table_name = 'recipe_step_recipes' AND resource_id = :'soup' AND operation = 'DELETE' AND actor_id = :'admin'), 1::bigint,
  'the reference is moved as the publisher');
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;

-- A reference to an older revision.
UPDATE recipe_steps SET duration = 45 WHERE recipe_id = :'bread';
SELECT is(pg_temp.planned(:'soup'), ARRAY[:'bread', :'soup']::uuid[], 'a change below the root counts');
SELECT lives_ok(format('SELECT connetto_publish(%L, %L, %L)', 'recipes', :'namespace', :'bread'), 'a used recipe is published alone');
SELECT is(pg_temp.planned(:'soup'), ARRAY[:'soup']::uuid[], 'a recipe naming an older revision is changed');
SELECT lives_ok(format('SELECT connetto_publish(%L, %L, %L)', 'recipes', :'namespace', :'soup'), 'and is published');
SELECT is(pg_temp.used(:'soup'), ARRAY[pg_temp.newest(:'bread')], 'its reference moves to the newest revision');

-- A reference to a step the used recipe dropped.
SAVEPOINT dropped;
UPDATE recipe_step_recipes SET used_step_namespace_id = :'namespace', used_step_id = :'boil' WHERE recipe_id = :'soup';
INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id, instruction)
VALUES (:'namespace', :'bread', :'namespace', :'season', :'namespace', :'organization', 'knead');
DELETE FROM recipe_steps WHERE recipe_id = :'bread' AND id = :'boil';
SELECT pg_temp.revisions_of(:'bread') AS breads \gset
SELECT throws_like(format('SELECT connetto_publish(%L, %L, %L)', 'recipes', :'namespace', :'soup'), 'row %' || :'season' || '% of recipe_step_recipes names row %' || :'boil' || '% of recipe_steps%',
  'a reference to a row the newest revision lost refuses the publication and names both rows');
SELECT is(pg_temp.revisions_of(:'bread'), :breads::bigint, 'and the used recipe stays unpublished');
ROLLBACK TO SAVEPOINT dropped;

-- Two rows of one step naming two revisions.
INSERT INTO recipe_step_recipes (recipe_namespace_id, recipe_id, step_namespace_id, step_id, used_recipe_namespace_id, used_recipe_id, organization_namespace_id, organization_id)
VALUES (:'namespace', :'soup', :'namespace', :'season', :'namespace', :'bread_revision', :'namespace', :'organization');
SELECT throws_like(format('SELECT connetto_publish(%L, %L, %L)', 'recipes', :'namespace', :'soup'), '%' || :'season' || '%', 'two rows moving onto one key refuse the publication and name the step');
DELETE FROM recipe_step_recipes WHERE recipe_id = :'soup' AND used_recipe_id = :'bread_revision';

-- A failed freeze check of a used recipe.
DELETE FROM recipe_steps WHERE recipe_id = :'bread';
UPDATE recipes SET name = 'stew' WHERE id = :'soup';
SELECT pg_temp.revisions_of(:'soup') AS soups, pg_temp.revisions_of(:'bread') AS breads \gset
SELECT throws_ok(format('SELECT connetto_publish(%L, %L, %L)', 'recipes', :'namespace', :'soup'), NULL, NULL, 'a used recipe failing its freeze check refuses the publication');
SELECT is(ARRAY[pg_temp.revisions_of(:'soup'), pg_temp.revisions_of(:'bread')], ARRAY[:soups, :breads]::bigint[], 'a refused publication freezes nothing');
INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id, instruction)
VALUES (:'namespace', :'bread', :'namespace', :'boil', :'namespace', :'organization', 'bake');
RESET ROLE;

-- A publisher who only reads the used recipe, and one who does not read it.
UPDATE user_grants SET role = 'writer' WHERE resource_id = :'soup' AND user_id IN (:'author', :'reader');
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
VALUES (:'namespace', :'bread', 'ownable', :'namespace', :'organization', :'author', 'reader');
SELECT pg_temp.act(:'stranger');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT * FROM connetto_publication(%L, %L, %L)', 'recipes', :'namespace', :'soup'), 'P0002', NULL, 'a hidden recipe has no publication');
RESET ROLE;
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT connetto_publish(%L, %L, %L)', 'recipes', :'namespace', :'soup'), '42501', NULL, 'a changed used recipe the publisher only reads refuses the publication');
RESET ROLE;
SELECT pg_temp.used(:'soup') AS kept \gset
SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT is(pg_temp.planned(:'soup'), ARRAY[:'soup']::uuid[], 'a hidden used recipe is not told changed');
SELECT lives_ok(format('SELECT connetto_publish(%L, %L, %L)', 'recipes', :'namespace', :'soup'), 'a hidden used recipe does not stop the publication');
RESET ROLE;
SELECT is(pg_temp.used(:'soup'), :'kept'::uuid[], 'and its reference stays');

-- An archived used recipe.
UPDATE resources SET archived_at = now() WHERE id = :'bread';
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
UPDATE recipes SET name = 'chowder' WHERE id = :'soup';
SELECT is(pg_temp.planned(:'soup'), ARRAY[:'soup']::uuid[], 'an archived used recipe is not followed');
SELECT lives_ok(format('SELECT connetto_publish(%L, %L, %L)', 'recipes', :'namespace', :'soup'), 'an archived used recipe does not stop the publication');
SELECT throws_ok(format('SELECT connetto_publish(%L, %L, %L)', 'recipes', :'namespace', :'bread'), '55000', NULL, 'an archived recipe is not published');
RESET ROLE;
UPDATE resources SET archived_at = NULL WHERE id = :'bread';

-- Two live recipes naming a revision of each other.
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
INSERT INTO recipe_step_recipes (recipe_namespace_id, recipe_id, step_namespace_id, step_id, used_recipe_namespace_id, used_recipe_id, organization_namespace_id, organization_id)
VALUES (:'namespace', :'bread', :'namespace', :'boil', :'namespace', :'first', :'namespace', :'organization');
SELECT throws_like(format('SELECT connetto_publish(%L, %L, %L)', 'recipes', :'namespace', :'soup'), 'references form a cycle among%' || :'bread' || '%', 'a cycle refuses the publication and names its recipes');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
