\ir ../../fixture.sql
\set admin '10000000-0000-7000-8000-000000000001'
\set author '10000000-0000-7000-8000-000000000002'
\set reader '10000000-0000-7000-8000-000000000003'
\set stranger '10000000-0000-7000-8000-000000000004'
\set organization '20000000-0000-7000-8000-000000000001'
\set project '40000000-0000-7000-8000-000000000001'
\set soup '50000000-0000-7000-8000-000000000001'
\set bread '50000000-0000-7000-8000-000000000002'
\set fork '60000000-0000-7000-8000-000000000001'
\set savepoint '61000000-0000-7000-8000-000000000001'
\set submission '62000000-0000-7000-8000-000000000001'
\set proposal '63000000-0000-7000-8000-000000000001'
\set bread_revision '64000000-0000-7000-8000-000000000001'
\set kitchen '70000000-0000-7000-8000-000000000001'
\set salt 'a0000000-0000-7000-8000-000000000001'
\set fine 'a1000000-0000-7000-8000-000000000001'
\set coarse 'a1000000-0000-7000-8000-000000000002'
\set boil 'b0000000-0000-7000-8000-000000000001'
\set season 'b0000000-0000-7000-8000-000000000002'
SELECT pg_temp.provision(:'admin', :'author', :'reader', :'stranger');
SELECT pg_temp.namespace_of(:'admin') AS namespace, pg_temp.namespace_of(:'author') AS author_namespace \gset
SELECT pg_temp.act(:'admin');
SELECT pg_temp.found_organization(:'namespace', :'organization');
SELECT pg_temp.add_member(:'namespace', :'organization', :'author');
SELECT pg_temp.add_member(:'namespace', :'organization', :'reader');
SELECT pg_temp.add_member(:'namespace', :'organization', :'stranger');
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
VALUES
  (:'namespace', :'project', 'project', :'namespace', :'organization', :'namespace', :'organization', 'organization', NULL),
  (:'namespace', :'soup', 'ownable', :'namespace', :'organization', :'namespace', :'project', 'project', :'admin'),
  (:'namespace', :'bread', 'ownable', :'namespace', :'organization', :'namespace', :'project', 'project', :'admin'),
  (:'namespace', :'kitchen', 'ownable', :'namespace', :'organization', :'namespace', :'project', 'project', :'admin'),
  (:'namespace', :'bread_revision', 'revision', :'namespace', :'organization', :'namespace', :'bread', 'ownable', NULL),
  (:'namespace', :'fork', 'fork', :'namespace', :'organization', :'namespace', :'soup', 'ownable', :'author'),
  (:'namespace', :'savepoint', 'savepoint', :'namespace', :'organization', :'namespace', :'fork', 'fork', NULL),
  (:'namespace', :'submission', 'submission', :'namespace', :'organization', :'namespace', :'fork', 'fork', NULL),
  (:'namespace', :'proposal', 'proposal', :'namespace', :'organization', :'namespace', :'submission', 'submission', NULL);
INSERT INTO savepoints (namespace_id, id, fork_namespace_id, fork_id, number) VALUES (:'namespace', :'savepoint', :'namespace', :'fork', 1);
INSERT INTO proposals (namespace_id, id, submission_namespace_id, submission_id, fork_namespace_id, fork_id, number, savepoint_namespace_id, savepoint_id)
VALUES (:'namespace', :'proposal', :'namespace', :'submission', :'namespace', :'fork', 1, :'namespace', :'savepoint');
INSERT INTO revisions (namespace_id, id, root_namespace_id, root_id, number)
VALUES (:'namespace', :'bread_revision', :'namespace', :'bread', 1);
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
VALUES (:'namespace', :'soup', 'ownable', :'namespace', :'organization', :'author', 'reader'),
  (:'namespace', :'soup', 'ownable', :'namespace', :'organization', :'reader', 'reader');
INSERT INTO kitchens (namespace_id, id, organization_namespace_id, organization_id, name)
VALUES (:'namespace', :'kitchen', :'namespace', :'organization', 'canteen');

-- The admin writes both live recipes through the generated policies.
SET ROLE authenticated;
INSERT INTO recipes (namespace_id, id, organization_namespace_id, organization_id, live_namespace_id, live_id, project_namespace_id, project_id, name, weight)
VALUES (:'namespace', :'soup', :'namespace', :'organization', :'namespace', :'soup', :'namespace', :'project', 'soup', 2.5),
  (:'namespace', :'bread', :'namespace', :'organization', :'namespace', :'bread', :'namespace', :'project', 'bread', 1);
INSERT INTO baking_recipes (namespace_id, id, organization_namespace_id, organization_id, oven_temperature)
VALUES (:'namespace', :'soup', :'namespace', :'organization', 180), (:'namespace', :'bread', :'namespace', :'organization', 230);
INSERT INTO parameters (owner_namespace_id, owner_id, namespace_id, id, organization_namespace_id, organization_id, unit)
VALUES (:'namespace', :'soup', :'namespace', :'salt', :'namespace', :'organization', 'gram');
INSERT INTO parameter_choices (owner_namespace_id, owner_id, namespace_id, id, parameter_namespace_id, parameter_id,
  organization_namespace_id, organization_id, choice)
VALUES (:'namespace', :'soup', :'namespace', :'fine', :'namespace', :'salt', :'namespace', :'organization', 'fine'),
  (:'namespace', :'soup', :'namespace', :'coarse', :'namespace', :'salt', :'namespace', :'organization', 'coarse');
INSERT INTO recipe_parameters (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id, label)
VALUES (:'namespace', :'soup', :'namespace', :'salt', :'namespace', :'organization', 'salt');
INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id, instruction, duration,
  kitchen_namespace_id, kitchen_id)
VALUES (:'namespace', :'soup', :'namespace', :'boil', :'namespace', :'organization', 'boil', 20, :'namespace', :'kitchen'),
  (:'namespace', :'soup', :'namespace', :'season', :'namespace', :'organization', 'season', NULL, NULL, NULL),
  (:'namespace', :'bread', :'namespace', :'boil', :'namespace', :'organization', 'bake', 40, NULL, NULL);
INSERT INTO recipe_step_orders (recipe_namespace_id, recipe_id, earlier_step_namespace_id, earlier_step_id, later_step_namespace_id, later_step_id,
  organization_namespace_id, organization_id)
VALUES (:'namespace', :'soup', :'namespace', :'boil', :'namespace', :'season', :'namespace', :'organization');
SET ROLE authz_freezer;
SELECT copy_recipes(:'namespace', :'bread', :'namespace', :'bread_revision', 'revision', FALSE);
SET ROLE authenticated;
INSERT INTO recipe_step_recipes (recipe_namespace_id, recipe_id, step_namespace_id, step_id, used_recipe_namespace_id, used_recipe_id,
  used_step_namespace_id, used_step_id, organization_namespace_id, organization_id, factor)
VALUES (:'namespace', :'soup', :'namespace', :'season', :'namespace', :'bread_revision', :'namespace', :'boil', :'namespace', :'organization', 3);
SET ROLE authz_freezer;
SELECT copy_recipes(:'namespace', :'soup', :'namespace', :'fork', 'fork', FALSE);
SELECT copy_recipes(:'namespace', :'fork', :'namespace', :'savepoint', 'savepoint', FALSE);
SELECT copy_recipes(:'namespace', :'fork', :'namespace', :'proposal', 'proposal', FALSE);
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;

CREATE FUNCTION pg_temp.affected_rows(statement TEXT) RETURNS BIGINT LANGUAGE plpgsql AS $$
DECLARE
  affected_count BIGINT;
BEGIN
  EXECUTE statement;
  GET DIAGNOSTICS affected_count = ROW_COUNT;
  RETURN affected_count;
END
$$;
GRANT EXECUTE ON FUNCTION pg_temp.affected_rows(TEXT) TO authenticated, bot_installation;
-- The root every visible row of each table belongs to.
CREATE TEMP VIEW visible_roots WITH (security_invoker = true) AS
SELECT 'recipes' AS table_name, id AS root_id FROM recipes
UNION SELECT 'baking_recipes', id FROM baking_recipes
UNION SELECT 'parameters', owner_id FROM parameters
UNION SELECT 'parameter_choices', owner_id FROM parameter_choices
UNION SELECT 'recipe_parameters', recipe_id FROM recipe_parameters
UNION SELECT 'recipe_steps', recipe_id FROM recipe_steps
UNION SELECT 'recipe_step_orders', recipe_id FROM recipe_step_orders
UNION SELECT 'recipe_step_recipes', recipe_id FROM recipe_step_recipes;
GRANT SELECT ON visible_roots TO authenticated, bot_installation;
-- One table and root for each table holding rows of a soup, and for the tables bread fills.
CREATE FUNCTION pg_temp.soup_tables(VARIADIC roots UUID[]) RETURNS TABLE (table_name TEXT, root_id UUID) LANGUAGE sql AS $$
  SELECT named.table_name, root.id FROM unnest(roots) root (id) CROSS JOIN (VALUES ('recipes'), ('baking_recipes'), ('parameters'),
    ('parameter_choices'), ('recipe_parameters'), ('recipe_steps'), ('recipe_step_orders'), ('recipe_step_recipes')) named (table_name)
$$;
CREATE FUNCTION pg_temp.bread_tables(VARIADIC roots UUID[]) RETURNS TABLE (table_name TEXT, root_id UUID) LANGUAGE sql AS $$
  SELECT named.table_name, root.id FROM unnest(roots) root (id)
  CROSS JOIN (VALUES ('recipes'), ('baking_recipes'), ('recipe_steps')) named (table_name)
$$;
GRANT EXECUTE ON FUNCTION pg_temp.soup_tables(UUID[]), pg_temp.bread_tables(UUID[]) TO authenticated, bot_installation;
