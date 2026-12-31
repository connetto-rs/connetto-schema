\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir setup/recipes.sql
SELECT plan(40);
\set recipient '10000000-0000-7000-8000-000000000003'

-- The rows of a root in every table, without the columns a copy is written under.
CREATE FUNCTION pg_temp.content(root UUID) RETURNS TABLE (table_name TEXT, content JSONB) LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT 'recipes', to_jsonb(held) - '{namespace_id,id,kind}'::TEXT[] FROM recipes held WHERE id = root
  UNION ALL SELECT 'baking_recipes', to_jsonb(held) - '{namespace_id,id}'::TEXT[] FROM baking_recipes held WHERE id = root
  UNION ALL SELECT 'parameters', to_jsonb(held) - '{owner_namespace_id,owner_id,owner_kind}'::TEXT[] FROM parameters held WHERE owner_id = root
  UNION ALL SELECT 'parameter_choices', to_jsonb(held) - '{owner_namespace_id,owner_id,owner_kind}'::TEXT[] FROM parameter_choices held WHERE owner_id = root
  UNION ALL SELECT 'recipe_parameters', to_jsonb(held) - '{recipe_namespace_id,recipe_id,root_kind}'::TEXT[] FROM recipe_parameters held WHERE recipe_id = root
  UNION ALL SELECT 'recipe_steps', to_jsonb(held) - '{recipe_namespace_id,recipe_id,root_kind}'::TEXT[] FROM recipe_steps held WHERE recipe_id = root
  UNION ALL SELECT 'recipe_step_orders', to_jsonb(held) - '{recipe_namespace_id,recipe_id,root_kind}'::TEXT[] FROM recipe_step_orders held WHERE recipe_id = root
  UNION ALL SELECT 'recipe_step_recipes', to_jsonb(held) - '{recipe_namespace_id,recipe_id,root_kind}'::TEXT[] FROM recipe_step_recipes held WHERE recipe_id = root
$$;

-- Forks. The author holds one open fork from the setup.
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT fork_recipes(%L, %L, 1)', :'namespace', :'soup'), '53400', NULL, 'a creator at the cap forks nothing');
SELECT throws_ok(format('SELECT fork_recipes(%L, %L, NULL)', :'namespace', :'soup'), '53400', NULL, 'a missing cap admits no fork');
SELECT namespace_id AS new_namespace, id AS new_fork FROM fork_recipes(:'namespace', :'soup', 2) \gset
RESET ROLE;
SELECT is(:'new_namespace'::uuid, :'author_namespace'::uuid, 'a fork is minted in its creator''s namespace');
SELECT bag_eq(format('SELECT * FROM pg_temp.content(%L)', :'new_fork'), format('SELECT * FROM pg_temp.content(%L)', :'soup'), 'a fork holds every row of its live root');
SELECT id AS new_base FROM savepoints WHERE fork_id = :'new_fork' AND number = 1 \gset
SELECT bag_eq(format('SELECT * FROM pg_temp.content(%L)', :'new_base'), format('SELECT * FROM pg_temp.content(%L)', :'soup'), 'a fork''s first savepoint holds the live root it was made from');
SELECT results_eq(format('SELECT created_by_id, created_by_installation_id, (SELECT role::TEXT FROM user_grants WHERE resource_id = %1$L) FROM resources WHERE id = %1$L', :'new_fork'),
  format('VALUES (%L::uuid, NULL::uuid, %L)', :'author', 'admin'), 'a fork names its creator, who administers it');
UPDATE resources SET archived_at = now() WHERE id = :'fork';
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT fork_recipes(%L, %L, 2)', :'namespace', :'soup'), '53400', NULL, 'an archived fork keeps its place under the cap');
RESET ROLE;
UPDATE resources SET archived_at = NULL WHERE id = :'fork';
SELECT pg_temp.act(:'stranger');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT fork_recipes(%L, %L, 9)', :'namespace', :'soup'), 'P0002', format('no ownable %s is readable', :'soup'), 'a live root the caller cannot read is refused');
SELECT throws_ok(format('SELECT fork_recipes(%L, %L, 9)', :'namespace', :'fork'), 'P0002', format('no ownable %s is readable', :'fork'), 'a fork is refused like a missing live root');
RESET ROLE;
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT fork_recipes(%L, %L, 9)', :'namespace', :'kitchen'), 'P0002', NULL, 'an ownable of another table is refused');
RESET ROLE;
UPDATE resources SET archived_at = now() WHERE id = :'soup';
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT fork_recipes(%L, %L, 9)', :'namespace', :'soup'), '55000', NULL, 'an archived live root forks nothing');
RESET ROLE;
UPDATE resources SET archived_at = NULL WHERE id = :'soup';

-- Submission.
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT submit_recipes(%L, %L, %L, %L, %L)', :'new_namespace', :'new_fork', '{}', '{}', '{}'), '22023', NULL, 'the first submission names a recipient');
SELECT throws_ok(format('SELECT submit_recipes(%L, %L, %L, %L, %L)', :'new_namespace', :'new_fork', '{' || gen_random_uuid() || '}', '{}', '{}'), '23503', NULL,
  'a recipient the caller cannot see is refused');
SELECT throws_ok(format('SELECT submit_recipes(%L, %L, %L, (SELECT array_agg(namespace_id) FROM grantees WHERE kind = %L), (SELECT array_agg(id) FROM grantees WHERE kind = %L))',
  :'new_namespace', :'new_fork', '{}', 'signed_in', 'signed_in'), '22023', NULL, 'an audience receives no submission');
SELECT id AS first_proposal FROM submit_recipes(:'new_namespace', :'new_fork', ARRAY[:'recipient', :'recipient', :'author']::uuid[], '{}', '{}') \gset
RESET ROLE;
SELECT bag_eq(format('SELECT * FROM pg_temp.content(%L)', :'first_proposal'), format('SELECT * FROM pg_temp.content(%L)', :'new_fork'), 'a proposal holds every row of its fork');
SELECT results_eq(format('SELECT number, savepoint_id FROM proposals WHERE id = %L', :'first_proposal'), format('VALUES (1::bigint, %L::uuid)', :'new_base'),
  'the first proposal names the fork''s newest savepoint');
SELECT submission_id AS new_submission FROM proposals WHERE id = :'first_proposal' \gset
SELECT set_eq(format('SELECT user_id, role::TEXT FROM user_grants WHERE resource_id = %L', :'new_submission'),
  format('VALUES (%L::uuid, %L), (%L, %L)', :'recipient', 'reader', :'author', 'reader'), 'each recipient reads the submission, the submitter among them');
INSERT INTO recipes_conflicts (namespace_id, id, organization_namespace_id, organization_id, base_present, live_present, fork_present)
VALUES (:'new_namespace', :'new_fork', :'namespace', :'organization', TRUE, TRUE, TRUE);
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT submit_recipes(%L, %L, %L, %L, %L)', :'new_namespace', :'new_fork', '{}', '{}', '{}'), '55000', format('fork %s holds conflicts', :'new_fork'),
  'a fork with a conflict is not submitted');
DELETE FROM recipes_conflicts WHERE id = :'new_fork';
SELECT throws_ok(format('SELECT submit_recipes(%L, %L, %L, %L, %L)', :'new_namespace', :'new_fork', '{' || :'recipient' || '}', '{}', '{}'), '22023', NULL,
  'a later submission names no recipient');
UPDATE recipes SET name = 'broth' WHERE id = :'new_fork';
SELECT id AS second_proposal FROM submit_recipes(:'new_namespace', :'new_fork', '{}', '{}', '{}') \gset
SELECT set_eq(format('SELECT number, name FROM proposals JOIN recipes USING (namespace_id, id) WHERE proposals.fork_id = %L', :'new_fork'),
  $$VALUES (1::bigint, 'soup'), (2, 'broth')$$, 'a resubmission adds a proposal beside the earlier one');
RESET ROLE;
SELECT pg_temp.act(:'stranger');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT submit_recipes(%L, %L, %L, %L, %L)', :'new_namespace', :'new_fork', '{}', '{}', '{}'), 'P0002', NULL, 'a private fork is refused like a missing one');
SELECT throws_ok(format('SELECT dismiss_recipes(%L, %L)', :'new_namespace', :'second_proposal'), 'P0002', NULL, 'a private proposal is refused like a missing one');
RESET ROLE;
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
VALUES (:'new_namespace', :'new_fork', 'fork', :'namespace', :'organization', :'stranger', 'writer'),
  (:'namespace', :'soup', 'ownable', :'namespace', :'organization', :'stranger', 'reader');
SELECT pg_temp.act(:'stranger');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT submit_recipes(%L, %L, %L, %L, %L)', :'new_namespace', :'new_fork', '{}', '{}', '{}'), '42501', NULL, 'a fork''s writer submits nothing');
SELECT throws_ok(format('SELECT withdraw_recipes(%L, %L)', :'new_namespace', :'new_fork'), '42501', NULL, 'a fork''s writer withdraws nothing');
SELECT throws_ok(format('SELECT dismiss_recipes(%L, %L)', :'new_namespace', :'second_proposal'), '42501', NULL, 'a grant on the fork alone decides no proposal');
RESET ROLE;

-- Dismissal.
SELECT pg_temp.act(:'recipient');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT dismiss_recipes(%L, %L)', :'new_namespace', :'first_proposal'), '55000', NULL, 'an older proposal is not decided');
SELECT lives_ok(format('SELECT dismiss_recipes(%L, %L)', :'new_namespace', :'second_proposal'), 'a recipient dismisses the newest proposal');
SELECT throws_ok(format('SELECT dismiss_recipes(%L, %L)', :'new_namespace', :'second_proposal'), 'P0002', NULL, 'a submission is decided once');
RESET ROLE;
SELECT results_eq(format('SELECT outcome::TEXT, decided_by_id, proposal_id FROM submission_decisions WHERE id = %L', :'new_submission'),
  format('VALUES (%L, %L::uuid, %L::uuid)', 'dismissed', :'recipient', :'second_proposal'), 'a dismissal records its decider and proposal');
SELECT is_empty(format('SELECT 1 FROM recipes WHERE id IN (%L, %L)', :'first_proposal', :'second_proposal'), 'closing deletes every proposal');
SELECT isnt_empty(format('SELECT 1 FROM recipes WHERE id = %L', :'new_base'), 'closing keeps the fork''s base');
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT submit_recipes(%L, %L, %L, %L, %L)', :'new_namespace', :'new_fork', '{}', '{}', '{}'), '55000', NULL, 'a decided fork is not submitted again');
SELECT throws_ok(format('SELECT withdraw_recipes(%L, %L)', :'new_namespace', :'new_fork'), '55000', NULL, 'a decided submission is not withdrawn');
SELECT lives_ok(format('SELECT fork_recipes(%L, %L, 2)', :'namespace', :'soup'), 'a decided fork frees its place under the cap');

-- Withdrawal, which an archived fork still allows.
RESET ROLE;
UPDATE resources SET archived_at = now() WHERE id = :'fork';
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT submit_recipes(%L, %L, %L, %L, %L)', :'namespace', :'fork', '{}', '{}', '{}'), '55000', NULL, 'an archived fork is not submitted');
SELECT lives_ok(format('SELECT withdraw_recipes(%L, %L)', :'namespace', :'fork'), 'a fork''s admin withdraws its open submission');
RESET ROLE;
SELECT results_eq(format('SELECT outcome::TEXT, decided_by_id FROM submission_decisions WHERE id = %L', :'submission'),
  format('VALUES (%L, %L::uuid)', 'withdrawn', :'author'), 'a withdrawal records its admin');

-- Completeness and access.
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT namespace_id AS empty_namespace, id AS empty_fork FROM fork_recipes(:'namespace', :'soup', 9) \gset
DELETE FROM recipe_steps WHERE recipe_id = :'empty_fork';
SELECT throws_ok(format('SELECT submit_recipes(%L, %L, %L, %L, %L)', :'empty_namespace', :'empty_fork', '{' || :'recipient' || '}', '{}', '{}'), '23514', NULL,
  'a fork its freeze check refuses is not submitted');
SELECT throws_ok('SELECT authz_private.open_proposal(NULL)', '42501', NULL, 'no client calls a step of a request itself');
RESET ROLE;
DELETE FROM user_grants WHERE resource_id = :'soup' AND user_id = :'author';
SELECT pg_temp.act(:'author');
SET ROLE authenticated;
SELECT throws_ok(format('SELECT withdraw_recipes(%L, %L)', :'empty_namespace', :'empty_fork'), 'P0002', NULL, 'a fork''s admin who lost the live root is refused');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
