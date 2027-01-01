\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir setup/recipes.sql
SELECT no_plan();
\set gone 'b0000000-0000-7000-8000-000000000009'

CREATE FUNCTION pg_temp.write_state(target_namespace UUID, target UUID, target_kind authz.resource_kind, target_table TEXT, target_column TEXT, target_row_namespace UUID, target_row UUID, written TEXT)
RETURNS VOID LANGUAGE sql AS $$
  INSERT INTO co_edited_states (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id,
    table_schema, table_name, column_name, row_namespace_id, row_id, state)
  SELECT target_namespace, target, target_kind, organization.namespace_id, organization.id, 'public', target_table, target_column,
    target_row_namespace, target_row, convert_to(written, 'UTF8')
  FROM organizations organization
$$;
GRANT EXECUTE ON FUNCTION pg_temp.write_state(UUID, UUID, authz.resource_kind, TEXT, TEXT, UUID, UUID, TEXT) TO authenticated;
-- The states of a resource, whether their row is the resource itself, and whether they contain the live state.
CREATE FUNCTION pg_temp.states(target UUID) RETURNS TABLE (column_name TEXT, row_id UUID, state TEXT, contains_live BOOLEAN)
LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT held.column_name, NULLIF(held.row_id, target), convert_from(held.state, 'UTF8'), held.live_updated_at IS NOT NULL
  FROM co_edited_states held WHERE held.resource_id = target
$$;
-- Gives a live state a version of its own, which one transaction otherwise shares.
CREATE FUNCTION pg_temp.age_states(target UUID, age INTERVAL) RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
  SET LOCAL session_replication_role = replica;
  UPDATE co_edited_states SET updated_at = now() - age WHERE resource_id = target;
  SET LOCAL session_replication_role = origin;
END
$$;

-- Fields.
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT lives_ok(format('SELECT pg_temp.write_state(%L, %L, %L, %L, %L, %L, %L, %L)', :'namespace', :'soup', 'ownable', 'recipe_steps', 'instruction', :'namespace', :'boil', 'boil live'), 'a writer stores the state of a step');
SELECT lives_ok(format('SELECT pg_temp.write_state(%L, %L, %L, %L, %L, %L, %L, %L)', :'namespace', :'soup', 'ownable', 'recipes', 'description', :'namespace', :'soup', 'soup live'), 'a writer stores the state of the recipe itself');
SELECT lives_ok('SET CONSTRAINTS ALL IMMEDIATE', 'states of fields of the recipe are kept');
SELECT throws_ok(format('SELECT pg_temp.write_state(%L, %L, %L, %L, %L, %L, %L, %L)', :'namespace', :'bread', 'ownable', 'recipe_steps', 'instruction', :'namespace', :'season', 'x'), '23503',
  'the resource of the state holds no such field', 'a state cannot name a step of another recipe');
SELECT throws_ok(format('SELECT pg_temp.write_state(%L, %L, %L, %L, %L, %L, %L, %L)', :'namespace', :'bread', 'ownable', 'recipes', 'description', :'namespace', :'soup', 'x'), '23503',
  'the resource of the state holds no such field', 'a state cannot name another recipe');
SET CONSTRAINTS ALL DEFERRED;
SELECT pg_temp.write_state(:'namespace', :'soup', 'ownable', 'recipe_steps', 'instruction', :'namespace', :'gone', 'gone live');
INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id, instruction)
VALUES (:'namespace', :'soup', :'namespace', :'gone', :'namespace', :'organization', 'gone');
SELECT lives_ok('SET CONSTRAINTS ALL IMMEDIATE', 'a state may be written before its row');
DELETE FROM recipe_steps WHERE recipe_id = :'soup' AND id = :'gone';
SELECT is((SELECT count(*) FROM co_edited_states WHERE row_id = :'gone'), 0::BIGINT, 'deleting a row deletes the states of its texts');
SET CONSTRAINTS ALL DEFERRED;
INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id, instruction)
VALUES (:'namespace', :'soup', :'namespace', :'gone', :'namespace', :'organization', 'gone');
SELECT pg_temp.write_state(:'namespace', :'soup', 'ownable', 'recipe_steps', 'instruction', :'namespace', :'gone', 'gone live');
DELETE FROM recipe_steps WHERE recipe_id = :'soup' AND id = :'gone';
SELECT lives_ok('SET CONSTRAINTS ALL IMMEDIATE', 'a row may be deleted in the transaction that stored its state');
SET CONSTRAINTS ALL DEFERRED;
-- A step under the identifier of its recipe is another row than the recipe.
INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id, instruction)
VALUES (:'namespace', :'soup', :'namespace', :'soup', :'namespace', :'organization', 'serve');
SELECT pg_temp.write_state(:'namespace', :'soup', 'ownable', 'recipe_steps', 'instruction', :'namespace', :'soup', 'serve live');

-- Forks.
SELECT namespace_id AS writer_namespace, id AS writer_fork FROM fork_recipes(:'namespace', :'soup', 9) \gset
RESET ROLE;
SELECT bag_eq(format('SELECT * FROM pg_temp.states(%L)', :'writer_fork'),
  format('VALUES (%L, NULL::uuid, %L, TRUE), (%L, %L, %L, TRUE), (%L, %L, %L, TRUE)', 'description', 'soup live', 'instruction', :'boil', 'boil live', 'instruction', :'soup', 'serve live'),
  'the fork of a writer holds every live state, the recipe''s under the key of the fork');
SELECT is((SELECT row_namespace_id FROM co_edited_states WHERE resource_id = :'writer_fork' AND column_name = 'description'), :'writer_namespace'::uuid, 'the state of the fork''s own row names the fork''s namespace');
SELECT id AS writer_base FROM savepoints WHERE fork_id = :'writer_fork' \gset
SELECT is_empty(format('SELECT * FROM pg_temp.states(%L)', :'writer_base'), 'a savepoint holds no state');
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT namespace_id AS reader_namespace, id AS reader_fork FROM fork_recipes(:'namespace', :'soup', 9) \gset
SELECT is_empty('SELECT 1 FROM co_edited_states', 'a reader of a recipe reads no state');
RESET ROLE;
SELECT is_empty(format('SELECT * FROM pg_temp.states(%L)', :'reader_fork'), 'the fork of a reader holds no state');

-- Refresh. The live recipe changes three texts, one of which the writer's fork changed too.
SELECT pg_temp.age_states(:'soup', interval '1 hour');
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
UPDATE recipe_steps SET instruction = 'serve ours' WHERE recipe_id = :'writer_fork' AND id = :'soup';
UPDATE co_edited_states SET state = 'serve ours' WHERE resource_id = :'writer_fork' AND row_id = :'soup';
UPDATE recipe_steps SET instruction = 'boil more' WHERE recipe_id = :'soup' AND id = :'boil';
UPDATE recipe_steps SET instruction = 'season more' WHERE recipe_id = :'soup' AND id = :'season';
UPDATE co_edited_states SET state = 'boil live 2' WHERE resource_id = :'soup' AND row_id = :'boil';
SELECT pg_temp.write_state(:'namespace', :'soup', 'ownable', 'recipe_steps', 'instruction', :'namespace', :'season', 'season live');
SELECT lives_ok(format('SELECT refresh_recipes(%L, %L)', :'writer_namespace', :'writer_fork'), 'a writer of the live recipe refreshes a fork');
RESET ROLE;
SELECT bag_eq(format('SELECT * FROM pg_temp.states(%L)', :'writer_fork'),
  format('VALUES (%L, NULL::uuid, %L, TRUE), (%L, %L, %L, TRUE), (%L, %L, %L, TRUE), (%L, %L, %L, TRUE)', 'description', 'soup live', 'instruction', :'boil', 'boil live 2', 'instruction', :'season', 'season live',
    'instruction', :'soup', 'serve ours'),
  'a refreshed text takes the live state, replacing or adding it, and a text the fork kept keeps its own');
SELECT is((SELECT live_updated_at FROM co_edited_states WHERE resource_id = :'writer_fork' AND row_id = :'boil'),
  (SELECT updated_at FROM co_edited_states WHERE resource_id = :'soup' AND row_id = :'boil'), 'a taken state names the live version it is');
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT lives_ok(format('SELECT refresh_recipes(%L, %L)', :'reader_namespace', :'reader_fork'), 'a reader of the live recipe refreshes a fork');
RESET ROLE;
SELECT is((SELECT instruction::TEXT FROM recipe_steps WHERE recipe_id = :'reader_fork' AND id = :'boil'), 'boil more', 'the refreshed fork of a reader takes the live text');
SELECT is_empty(format('SELECT * FROM pg_temp.states(%L)', :'reader_fork'), 'the refreshed fork of a reader takes no live state');

-- Acceptance. The fork changes three texts, and a live state moves on without its text.
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, root_kind, namespace_id, id, organization_namespace_id, organization_id, instruction)
VALUES (:'writer_namespace', :'writer_fork', 'fork', :'writer_namespace', :'gone', :'namespace', :'organization', 'rest');
SELECT pg_temp.write_state(:'writer_namespace', :'writer_fork', 'fork', 'recipe_steps', 'instruction', :'writer_namespace', :'gone', 'rest ours');
UPDATE recipe_steps SET instruction = 'boil ours' WHERE recipe_id = :'writer_fork' AND id = :'boil';
UPDATE recipe_steps SET instruction = 'season ours' WHERE recipe_id = :'writer_fork' AND id = :'season';
UPDATE recipes SET description = 'soup ours' WHERE id = :'writer_fork';
UPDATE co_edited_states SET state = convert_to(convert_from(state, 'UTF8') || ' ours', 'UTF8') WHERE resource_id = :'writer_fork' AND (column_name = 'description' OR row_id IN (:'boil', :'season'));
SELECT namespace_id AS new_namespace, id AS new_proposal FROM submit_recipes(:'writer_namespace', :'writer_fork', ARRAY[:'admin']::uuid[], '{}', '{}') \gset
RESET ROLE;
SELECT bag_eq(format('SELECT * FROM pg_temp.states(%L)', :'new_proposal'), format('SELECT * FROM pg_temp.states(%L)', :'writer_fork'), 'a proposal holds every state of its fork');
SELECT pg_temp.age_states(:'soup', interval '2 hours');
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
UPDATE co_edited_states SET state = 'season moved' WHERE resource_id = :'soup' AND row_id = :'season';
RESET ROLE;
SET LOCAL session_replication_role = replica;
UPDATE co_edited_states proposed SET live_updated_at = now() - interval '2 hours' WHERE resource_id = :'new_proposal' AND live_updated_at IS NOT NULL;
SET LOCAL session_replication_role = origin;
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT is_empty(format('SELECT * FROM accept_recipes(%L, %L)', :'new_namespace', :'new_proposal'), 'the proposal is accepted without divergence');
RESET ROLE;
SELECT bag_eq(format('SELECT * FROM pg_temp.states(%L)', :'soup'),
  format('VALUES (%L, NULL::uuid, %L, FALSE), (%L, %L, %L, FALSE), (%L, %L, %L, FALSE), (%L, %L, %L, FALSE), (%L, NULL, %L, FALSE)', 'description', 'soup live ours', 'instruction', :'boil', 'boil live 2 ours',
    'instruction', :'season', 'season moved', 'instruction', :'gone', 'rest ours', 'instruction', 'serve ours'),
  'an accepted text brings its state, and a live state it does not contain is kept');
SELECT is((SELECT instruction::TEXT FROM recipe_steps WHERE recipe_id = :'soup' AND id = :'season'), 'season ours', 'the text beside a kept state is the accepted one');
SELECT lives_ok('SET CONSTRAINTS ALL IMMEDIATE', 'every state carried over names a field');

SELECT * FROM finish();
ROLLBACK;
