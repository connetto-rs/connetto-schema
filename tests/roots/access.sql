\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir setup/recipes.sql
SELECT plan(45);

-- Reads.
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT set_eq('SELECT * FROM visible_roots',
  format('SELECT * FROM pg_temp.soup_tables(%L) UNION ALL SELECT * FROM pg_temp.bread_tables(%L, %L)', :'soup', :'bread', :'bread_revision'),
  'an organization admin reads the live rows and revisions of every table, never a private fork, its savepoint or its proposal');
SELECT set_eq($query$SELECT 'recipes', id FROM live_recipes UNION ALL SELECT 'baking_recipes', id FROM live_baking_recipes
  UNION ALL SELECT 'parameters', owner_id FROM live_parameters UNION ALL SELECT 'parameter_choices', owner_id FROM live_parameter_choices UNION ALL SELECT 'recipe_parameters', recipe_id FROM live_recipe_parameters
  UNION ALL SELECT 'recipe_steps', recipe_id FROM live_recipe_steps UNION ALL SELECT 'recipe_step_orders', recipe_id FROM live_recipe_step_orders
  UNION ALL SELECT 'recipe_step_recipes', recipe_id FROM live_recipe_step_recipes$query$,
  format('SELECT * FROM pg_temp.soup_tables(%L) UNION ALL SELECT * FROM pg_temp.bread_tables(%L)', :'soup', :'bread'),
  'the live views hold no copy');
RESET ROLE;

SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT set_eq('SELECT * FROM visible_roots',
  format('SELECT * FROM pg_temp.soup_tables(%L, %L, %L, %L) UNION ALL SELECT * FROM pg_temp.bread_tables(%L)',
    :'soup', :'fork', :'savepoint', :'proposal', :'bread_revision'),
  'a fork''s creator reads the live row, its fork and the copies of its fork');
RESET ROLE;

SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT set_eq('SELECT * FROM visible_roots',
  format('SELECT * FROM pg_temp.soup_tables(%L) UNION ALL SELECT * FROM pg_temp.bread_tables(%L)', :'soup', :'bread_revision'),
  'a reader of a recipe reads the revision its step names, never that revision''s live recipe');
RESET ROLE;

SELECT pg_temp.act(:'stranger');
SET ROLE authenticated;
SELECT is_empty('SELECT * FROM visible_roots', 'a member without a grant reads no row');
RESET ROLE;

-- Edits of a fork.
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT is(pg_temp.affected_rows(format('UPDATE recipes SET name = %L WHERE id = %L', 'broth', :'fork')), 1::bigint, 'a fork''s creator edits its root row');
SELECT is(pg_temp.affected_rows(format('UPDATE baking_recipes SET oven_temperature = 200 WHERE id = %L', :'fork')), 1::bigint,
  'a fork''s creator edits its typed row');
SELECT lives_ok(format($statement$INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, root_kind, organization_namespace_id, organization_id, instruction)
  VALUES (%L, %L, %L, 'b0000000-0000-7000-8000-000000000009', 'fork', %L, %L, 'blend')$statement$,
  :'namespace', :'fork', :'author_namespace', :'namespace', :'organization'), 'a step added to a fork is minted in the caller''s namespace');
SELECT throws_ok(format($statement$INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, root_kind, organization_namespace_id, organization_id, instruction)
  VALUES (%L, %L, %L, 'b0000000-0000-7000-8000-000000000008', 'fork', %L, %L, 'blend')$statement$,
  :'namespace', :'fork', :'namespace', :'namespace', :'organization'), '42501', NULL, 'a caller mints no step in another namespace');
SELECT is(pg_temp.affected_rows(format('DELETE FROM recipe_step_orders WHERE recipe_id = %L', :'fork')), 1::bigint, 'a fork''s creator deletes a row of it');
SELECT is(pg_temp.affected_rows(format('UPDATE recipes SET name = %L WHERE id = %L', 'broth', :'soup')), 0::bigint, 'a reader never edits the live row');
SELECT throws_ok(format($statement$INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id, instruction)
  VALUES (%L, %L, %L, 'b0000000-0000-7000-8000-000000000008', %L, %L, 'blend')$statement$,
  :'namespace', :'soup', :'author_namespace', :'namespace', :'organization'), '42501', NULL, 'a reader adds no row to the live recipe');
RESET ROLE;

-- A merge writes back a step the live recipe lost, under the key its proposal holds.
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT is(pg_temp.affected_rows(format('DELETE FROM recipe_steps WHERE recipe_id = %L AND id = %L', :'soup', :'boil')), 1::bigint,
  'an admin deletes a live step');
RESET ROLE;
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
VALUES (:'namespace', :'soup', 'ownable', :'namespace', :'organization', :'stranger', 'writer');
UPDATE user_grants SET role = 'writer' WHERE resource_id = :'soup' AND user_id = :'author';
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT lives_ok(format($statement$INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id, instruction)
  VALUES (%L, %L, %L, %L, %L, %L, 'boil')$statement$, :'namespace', :'soup', :'namespace', :'boil', :'namespace', :'organization'),
  'a writer restores a live step under the key a proposal it reads holds');
SELECT is(pg_temp.affected_rows(format('DELETE FROM recipe_steps WHERE recipe_id = %L AND id = %L', :'soup', :'boil')), 1::bigint, 'a writer deletes the step');
RESET ROLE;
SELECT pg_temp.act(:'stranger');
SET ROLE authenticated;
SELECT throws_ok(format($statement$INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id, instruction)
  VALUES (%L, %L, %L, %L, %L, %L, 'boil')$statement$, :'namespace', :'soup', :'namespace', :'boil', :'namespace', :'organization'),
  '42501', NULL, 'a writer who reads no copy holding the key is refused it');
RESET ROLE;
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
VALUES (:'namespace', :'fork', 'fork', :'namespace', :'organization', :'stranger', 'reader');
SET ROLE authenticated;
SELECT throws_ok(format($statement$INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id, instruction)
  VALUES (%L, %L, %L, 'b0000000-0000-7000-8000-000000000009', %L, %L, 'blend')$statement$,
  :'namespace', :'soup', :'author_namespace', :'namespace', :'organization'), '42501', NULL, 'a key only a fork holds is refused');
RESET ROLE;

-- A refresh writes back a step its fork lost, under the key only the fork's savepoint holds.
DELETE FROM recipe_steps WHERE recipe_id = :'proposal' AND id = :'boil';
DELETE FROM recipe_steps WHERE recipe_id = :'fork' AND id = :'boil';
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT throws_ok(format($statement$INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id, instruction)
  VALUES (%L, %L, %L, %L, %L, %L, 'boil')$statement$, :'namespace', :'soup', :'namespace', :'boil', :'namespace', :'organization'),
  '42501', NULL, 'a key only a savepoint holds is refused to the live recipe');
SELECT lives_ok(format($statement$INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, root_kind, organization_namespace_id, organization_id, instruction)
  VALUES (%L, %L, %L, %L, 'fork', %L, %L, 'boil')$statement$, :'namespace', :'fork', :'namespace', :'boil', :'namespace', :'organization'),
  'a fork''s creator restores a step under the key the fork''s savepoint holds');
RESET ROLE;

-- Root rows.
SELECT pg_temp.act(:'author');
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
VALUES (:'author_namespace', '60000000-0000-7000-8000-000000000002', 'fork', :'namespace', :'organization', :'namespace', :'soup', 'ownable', :'author');
SET ROLE authenticated;
SELECT throws_ok(format($statement$INSERT INTO recipes (namespace_id, id, kind, organization_namespace_id, organization_id, live_namespace_id, live_id, project_namespace_id, project_id, name)
  VALUES (%L, '60000000-0000-7000-8000-000000000002', 'fork', %L, %L, %L, %L, %L, %L, 'soup')$statement$,
  :'author_namespace', :'namespace', :'organization', :'namespace', :'soup', :'namespace', :'project'), '42501', NULL, 'a client writes no fork''s root row');
RESET ROLE;
SELECT pg_temp.act(:'author');
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
VALUES (:'namespace', '50000000-0000-7000-8000-000000000003', 'ownable', :'namespace', :'organization', :'namespace', :'project', 'project', :'author');
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
VALUES (:'namespace', '50000000-0000-7000-8000-000000000003', 'ownable', :'namespace', :'organization', :'author', 'writer')
ON CONFLICT DO NOTHING;
SET ROLE authenticated;
SELECT throws_ok(format($statement$INSERT INTO recipes (namespace_id, id, organization_namespace_id, organization_id, live_namespace_id, live_id, project_namespace_id, project_id, name)
  VALUES (%L, '50000000-0000-7000-8000-000000000003', %L, %L, %L, '50000000-0000-7000-8000-000000000003', %L, %L, 'stew')$statement$,
  :'namespace', :'namespace', :'organization', :'namespace', :'namespace', :'project'), '42501', NULL, 'a client writes no root row in another namespace');
RESET ROLE;

-- Read-carrying references.
UPDATE user_grants SET role = 'admin' WHERE resource_id = :'fork' AND user_id = :'author';
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind)
VALUES (:'namespace', '64000000-0000-7000-8000-000000000002', 'revision', :'namespace', :'organization', :'namespace', :'bread', 'ownable');
INSERT INTO revisions (namespace_id, id, root_namespace_id, root_id, number) VALUES (:'namespace', '64000000-0000-7000-8000-000000000002', :'namespace', :'bread', 2);
SET ROLE authz_freezer;
SELECT copy_recipes(:'namespace', :'bread', :'namespace', '64000000-0000-7000-8000-000000000002', 'revision', FALSE);
SET ROLE authenticated;
SELECT throws_ok(format($statement$INSERT INTO recipe_step_recipes (recipe_namespace_id, recipe_id, step_namespace_id, step_id, used_recipe_namespace_id, used_recipe_id, root_kind, organization_namespace_id, organization_id)
  VALUES (%L, %L, %L, %L, %L, '64000000-0000-7000-8000-000000000002', 'fork', %L, %L)$statement$,
  :'namespace', :'fork', :'namespace', :'season', :'namespace', :'namespace', :'organization'), '42501', NULL,
  'a writer names no revision it cannot read, which its readers would then read');
SELECT lives_ok(format($statement$INSERT INTO recipe_step_recipes (recipe_namespace_id, recipe_id, step_namespace_id, step_id, used_recipe_namespace_id, used_recipe_id, root_kind, organization_namespace_id, organization_id)
  VALUES (%L, %L, %L, %L, %L, %L, 'fork', %L, %L)$statement$,
  :'namespace', :'fork', :'namespace', :'boil', :'namespace', :'bread_revision', :'namespace', :'organization'),
  'a writer names a revision it reads');
RESET ROLE;

-- Conflicts.
INSERT INTO recipes_conflicts (namespace_id, id, organization_namespace_id, organization_id, base_present, live_present, fork_present, base_name, live_name, fork_name)
VALUES (:'namespace', :'fork', :'namespace', :'organization', TRUE, TRUE, TRUE, 'soup', 'stock', 'broth');
INSERT INTO recipe_steps_conflicts (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id,
  base_present, live_present, fork_present, base_instruction, fork_instruction)
VALUES (:'namespace', :'fork', :'namespace', :'boil', :'namespace', :'organization', TRUE, FALSE, TRUE, 'boil', 'simmer');
SELECT throws_ok(format($statement$INSERT INTO recipes_conflicts (namespace_id, id, organization_namespace_id, organization_id, base_present, live_present, fork_present)
  VALUES (%L, %L, %L, %L, TRUE, TRUE, TRUE)$statement$, :'namespace', :'soup', :'namespace', :'organization'), '23503', NULL, 'only a fork holds conflicts');
SELECT throws_ok(format('UPDATE recipes_conflicts SET fork_present = FALSE WHERE id = %L', :'fork'), '23514', NULL, 'an absent side holds no value');
SELECT throws_ok(format('UPDATE recipes_conflicts SET base_name = %L WHERE id = %L', '', :'fork'), '23514', NULL,
  'a side keeps the checks of the column it copies');
SET ROLE authenticated;
SELECT is(pg_temp.affected_rows('SELECT 1 FROM recipes_conflicts'), 1::bigint, 'a fork''s creator reads its conflicts');
SELECT is(pg_temp.affected_rows('DELETE FROM recipes_conflicts'), 1::bigint, 'a fork''s writer resolves a conflict by deleting it');
SELECT throws_ok(format($statement$INSERT INTO recipes_conflicts (namespace_id, id, organization_namespace_id, organization_id, base_present, live_present, fork_present)
  VALUES (%L, %L, %L, %L, TRUE, TRUE, TRUE)$statement$, :'namespace', :'fork', :'namespace', :'organization'), '42501', NULL, 'a client records no conflict');
RESET ROLE;
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
VALUES (:'namespace', :'fork', 'fork', :'namespace', :'organization', :'reader', 'reader');
SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT is(pg_temp.affected_rows('SELECT 1 FROM recipe_steps_conflicts'), 1::bigint, 'a reader of a fork reads its conflicts');
SELECT is(pg_temp.affected_rows('DELETE FROM recipe_steps_conflicts'), 0::bigint, 'a reader of a fork resolves none');
RESET ROLE;
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT is(pg_temp.affected_rows('SELECT 1 FROM recipe_steps_conflicts'), 0::bigint, 'an organization admin reads no conflict of a private fork');
RESET ROLE;

INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
VALUES (:'namespace', :'organization', 'organization', :'namespace', :'organization', :'reader', 'reader');
SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT is(pg_temp.affected_rows(format('UPDATE recipes SET name = %L WHERE id = %L', 'broth', :'bread')), 0::bigint,
  'an organization reader edits no live row');
RESET ROLE;

-- Freeze, under permissive policies an application could add by mistake.
CREATE POLICY open_recipes ON recipes TO authenticated USING (TRUE) WITH CHECK (TRUE);
CREATE POLICY open_baking_recipes ON baking_recipes TO authenticated USING (TRUE) WITH CHECK (TRUE);
CREATE POLICY open_recipe_steps ON recipe_steps TO authenticated USING (TRUE) WITH CHECK (TRUE);
CREATE FUNCTION pg_temp.frozen_updates(root UUID) RETURNS BIGINT LANGUAGE sql AS $$
  SELECT pg_temp.affected_rows(format('UPDATE recipes SET name = %L WHERE id = %L', 'changed', root))
    + pg_temp.affected_rows(format('UPDATE baking_recipes SET oven_temperature = 1 WHERE id = %L', root))
    + pg_temp.affected_rows(format('UPDATE recipe_steps SET instruction = %L WHERE recipe_id = %L', 'changed', root))
    + pg_temp.affected_rows(format('DELETE FROM recipe_steps WHERE recipe_id = %L', root))
$$;
GRANT EXECUTE ON FUNCTION pg_temp.frozen_updates(UUID) TO authenticated;
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT is(pg_temp.frozen_updates(:'savepoint'), 0::bigint, 'no client changes a savepoint');
SELECT is(pg_temp.frozen_updates(:'proposal'), 0::bigint, 'no client changes a proposal');
SELECT is(pg_temp.frozen_updates(:'bread_revision'), 0::bigint, 'no client changes a revision');
SELECT throws_ok(format($statement$INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, root_kind, organization_namespace_id, organization_id, instruction)
  VALUES (%L, %L, %L, 'b0000000-0000-7000-8000-000000000007', 'proposal', %L, %L, 'blend')$statement$,
  :'namespace', :'proposal', :'author_namespace', :'namespace', :'organization'), '42501', NULL, 'no client adds a row to a proposal');
RESET ROLE;
DELETE FROM baking_recipes WHERE id = :'proposal';
SET ROLE authenticated;
SELECT throws_ok(format('INSERT INTO baking_recipes (namespace_id, id, organization_namespace_id, organization_id, oven_temperature) VALUES (%L, %L, %L, %L, 1)',
  :'namespace', :'proposal', :'namespace', :'organization'), '42501', NULL, 'no client adds a typed row to a proposal');
RESET ROLE;
DROP POLICY open_recipes ON recipes;
DROP POLICY open_baking_recipes ON baking_recipes;
DROP POLICY open_recipe_steps ON recipe_steps;

-- Scopes of an installation administering the live recipe and the fork.
SET CONSTRAINTS ALL DEFERRED;
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name)
VALUES (:'namespace', :'organization', :'namespace', :'organization', 'cooking app');
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
VALUES (:'namespace', :'organization', :'namespace', :'organization', 1);
\set installation '90000000-0000-7000-8000-000000000001'
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
VALUES (:'namespace', :'installation', :'namespace', :'organization', :'namespace', :'organization', 1);
SET CONSTRAINTS ALL IMMEDIATE;
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role)
VALUES (:'namespace', :'installation', :'namespace', :'organization', 'organization', 'admin'),
  (:'namespace', :'installation', :'namespace', :'organization', 'ownable', 'admin');
INSERT INTO grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role)
VALUES (:'namespace', :'soup', 'ownable', :'namespace', :'organization', :'namespace', :'installation', 'installation', 'admin'),
  (:'namespace', :'fork', 'fork', :'namespace', :'organization', :'namespace', :'installation', 'installation', 'admin');
CREATE FUNCTION pg_temp.listed(namespace UUID, app UUID, installation UUID, list TEXT) RETURNS VOID LANGUAGE sql AS $$
  SELECT pg_temp.act(NULL);
  SELECT set_config('app.app_namespace_id', namespace::TEXT, false), set_config('app.app_id', app::TEXT, false),
    set_config('app.installation_namespace_id', namespace::TEXT, false), set_config('app.installation_id', installation::TEXT, false),
    set_config('app.bot_list', list, false)
$$;
CREATE FUNCTION pg_temp.edits(root UUID) RETURNS BIGINT[] LANGUAGE sql AS $$
  SELECT ARRAY[pg_temp.affected_rows(format('UPDATE recipes SET name = %L WHERE id = %L', 'listed', root)),
    pg_temp.affected_rows(format('UPDATE baking_recipes SET oven_temperature = 100 WHERE id = %L', root)),
    pg_temp.affected_rows(format('UPDATE recipe_steps SET instruction = %L WHERE recipe_id = %L AND instruction = %L', 'season', root, 'season'))]
$$;
GRANT EXECUTE ON FUNCTION pg_temp.edits(UUID) TO bot_installation;
SELECT pg_temp.listed(:'namespace', :'organization', :'installation', 'resources:read,recipes:read,baking_recipes:read,recipe_steps:read,parameters:read');
SET ROLE bot_installation;
SELECT set_eq('SELECT DISTINCT table_name FROM visible_roots', $$VALUES ('recipes'), ('baking_recipes'), ('recipe_steps'), ('parameters')$$,
  'an installation reads only the tables its list names');
SELECT is(pg_temp.edits(:'fork'), '{0,0,0}'::bigint[], 'an installation listing reads alone edits no fork');
RESET ROLE;
SELECT pg_temp.listed(:'namespace', :'organization', :'installation',
  'resources:read,kitchens:read,recipes:read,recipes:propose,baking_recipes:read,baking_recipes:propose,recipe_steps:read,recipe_steps:propose,parameters:read');
SET ROLE bot_installation;
SELECT is(pg_temp.edits(:'fork'), '{1,1,1}'::bigint[], 'an installation listing `propose` edits a fork');
SELECT is(pg_temp.edits(:'soup'), '{0,0,0}'::bigint[], 'an installation listing `propose` edits no live row');
RESET ROLE;
SELECT pg_temp.listed(:'namespace', :'organization', :'installation',
  'resources:read,kitchens:read,recipes:read,recipes:update,baking_recipes:read,baking_recipes:update,recipe_steps:read,recipe_steps:update,parameters:read');
SET ROLE bot_installation;
SELECT is(pg_temp.edits(:'soup'), '{1,1,1}'::bigint[], 'an installation listing `update` edits the live row');
SELECT is(pg_temp.edits(:'fork'), '{0,0,0}'::bigint[], 'an installation listing `update` edits no fork');
RESET ROLE;
SELECT pg_temp.listed(:'namespace', :'organization', :'installation', 'resources:read,recipes:read,recipe_steps:read,recipe_steps:update,parameters:read');
SET ROLE bot_installation;
SELECT throws_ok(format('UPDATE recipe_steps SET instruction = %L WHERE recipe_id = %L', 'season', :'soup'), '42501', NULL,
  'an installation writing a reference lists reads of the table it names');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
