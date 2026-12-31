\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir setup/recipes.sql
SELECT plan(8);

UPDATE resources SET archived_at = now() WHERE id = :'fork';
SELECT is_empty(format($query$SELECT 1 FROM audit_events WHERE resource_id = %L AND table_name <> 'resources' AND operation = 'UPDATE'$query$, :'fork'),
  'archive propagation is no change of a row');
UPDATE resources SET archived_at = NULL WHERE id = :'fork';
UPDATE recipe_steps SET instruction = instruction WHERE recipe_id = :'fork';
SELECT is_empty(format($query$SELECT 1 FROM audit_events WHERE resource_id = %L AND table_name <> 'resources' AND operation = 'UPDATE'$query$, :'fork'),
  'an update that changes no value is not recorded');
UPDATE recipe_steps SET instruction = 'simmer' WHERE recipe_id = :'fork' AND id = :'boil';
UPDATE baking_recipes SET oven_temperature = 90 WHERE id = :'fork';
SELECT results_eq(format($query$SELECT table_name::TEXT, resource_kind::TEXT, old_row ->> 'instruction', new_row ->> 'instruction', new_row ->> 'oven_temperature'
  FROM audit_events WHERE resource_id = %L AND table_name <> 'resources' AND operation = 'UPDATE' ORDER BY table_name$query$, :'fork'),
  $$VALUES ('baking_recipes', 'fork', NULL, NULL, '90'), ('recipe_steps', 'fork', 'boil', 'simmer', NULL)$$,
  'a change of an owned or typed row is recorded on its root with the root''s kind');
SELECT results_eq(format($query$SELECT table_name::TEXT, resource_kind::TEXT, count(*) FROM audit_events
  WHERE resource_id = %L AND table_name NOT IN ('resources', 'user_grants') AND operation = 'INSERT' GROUP BY 1, 2 ORDER BY table_name COLLATE "C"$query$, :'fork'),
  $$VALUES ('baking_recipes', 'fork', 1::bigint), ('parameter_choices', 'fork', 2), ('parameters', 'fork', 1), ('recipe_parameters', 'fork', 1), ('recipe_step_orders', 'fork', 1),
    ('recipe_step_recipes', 'fork', 1), ('recipe_steps', 'fork', 2), ('recipes', 'fork', 1)$$,
  'the rows of a copy are recorded once each');

CREATE FUNCTION pg_temp.deletions(root UUID) RETURNS TABLE (table_name TEXT, resource_kind TEXT, recorded BIGINT) LANGUAGE sql AS $$
  SELECT table_name::TEXT, resource_kind::TEXT, count(*) FROM audit_events
  WHERE resource_id = root AND table_name NOT IN ('resources', 'user_grants') AND operation = 'DELETE' GROUP BY 1, 2 ORDER BY table_name COLLATE "C"
$$;
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT is(pg_temp.affected_rows(format('DELETE FROM resources WHERE id = %L', :'fork')), 1::bigint, 'a fork''s creator deletes it');
RESET ROLE;
SELECT results_eq(format('SELECT * FROM pg_temp.deletions(%L)', :'fork'),
  $$VALUES ('baking_recipes', 'fork', 1::bigint), ('parameter_choices', 'fork', 2), ('parameters', 'fork', 1), ('recipe_parameters', 'fork', 1), ('recipe_step_orders', 'fork', 1),
    ('recipe_step_recipes', 'fork', 1), ('recipe_steps', 'fork', 2), ('recipes', 'fork', 1)$$,
  'every row a deleted fork takes is recorded once, its typed row while the root still names its kind');
SELECT results_eq(format('SELECT * FROM pg_temp.deletions(%L) WHERE table_name = %L', :'proposal', 'baking_recipes'),
  $$VALUES ('baking_recipes', 'proposal', 1::bigint)$$, 'a copy deleted with its fork is recorded under its own kind');

-- The typed row's own key onto its resource cascades before the root's once the root's is the younger.
ALTER TABLE recipes DROP CONSTRAINT recipes_organization_namespace_id_organization_id_namespac_fkey,
  ADD FOREIGN KEY (organization_namespace_id, organization_id, namespace_id, id, kind, archived)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind, archived) ON UPDATE CASCADE ON DELETE CASCADE;
DELETE FROM resources WHERE id = :'soup';
SELECT results_eq(format('SELECT * FROM pg_temp.deletions(%L) WHERE table_name IN (%L, %L)', :'soup', 'baking_recipes', 'recipes'),
  $$VALUES ('baking_recipes', 'ownable', 1::bigint), ('recipes', 'ownable', 1)$$, 'a typed row deleted before its root is recorded once');

SELECT * FROM finish();
ROLLBACK;
