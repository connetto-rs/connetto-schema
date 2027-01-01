\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir setup/recipes.sql
SELECT plan(32);
\set app '71000000-0000-7000-8000-000000000001'
\set installation '80000000-0000-7000-8000-000000000001'
\set stir 'b0000000-0000-7000-8000-000000000011'

-- The author writes both live recipes and the fork, the reader writes the soup and receives the proposals of the author.
UPDATE user_grants SET role = 'writer' WHERE resource_id = :'soup';
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
VALUES (:'namespace', :'bread', 'ownable', :'namespace', :'organization', :'author', 'writer'),
  (:'namespace', :'fork', 'fork', :'namespace', :'organization', :'reader', 'writer');
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name) VALUES (:'namespace', :'app', :'namespace', :'organization', 'editor');
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
VALUES (:'namespace', :'app', :'namespace', :'organization', 1);
SET CONSTRAINTS ALL DEFERRED;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
VALUES (:'namespace', :'installation', :'namespace', :'app', :'namespace', :'organization', 1);
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role)
  SELECT :'namespace', :'installation', :'namespace', :'organization', kinds.kind, kinds.max_role
  FROM (VALUES ('organization'::authz.resource_kind, 'reader'::authz.role), ('project', 'writer'), ('ownable', 'writer')) kinds (kind, max_role);
INSERT INTO grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role)
VALUES (:'namespace', :'soup', 'ownable', :'namespace', :'organization', :'namespace', :'installation', 'installation', 'writer');
INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id)
VALUES (:'author', :'namespace', :'installation', :'namespace', :'organization');

SET CONSTRAINTS ALL IMMEDIATE;

CREATE FUNCTION pg_temp.hold(held UUID, held_kind authz.resource_kind, holder UUID) RETURNS VOID LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, holding)
  SELECT organization_namespace_id, uuidv7(), organization_namespace_id, organization_id, namespace_id, id, held_kind, holder, TRUE
  FROM resources WHERE id = held
$$;
CREATE FUNCTION pg_temp.acting_through(acting_user UUID, acting_app UUID, acting_installation UUID, list TEXT) RETURNS VOID LANGUAGE sql AS $$
  SELECT pg_temp.act(acting_user::TEXT);
  SELECT set_config('app.app_namespace_id', namespace_id::TEXT, false), set_config('app.app_id', acting_app::TEXT, false),
    set_config('app.installation_namespace_id', namespace_id::TEXT, false), set_config('app.installation_id', acting_installation::TEXT, false),
    set_config('app.bot_list', list, false)
  FROM app_installations WHERE id = acting_installation
$$;
GRANT EXECUTE ON FUNCTION pg_temp.affected_rows(TEXT) TO delegated;

SELECT pg_temp.hold(:'soup', 'ownable', :'author');
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT throws_ok(format('INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id, instruction) VALUES (%L, %L, %L, %L, %L, %L, %L)',
  :'namespace', :'soup', :'namespace', :'stir', :'namespace', :'organization', 'stir'), '55006', 'another editor holds this resource', 'a step is not added to a recipe another editor holds');
SELECT throws_ok(format('UPDATE recipe_steps SET duration = 30 WHERE recipe_id = %L AND id = %L', :'soup', :'boil'), '55006', 'another editor holds this resource',
  'a step of a held recipe is not changed');
SELECT throws_ok(format('UPDATE recipe_steps SET instruction = %L, duration = 30 WHERE recipe_id = %L AND id = %L', 'simmer', :'soup', :'boil'), '55006', NULL,
  'nor is it changed together with a co-edited column');
SELECT throws_ok(format('DELETE FROM recipe_steps WHERE recipe_id = %L', :'soup'), '55006', 'another editor holds this resource', 'a step of a held recipe is not deleted');
SELECT throws_ok(format('UPDATE recipes SET name = %L WHERE id = %L', 'broth', :'soup'), '55006', NULL, 'the row of a held recipe is not changed');
SELECT throws_ok(format('UPDATE baking_recipes SET oven_temperature = 190 WHERE id = %L', :'soup'), '55006', NULL, 'nor is its typed row');
SELECT throws_ok(format('UPDATE parameters SET unit = %L WHERE owner_id = %L', 'ounce', :'soup'), '55006', NULL, 'nor is a parameter');
SELECT throws_ok(format('DELETE FROM recipe_step_orders WHERE recipe_id = %L', :'soup'), '55006', NULL, 'nor is a row without data columns deleted');
SELECT is(pg_temp.affected_rows(format('UPDATE recipe_steps SET instruction = %L WHERE recipe_id = %L AND id = %L', 'boil slowly', :'soup', :'boil')), 1::BIGINT,
  'a co-edited column of a held recipe is changed');
SELECT is(pg_temp.affected_rows(format('UPDATE recipe_steps SET instruction = %L, duration = duration WHERE recipe_id = %L AND id = %L', 'boil', :'soup', :'boil')), 1::BIGINT,
  'so is it beside a column written with the value it has');
SELECT is(pg_temp.affected_rows(format('INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id, instruction)
  VALUES (%L, %L, %L, %L, %L, %L, %L) ON CONFLICT DO NOTHING', :'namespace', :'soup', :'namespace', :'boil', :'namespace', :'organization', 'boil')), 0::BIGINT,
  'a repeated insertion that stores nothing passes');
SELECT is(pg_temp.affected_rows(format('UPDATE recipe_steps SET duration = 50 WHERE recipe_id = %L', :'bread')), 1::BIGINT, 'a claim refuses no write under another recipe');
SELECT lives_ok(format('SELECT connetto_fork(%L, %L, %L, 9)', 'recipes', :'namespace', :'soup'), 'a held recipe is forked');
RESET ROLE;

SELECT pg_temp.act(:'stranger');
SET ROLE authenticated;
SELECT throws_ok(format('INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id, instruction) VALUES (%L, %L, %L, %L, %L, %L, %L)',
  :'namespace', :'soup', :'namespace', :'stir', :'namespace', :'organization', 'stir'), '42501', NULL, 'a member without a grant is not told a recipe is held');
RESET ROLE;

SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT is(pg_temp.affected_rows(format('UPDATE recipe_steps SET duration = 25 WHERE recipe_id = %L AND id = %L', :'soup', :'boil')), 1::BIGINT, 'the holder changes a step');
SELECT is(pg_temp.affected_rows(format('INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id, instruction) VALUES (%L, %L, %L, %L, %L, %L, %L)',
  :'namespace', :'soup', :'author_namespace', :'stir', :'namespace', :'organization', 'stir')), 1::BIGINT, 'the holder adds a step');
SELECT is(pg_temp.affected_rows(format('DELETE FROM recipe_steps WHERE recipe_id = %L AND id = %L', :'soup', :'stir')), 1::BIGINT, 'the holder deletes a step');
RESET ROLE;

-- Neither list names `edit_claims`, so neither app sees the claim.
SELECT pg_temp.acting_through(:'author', :'app', :'installation', 'resources:read,recipes:read,kitchens:read,parameters:read,recipe_steps:read,recipe_steps:update');
SET ROLE delegated;
SELECT throws_ok(format('UPDATE recipe_steps SET duration = 30 WHERE recipe_id = %L AND id = %L', :'soup', :'boil'), '55006', NULL, 'an app acting for the holder changes no step');
SELECT is(pg_temp.affected_rows(format('UPDATE recipe_steps SET instruction = %L WHERE recipe_id = %L AND id = %L', 'boil gently', :'soup', :'boil')), 1::BIGINT,
  'an app acting for the holder changes a co-edited column');
RESET ROLE;
SELECT pg_temp.acting_through(NULL, :'app', :'installation', 'resources:read,recipes:read,kitchens:read,parameters:read,recipe_steps:read,recipe_steps:update');
SET ROLE bot_installation;
SELECT throws_ok(format('UPDATE recipe_steps SET duration = 30 WHERE recipe_id = %L AND id = %L', :'soup', :'boil'), '55006', NULL, 'an installation changes no step of a recipe a user holds');
RESET ROLE;

-- Requests change a held recipe as their caller.
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT namespace_id AS new_namespace, id AS new_fork FROM connetto_fork('recipes', :'namespace', :'soup', 9) \gset
UPDATE recipe_steps SET duration = 35 WHERE recipe_id = :'new_fork' AND id = :'boil';
SELECT namespace_id AS proposal_namespace, id AS new_proposal FROM connetto_submit('recipes', :'new_namespace', :'new_fork', ARRAY[:'reader']::uuid[], '{}', '{}') \gset
RESET ROLE;
SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT connetto_accept(%L, %L, %L)', 'recipes', :'proposal_namespace', :'new_proposal'), '55006', NULL,
  'a proposal changing a step is not accepted into a recipe another editor holds');
RESET ROLE;
DELETE FROM edit_claims;
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT lives_ok(format('SELECT connetto_publish(%L, %L, %L)', 'recipes', :'namespace', :'bread'), 'the bread is published before the soup is held');
RESET ROLE;
SELECT pg_temp.hold(:'soup', 'ownable', :'author');
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT connetto_publish(%L, %L, %L)', 'recipes', :'namespace', :'soup'), '55006', NULL,
  'a held recipe is not published while that moves one of its references');
RESET ROLE;
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT lives_ok(format('SELECT connetto_publish(%L, %L, %L)', 'recipes', :'namespace', :'soup'), 'the holder publishes the recipe');
UPDATE recipe_steps SET duration = 40 WHERE recipe_id = :'soup' AND id = :'boil';
RESET ROLE;
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT lives_ok(format('SELECT connetto_publish(%L, %L, %L)', 'recipes', :'namespace', :'soup'), 'a held recipe whose references stay is published');
RESET ROLE;

-- A fork and its conflicts.
SELECT pg_temp.hold(:'fork', 'fork', :'author');
INSERT INTO recipes_conflicts (namespace_id, id, organization_namespace_id, organization_id, base_present, live_present, fork_present)
VALUES (:'namespace', :'fork', :'namespace', :'organization', TRUE, TRUE, TRUE);
SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT throws_ok(format('UPDATE recipe_steps SET duration = 30 WHERE recipe_id = %L AND id = %L', :'fork', :'boil'), '55006', NULL, 'a step of a fork another editor holds is not changed');
SELECT throws_ok(format('DELETE FROM recipes_conflicts WHERE id = %L', :'fork'), '55006', NULL, 'a conflict of a fork another editor holds is not resolved');
RESET ROLE;
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT is(pg_temp.affected_rows(format('DELETE FROM recipes_conflicts WHERE id = %L', :'fork')), 1::BIGINT, 'the holder of a fork resolves a conflict');
RESET ROLE;

SELECT is(pg_temp.affected_rows(format('UPDATE recipe_steps SET duration = 45 WHERE recipe_id = %L AND id = %L', :'soup', :'boil')), 1::BIGINT, 'a role that is no caller changes a held recipe');
SET session_replication_role = replica;
UPDATE edit_claims SET expires_at = now() - interval '1 second' WHERE resource_id = :'soup';
SET session_replication_role = origin;
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT is(pg_temp.affected_rows(format('UPDATE recipe_steps SET duration = 50 WHERE recipe_id = %L AND id = %L', :'soup', :'boil')), 1::BIGINT, 'an expired claim refuses nothing');
RESET ROLE;
SET session_replication_role = replica;
UPDATE edit_claims SET expires_at = now() + interval '1 minute' WHERE resource_id = :'soup';
SET session_replication_role = origin;
SET ROLE authenticated;
SELECT is(pg_temp.affected_rows(format('DELETE FROM resources WHERE id = %L', :'project')), 1::BIGINT, 'a project holding a held recipe is deleted with its rows');
RESET ROLE;
SELECT is((SELECT count(*) FROM recipe_steps), 0::BIGINT, 'its steps are gone');

SELECT * FROM finish();
ROLLBACK;
