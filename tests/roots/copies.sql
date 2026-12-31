\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir setup/recipes.sql
SELECT plan(8);

-- The rows of a root in every table, without the columns a copy is written under.
CREATE FUNCTION pg_temp.content(root UUID) RETURNS TABLE (table_name TEXT, content JSONB) LANGUAGE sql AS $$
  SELECT 'recipes', to_jsonb(held) - '{id,kind}'::TEXT[] FROM recipes held WHERE id = root
  UNION ALL SELECT 'baking_recipes', to_jsonb(held) - 'id' FROM baking_recipes held WHERE id = root
  UNION ALL SELECT 'parameters', to_jsonb(held) - '{owner_id,owner_kind}'::TEXT[] FROM parameters held WHERE owner_id = root
  UNION ALL SELECT 'parameter_choices', to_jsonb(held) - '{owner_id,owner_kind}'::TEXT[] FROM parameter_choices held WHERE owner_id = root
  UNION ALL SELECT 'recipe_parameters', to_jsonb(held) - '{recipe_id,root_kind}'::TEXT[] FROM recipe_parameters held WHERE recipe_id = root
  UNION ALL SELECT 'recipe_steps', to_jsonb(held) - '{recipe_id,root_kind}'::TEXT[] FROM recipe_steps held WHERE recipe_id = root
  UNION ALL SELECT 'recipe_step_orders', to_jsonb(held) - '{recipe_id,root_kind}'::TEXT[] FROM recipe_step_orders held WHERE recipe_id = root
  UNION ALL SELECT 'recipe_step_recipes', to_jsonb(held) - '{recipe_id,root_kind}'::TEXT[] FROM recipe_step_recipes held WHERE recipe_id = root
$$;
SELECT bag_eq(format('SELECT * FROM pg_temp.content(%L)', :'fork'), format('SELECT * FROM pg_temp.content(%L)', :'soup'),
  'a copy holds every row and value of its source');
SELECT results_eq(format($query$SELECT kind::TEXT, live_id FROM recipes WHERE id IN (%L, %L, %L) ORDER BY id$query$, :'fork', :'savepoint', :'proposal'),
  format($expected$VALUES ('fork', %1$L::uuid), ('savepoint', %1$L), ('proposal', %1$L)$expected$, :'soup'),
  'a copy of a copy names the live row');

-- A change between the writes of two tables, which a copy of one snapshot never shows.
\set later_fork '60000000-0000-7000-8000-000000000004'
CREATE FUNCTION pg_temp.change_source() RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  UPDATE public.recipe_step_recipes SET factor = factor + 1 WHERE root_kind = 'ownable';
  RETURN NEW;
END
$$;
CREATE TRIGGER change_source BEFORE INSERT ON recipe_steps FOR EACH ROW EXECUTE FUNCTION pg_temp.change_source();
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
VALUES (:'namespace', :'later_fork', 'fork', :'namespace', :'organization', :'namespace', :'soup', 'ownable', :'author');
SET ROLE authz_freezer;
SELECT copy_recipes(:'namespace', :'soup', :'namespace', :'later_fork', 'fork', FALSE);
RESET ROLE;
DROP TRIGGER change_source ON recipe_steps;
SELECT bag_eq(format('SELECT * FROM pg_temp.content(%L)', :'later_fork'), format('SELECT * FROM pg_temp.content(%L)', :'savepoint'),
  'a copy reads every table of its source at one moment');

-- Freeze check.
\set empty '50000000-0000-7000-8000-000000000005'
\set empty_fork '60000000-0000-7000-8000-000000000005'
\set empty_revision '64000000-0000-7000-8000-000000000005'
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
VALUES (:'namespace', :'empty', 'ownable', :'namespace', :'organization', :'namespace', :'project', 'project', :'admin'),
  (:'namespace', :'empty_fork', 'fork', :'namespace', :'organization', :'namespace', :'empty', 'ownable', :'author'),
  (:'namespace', :'empty_revision', 'revision', :'namespace', :'organization', :'namespace', :'empty', 'ownable', NULL);
INSERT INTO recipes (namespace_id, id, organization_namespace_id, organization_id, live_namespace_id, live_id, project_namespace_id, project_id, name)
VALUES (:'namespace', :'empty', :'namespace', :'organization', :'namespace', :'empty', :'namespace', :'project', 'nothing');
GRANT USAGE ON SCHEMA test_tools TO authz_freezer;
SET ROLE authz_freezer;
SELECT lives_ok(format('SELECT copy_recipes(%L, %L, %L, %L, %L, FALSE)', :'namespace', :'empty', :'namespace', :'empty_fork', 'fork'),
  'a recipe its check refuses to freeze still forks');
SELECT throws_ok(format('SELECT copy_recipes(%L, %L, %L, %L, %L, FALSE)', :'namespace', :'empty', :'namespace', :'empty_revision', 'revision'),
  '23514', 'recipe ' || :'empty_revision' || ' has no step', 'the freeze check refuses a revision');
RESET ROLE;
SELECT is_empty(format('SELECT 1 FROM recipes WHERE id = %L', :'empty_revision'), 'a refused revision leaves no row');
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT copy_recipes(%L, %L, %L, %L, %L, FALSE)', :'namespace', :'soup', :'namespace', :'empty_revision', 'revision'),
  '42501', 'permission denied for function copy_recipes', 'no client copies a root itself');
RESET ROLE;

-- Archive state.
UPDATE resources SET archived_at = now() WHERE id = :'fork';
\set archived_savepoint '61000000-0000-7000-8000-000000000002'
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind)
VALUES (:'namespace', :'archived_savepoint', 'savepoint', :'namespace', :'organization', :'namespace', :'fork', 'fork');
SET ROLE authz_freezer;
SELECT copy_recipes(:'namespace', :'soup', :'namespace', :'archived_savepoint', 'savepoint', TRUE);
RESET ROLE;
SELECT results_eq(format($query$SELECT recipe.id, recipe.archived, baking.archived, bool_and(step.archived)
  FROM recipes recipe JOIN baking_recipes baking USING (namespace_id, id) JOIN recipe_steps step ON step.recipe_id = recipe.id
  WHERE recipe.id IN (%L, %L, %L) GROUP BY 1, 2, 3 ORDER BY 1$query$, :'soup', :'fork', :'archived_savepoint'),
  format('VALUES (%L::uuid, FALSE, FALSE, FALSE), (%L, TRUE, TRUE, TRUE), (%L, TRUE, TRUE, TRUE)', :'soup', :'fork', :'archived_savepoint'),
  'a copy takes the archive state it is given in every table');

SELECT * FROM finish();
ROLLBACK;
