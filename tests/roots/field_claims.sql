\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir setup/recipes.sql
SELECT plan(13);

SELECT set_eq('SELECT table_name, column_name FROM co_edited_columns', $$VALUES ('recipes', 'description'), ('recipe_steps', 'instruction')$$,
  'the generator lists the co-edited columns and none of a conflict table');

CREATE FUNCTION pg_temp.claim(editor UUID, claimed UUID, claimed_kind authz.resource_kind, claimed_table TEXT, claimed_column TEXT, claimed_row UUID)
RETURNS VOID LANGUAGE sql AS $$
  INSERT INTO field_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id,
    table_schema, table_name, column_name, row_namespace_id, row_id)
  SELECT (SELECT authz.caller_namespace()), uuidv7(), organization.namespace_id, organization.id, organization.namespace_id, claimed, claimed_kind, editor,
    'public', claimed_table, claimed_column, organization.namespace_id, claimed_row
  FROM organizations organization
$$;
GRANT EXECUTE ON FUNCTION pg_temp.claim(UUID, UUID, authz.resource_kind, TEXT, TEXT, UUID) TO authenticated;

SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT lives_ok(format('SELECT pg_temp.claim(%L, %L, %L, %L, %L, %L)', :'admin', :'soup', 'ownable', 'recipe_steps', 'instruction', :'season'), 'a writer claims a field of a step');
SELECT lives_ok(format('SELECT pg_temp.claim(%L, %L, %L, %L, %L, %L)', :'admin', :'soup', 'ownable', 'recipe_steps', 'instruction', :'boil'), 'the same writer claims the same column of another step');
SELECT lives_ok(format('SELECT pg_temp.claim(%L, %L, %L, %L, %L, %L)', :'admin', :'soup', 'ownable', 'recipes', 'description', :'soup'), 'a writer claims a field of the recipe itself');
SELECT throws_ok(format('SELECT pg_temp.claim(%L, %L, %L, %L, %L, %L)', :'admin', :'soup', 'ownable', 'recipe_steps', 'instruction', :'season'), '23505', NULL, 'an editor holds one claim on a field');
SELECT throws_ok(format('SELECT pg_temp.claim(%L, %L, %L, %L, %L, %L)', :'admin', :'bread', 'ownable', 'recipe_steps', 'instruction', :'season'),
  '23503', 'the claimed resource holds no such field', 'a claim on a recipe cannot name a step of another recipe');
SELECT throws_ok(format('SELECT pg_temp.claim(%L, %L, %L, %L, %L, %L)', :'admin', :'bread', 'ownable', 'recipes', 'description', :'soup'),
  '23503', 'the claimed resource holds no such field', 'a claim on a recipe cannot name the row of another recipe');
SELECT throws_ok(format('SELECT pg_temp.claim(%L, %L, %L, %L, %L, %L)', :'admin', :'soup', 'ownable', 'parameters', 'unit', :'salt'),
  '23503', 'the claimed resource holds no such field', 'a claim cannot name a table without co-edited columns');
SELECT throws_ok(format('SELECT pg_temp.claim(%L, %L, %L, %L, %L, %L)', :'admin', :'bread', 'ownable', 'recipe_steps', 'duration', :'boil'),
  '23503', 'the claimed resource holds no such field', 'a claim cannot name a column that is not co-edited');
RESET ROLE;

SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT lives_ok(format('SELECT pg_temp.claim(%L, %L, %L, %L, %L, %L)', :'author', :'fork', 'fork', 'recipe_steps', 'instruction', :'season'), 'the creator of a fork claims a field of its copy');
SELECT throws_ok(format('SELECT pg_temp.claim(%L, %L, %L, %L, %L, %L)', :'author', :'soup', 'ownable', 'recipe_steps', 'instruction', :'season'),
  '42501', NULL, 'a reader of a recipe cannot claim its fields');
RESET ROLE;

SELECT pg_temp.act(:'reader');
SET ROLE authenticated;
SELECT is((SELECT count(*) FROM field_claims), 3::BIGINT, 'a reader of a recipe sees the claims on its fields and none on a fork');
RESET ROLE;

SELECT pg_temp.act(:'stranger');
SET ROLE authenticated;
SELECT is_empty('SELECT * FROM field_claims', 'a member without a grant sees no claim');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
