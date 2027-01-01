\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir setup/recipes.sql
SELECT plan(37);
\set stir 'b0000000-0000-7000-8000-000000000011'
\set serve 'b0000000-0000-7000-8000-000000000012'

-- What a root holds, one text per row, in the words the expectations use.
CREATE FUNCTION pg_temp.held(root UUID) RETURNS SETOF TEXT LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT 'recipe ' || name || coalesce(' ' || description, '') || coalesce(' ' || trim_scale(weight), '') FROM recipes WHERE id = root
  UNION ALL SELECT 'baking ' || oven_temperature FROM baking_recipes WHERE id = root
  UNION ALL SELECT 'parameter ' || unit || ' ' || label FROM parameters JOIN recipe_parameters
    ON (recipe_namespace_id, recipe_id, recipe_parameters.namespace_id, recipe_parameters.id) = (owner_namespace_id, owner_id, parameters.namespace_id, parameters.id)
    WHERE owner_id = root
  UNION ALL SELECT 'choice ' || choice FROM parameter_choices WHERE owner_id = root
  UNION ALL SELECT 'step ' || instruction || coalesce(' ' || duration, '') FROM recipe_steps WHERE recipe_id = root
  UNION ALL SELECT 'order ' || (SELECT count(*) FROM recipe_step_orders WHERE recipe_id = root)
  UNION ALL SELECT 'uses ' || factor FROM recipe_step_recipes WHERE recipe_id = root
$$;
-- Runs a statement as the superuser, for changes of the live recipe made by someone else.
CREATE FUNCTION pg_temp.fork_soup(cap BIGINT, OUT fork_namespace UUID, OUT fork UUID) LANGUAGE sql AS $$ SELECT * FROM public.fork_recipes(
  (SELECT namespace_id FROM public.recipes WHERE id = '50000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', cap) $$;
GRANT EXECUTE ON FUNCTION pg_temp.fork_soup(BIGINT) TO authenticated;
UPDATE user_grants SET role = 'writer' WHERE resource_id = :'soup' AND user_id = :'reader';

-- A proposal that changes, adds and deletes, beside other live changes.
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT fork_namespace, fork AS fork_id FROM pg_temp.fork_soup(9) \gset a_
UPDATE recipes SET name = 'broth' WHERE id = :'a_fork_id';
UPDATE baking_recipes SET oven_temperature = 200 WHERE id = :'a_fork_id';
UPDATE recipe_steps SET duration = 30 WHERE recipe_id = :'a_fork_id' AND id = :'boil';
INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, root_kind, organization_namespace_id, organization_id, instruction)
VALUES (:'a_fork_namespace', :'a_fork_id', :'author_namespace', :'stir', 'fork', :'namespace', :'organization', 'stir');
INSERT INTO recipe_step_orders (recipe_namespace_id, recipe_id, earlier_step_namespace_id, earlier_step_id, later_step_namespace_id, later_step_id,
  root_kind, organization_namespace_id, organization_id)
VALUES (:'a_fork_namespace', :'a_fork_id', :'namespace', :'season', :'author_namespace', :'stir', 'fork', :'namespace', :'organization');
DELETE FROM parameters WHERE owner_id = :'a_fork_id';
SELECT id AS proposal FROM submit_recipes(:'a_fork_namespace', :'a_fork_id', ARRAY[:'reader', :'author']::uuid[], '{}', '{}') \gset a_
RESET ROLE;
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
UPDATE recipes SET description = 'hot' WHERE id = :'soup';
UPDATE recipe_steps SET instruction = 'boil slowly' WHERE recipe_id = :'soup' AND id = :'boil';
RESET ROLE;

-- Who accepts.
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT accept_recipes(%L, %L)', :'a_fork_namespace', :'a_proposal'), 'P0002', NULL, 'an admin of the live root who received no proposal accepts none');
RESET ROLE;
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT accept_recipes(%L, %L)', :'a_fork_namespace', :'a_proposal'), '42501', NULL, 'a recipient who reads the live root accepts nothing');
RESET ROLE;
SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT is_empty(format('SELECT * FROM accept_recipes(%L, %L)', :'a_fork_namespace', :'a_proposal'), 'a recipient who writes the live root accepts a proposal without conflicts');
RESET ROLE;
SELECT set_eq(format('SELECT pg_temp.held(%L)', :'soup'),
  $$VALUES ('recipe broth hot 2.5'), ('baking 200'), ('step boil slowly 30'), ('step season'), ('step stir'), ('order 2'), ('uses 3')$$,
  'acceptance takes what the proposal changed, added and deleted and keeps what only the live row changed');
SELECT results_eq(format('SELECT outcome::TEXT, decided_by_id FROM submission_decisions WHERE proposal_id = %L', :'a_proposal'),
  format('VALUES (%L, %L::uuid)', 'accepted', :'reader'), 'an acceptance records its recipient');
SELECT is((SELECT count(*) FROM audit_events WHERE resource_id = :'soup' AND actor_id = :'reader' AND table_name = 'recipe_steps' AND operation = 'INSERT'), 1::bigint,
  'the live row is written as the acceptor');

-- The same changes made twice agree.
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT fork_namespace, fork AS fork_id FROM pg_temp.fork_soup(9) \gset b_
UPDATE recipes SET name = 'stew', description = NULL WHERE id = :'b_fork_id';
DELETE FROM recipe_steps WHERE recipe_id = :'b_fork_id' AND id = :'stir';
SELECT id AS proposal FROM submit_recipes(:'b_fork_namespace', :'b_fork_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset b_
RESET ROLE;
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
UPDATE recipes SET name = 'stew' WHERE id = :'soup';
DELETE FROM recipe_steps WHERE recipe_id = :'soup' AND id = :'stir';
RESET ROLE;
SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT is_empty(format('SELECT * FROM accept_recipes(%L, %L)', :'b_fork_namespace', :'b_proposal'), 'equal changes on both sides agree');
RESET ROLE;
SELECT set_eq(format('SELECT pg_temp.held(%L)', :'soup'),
  $$VALUES ('recipe stew 2.5'), ('baking 200'), ('step boil slowly 30'), ('step season'), ('order 1'), ('uses 3')$$, 'agreeing changes apply once');

-- Every kind of conflict at once.
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT fork_namespace, fork AS fork_id FROM pg_temp.fork_soup(9) \gset c_
UPDATE recipes SET name = 'gumbo', weight = 4 WHERE id = :'c_fork_id';
UPDATE recipe_steps SET instruction = 'simmer' WHERE recipe_id = :'c_fork_id' AND id = :'boil';
DELETE FROM recipe_steps WHERE recipe_id = :'c_fork_id' AND id = :'season';
SELECT id AS proposal FROM submit_recipes(:'c_fork_namespace', :'c_fork_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset c_
RESET ROLE;
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
UPDATE recipes SET name = 'chowder' WHERE id = :'soup';
DELETE FROM recipe_steps WHERE recipe_id = :'soup' AND id = :'boil';
INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id, instruction)
VALUES (:'namespace', :'soup', :'namespace', :'serve', :'namespace', :'organization', 'serve');
INSERT INTO recipe_step_orders (recipe_namespace_id, recipe_id, earlier_step_namespace_id, earlier_step_id, later_step_namespace_id, later_step_id,
  organization_namespace_id, organization_id)
VALUES (:'namespace', :'soup', :'namespace', :'season', :'namespace', :'serve', :'namespace', :'organization');
RESET ROLE;
SELECT array_agg(held ORDER BY held) AS before FROM pg_temp.held(:'soup') held \gset c_
SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT set_eq(format('SELECT * FROM accept_recipes(%L, %L)', :'c_fork_namespace', :'c_proposal'),
  format($$VALUES ('recipes', '{}'::TEXT[], 'name'), ('recipe_steps', ARRAY[%1$L, %2$L], NULL), ('recipe_steps', ARRAY[%1$L, %3$L], NULL)$$, :'namespace', :'boil', :'season'),
  'acceptance answers a cell both changed, a row deleted live and changed, and a deleted row a new live row needs');
RESET ROLE;
SELECT is((SELECT array_agg(held ORDER BY held) FROM pg_temp.held(:'soup') held), :'c_before'::text[], 'a refused acceptance writes nothing');
SELECT is_empty(format('SELECT 1 FROM submission_decisions WHERE proposal_id = %L', :'c_proposal'), 'a refused acceptance leaves its submission open');

-- Refresh of the same fork.
SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT refresh_recipes(%L, %L)', :'c_fork_namespace', :'c_fork_id'), 'P0002', NULL, 'a recipient refreshes no fork');
RESET ROLE;
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT id AS base FROM refresh_recipes(:'c_fork_namespace', :'c_fork_id') \gset c_
RESET ROLE;
SELECT set_eq(format('SELECT pg_temp.held(%L)', :'c_base'), format('SELECT pg_temp.held(%L)', :'soup'), 'a refresh freezes the live row into a new base');
SELECT set_eq(format('SELECT pg_temp.held(%L)', :'c_fork_id'),
  $$VALUES ('recipe gumbo 4'), ('baking 200'), ('step simmer 30'), ('step serve'), ('order 0')$$,
  'a refresh takes what only the live row changed and keeps the rest as the fork holds it');
SELECT results_eq(format('SELECT base_name, live_name, fork_name, base_weight, live_weight, fork_weight FROM recipes_conflicts WHERE id = %L', :'c_fork_id'),
  $$VALUES ('stew'::varchar, 'chowder'::varchar, 'gumbo'::varchar, 2.5, 2.5, 4::numeric)$$, 'a cell both changed becomes a conflict with its three sides');
SELECT set_eq(format('SELECT id, base_present, live_present, fork_present, fork_instruction FROM recipe_steps_conflicts WHERE recipe_id = %L', :'c_fork_id'),
  format('VALUES (%L::uuid, TRUE, FALSE, TRUE, %L), (%L, TRUE, TRUE, FALSE, NULL)', :'boil', 'simmer', :'season'),
  'a row deleted live and changed in the fork becomes a conflict, and so does one the fork deleted under a new live row');
SELECT is_empty(format('SELECT 1 FROM baking_recipes_conflicts WHERE id = %1$L UNION ALL SELECT 1 FROM parameters_conflicts WHERE owner_id = %1$L', :'c_fork_id'),
  'a table both sides agree on holds no conflict');
SELECT results_eq(format('SELECT id FROM savepoints WHERE fork_id = %L ORDER BY number DESC', :'c_fork_id'),
  format('SELECT %L::uuid UNION ALL SELECT savepoint_id FROM proposals WHERE id = %L', :'c_base', :'c_proposal'), 'a refresh keeps the savepoint the open proposal names');
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT refresh_recipes(%L, %L)', :'c_fork_namespace', :'c_fork_id'), '55000', NULL, 'a fork with conflicts is not refreshed');
SELECT throws_ok(format('SELECT submit_recipes(%L, %L, %L, %L, %L)', :'c_fork_namespace', :'c_fork_id', '{}', '{}', '{}'), '55000', NULL, 'a fork with conflicts is not submitted');
DELETE FROM recipes_conflicts WHERE id = :'c_fork_id';
DELETE FROM recipe_steps_conflicts WHERE recipe_id = :'c_fork_id';
SELECT id AS resubmitted FROM submit_recipes(:'c_fork_namespace', :'c_fork_id', '{}', '{}', '{}') \gset c_
RESET ROLE;
SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT accept_recipes(%L, %L)', :'c_fork_namespace', :'c_proposal'), '55000', NULL, 'an older proposal is not accepted');
SELECT is_empty(format('SELECT * FROM accept_recipes(%L, %L)', :'c_fork_namespace', :'c_resubmitted'), 'a resolved fork is accepted');
RESET ROLE;
SELECT set_eq(format('SELECT pg_temp.held(%L)', :'soup'), $$VALUES ('recipe gumbo 4'), ('baking 200'), ('step simmer 30'), ('step serve'), ('order 0')$$,
  'accepting a resolved fork restores a step the live row lost and drops the one the fork deleted');
SELECT results_eq(format('SELECT id FROM savepoints WHERE fork_id = %L', :'c_fork_id'), format('VALUES (%L::uuid)', :'c_base'), 'closing keeps only the fork''s base');

-- A reference to a kitchen both changed, one its namespace and the other its id.
\set cellar '70000000-0000-7000-8000-000000000002'
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
VALUES (:'author_namespace', :'kitchen', 'ownable', :'namespace', :'organization', :'namespace', :'project', 'project', :'author'),
  (:'namespace', :'cellar', 'ownable', :'namespace', :'organization', :'namespace', :'project', 'project', :'admin');
INSERT INTO kitchens (namespace_id, id, organization_namespace_id, organization_id, name)
VALUES (:'author_namespace', :'kitchen', :'namespace', :'organization', 'annex'), (:'namespace', :'cellar', :'namespace', :'organization', 'cellar');
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT fork_namespace, fork AS fork_id FROM pg_temp.fork_soup(9) \gset e_
UPDATE recipe_steps SET kitchen_namespace_id = :'author_namespace' WHERE recipe_id = :'e_fork_id' AND id = :'boil';
SELECT id AS proposal FROM submit_recipes(:'e_fork_namespace', :'e_fork_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset e_
RESET ROLE;
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
UPDATE recipe_steps SET kitchen_id = :'cellar' WHERE recipe_id = :'soup' AND id = :'boil';
RESET ROLE;
SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT set_eq(format('SELECT * FROM accept_recipes(%L, %L)', :'e_fork_namespace', :'e_proposal'),
  format($$VALUES ('recipe_steps', ARRAY[%1$L, %2$L], 'kitchen_namespace_id'), ('recipe_steps', ARRAY[%1$L, %2$L], 'kitchen_id')$$, :'namespace', :'boil'),
  'acceptance answers both columns of a reference each side changed in another column');
RESET ROLE;
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT id AS base FROM refresh_recipes(:'e_fork_namespace', :'e_fork_id') \gset e_
RESET ROLE;
SELECT results_eq(format('SELECT kitchen_namespace_id, kitchen_id FROM recipe_steps WHERE recipe_id = %L AND id = %L', :'e_fork_id', :'boil'),
  format('VALUES (%L::uuid, %L::uuid)', :'author_namespace', :'kitchen'), 'a refresh keeps the reference of the fork whole');
SELECT results_eq(format('SELECT live_kitchen_namespace_id, live_kitchen_id, fork_kitchen_namespace_id, fork_kitchen_id FROM recipe_steps_conflicts WHERE recipe_id = %L', :'e_fork_id'),
  format('VALUES (%L::uuid, %L::uuid, %L::uuid, %L::uuid)', :'namespace', :'cellar', :'author_namespace', :'kitchen'), 'and records both references as a conflict');
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
DELETE FROM recipe_steps_conflicts WHERE recipe_id = :'e_fork_id';
SELECT id AS resubmitted FROM submit_recipes(:'e_fork_namespace', :'e_fork_id', '{}', '{}', '{}') \gset e_
RESET ROLE;
SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT accept_recipes(:'e_fork_namespace', :'e_resubmitted');
RESET ROLE;
SELECT results_eq(format('SELECT kitchen_namespace_id, kitchen_id FROM recipe_steps WHERE recipe_id = %L AND id = %L', :'soup', :'boil'),
  format('VALUES (%L::uuid, %L::uuid)', :'author_namespace', :'kitchen'), 'accepting the resolved fork takes its reference whole');

-- A refresh whose fork lost a row the live row kept, both under a key only the savepoint holds.
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT fork_namespace, fork AS fork_id FROM pg_temp.fork_soup(9) \gset d_
UPDATE recipe_steps SET duration = 10 WHERE recipe_id = :'d_fork_id' AND id = :'serve';
RESET ROLE;
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id, instruction)
VALUES (:'namespace', :'soup', :'namespace', 'b0000000-0000-7000-8000-000000000013', :'namespace', :'organization', 'plate');
RESET ROLE;
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT lives_ok(format('SELECT refresh_recipes(%L, %L)', :'d_fork_namespace', :'d_fork_id'), 'a refresh writes a live row minted in another namespace');
RESET ROLE;
SELECT set_eq(format('SELECT pg_temp.held(%L)', :'d_fork_id'),
  $$VALUES ('recipe gumbo 4'), ('baking 200'), ('step simmer 30'), ('step serve 10'), ('step plate'), ('order 0')$$, 'a refresh without conflicts holds both sides');
SELECT is((SELECT count(*) FROM savepoints WHERE fork_id = :'d_fork_id'), 1::bigint, 'a refresh deletes the savepoint no proposal names');

-- A refused write of the acceptor.
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT id AS proposal FROM submit_recipes(:'d_fork_namespace', :'d_fork_id', ARRAY[:'reader']::uuid[], '{}', '{}') \gset d_
RESET ROLE;
UPDATE resources SET archived_at = now() WHERE id = :'d_fork_id';
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT refresh_recipes(%L, %L)', :'d_fork_namespace', :'d_fork_id'), '55000', NULL, 'an archived fork is not refreshed');
RESET ROLE;
UPDATE resources SET archived_at = NULL WHERE id = :'d_fork_id';

-- An installation that received the proposal and may update every table but the steps.
\set installation '90000000-0000-7000-8000-000000000001'
SET CONSTRAINTS ALL DEFERRED;
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name)
VALUES (:'namespace', :'organization', :'namespace', :'organization', 'cooking app');
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
VALUES (:'namespace', :'organization', :'namespace', :'organization', 1);
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
VALUES (:'namespace', :'installation', :'namespace', :'organization', :'namespace', :'organization', 1);
SET CONSTRAINTS ALL IMMEDIATE;
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role)
VALUES (:'namespace', :'installation', :'namespace', :'organization', 'organization', 'admin'),
  (:'namespace', :'installation', :'namespace', :'organization', 'ownable', 'admin');
INSERT INTO grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role)
SELECT namespace_id, id, kind, organization_namespace_id, organization_id, :'namespace', :'installation', 'installation',
  CASE kind WHEN 'ownable' THEN 'admin' ELSE 'reader' END::authz.role
FROM resources WHERE id = :'soup' OR (kind = 'submission' AND parent_id = :'d_fork_id');
SELECT pg_temp.act(NULL);
SELECT set_config('app.app_namespace_id', :'namespace', false), set_config('app.app_id', :'organization', false),
  set_config('app.installation_namespace_id', :'namespace', false), set_config('app.installation_id', :'installation', false),
  set_config('app.bot_list', 'resources:read,kitchens:read,' || string_agg(name || ':read' || CASE name WHEN 'recipe_steps' THEN '' ELSE ',' || name || ':update' END, ','), false)
FROM unnest(ARRAY['recipes', 'baking_recipes', 'parameters', 'parameter_choices', 'recipe_parameters', 'recipe_steps', 'recipe_step_orders', 'recipe_step_recipes']) name;
SET ROLE bot_installation;
SELECT throws_ok(format('SELECT accept_recipes(%L, %L)', :'d_fork_namespace', :'d_proposal'), '42501', 'the caller may not write every merged row of recipe_steps',
  'an installation without `update` on one changed table accepts nothing');
RESET ROLE;
SELECT set_config(name, '', false) FROM unnest(ARRAY['app.app_namespace_id', 'app.app_id', 'app.installation_namespace_id', 'app.installation_id', 'app.bot_list']) name;
CREATE POLICY no_step_update ON recipe_steps AS RESTRICTIVE FOR UPDATE TO authenticated USING (FALSE);
SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT accept_recipes(%L, %L)', :'d_fork_namespace', :'d_proposal'), '42501', NULL, 'a row its policies keep from the acceptor refuses the acceptance');
RESET ROLE;
DROP POLICY no_step_update ON recipe_steps;
UPDATE resources SET archived_at = now() WHERE id = :'soup';
SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT accept_recipes(%L, %L)', :'d_fork_namespace', :'d_proposal'), '55000', NULL, 'a proposal for an archived live root is not accepted');
RESET ROLE;
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT refresh_recipes(%L, %L)', :'d_fork_namespace', :'d_fork_id'), '55000', NULL, 'a fork of an archived live root is not refreshed');
RESET ROLE;
SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT lives_ok(format('SELECT dismiss_recipes(%L, %L)', :'d_fork_namespace', :'d_proposal'), 'a proposal for an archived live root is still dismissed');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
