\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir setup/recipes.sql
SELECT plan(4);
\set sugar 'a0000000-0000-7000-8000-000000000002'

-- The live recipe points a choice at a parameter the fork deleted.
SELECT pg_temp.act(:'admin');
SET ROLE authenticated;
INSERT INTO parameters (owner_namespace_id, owner_id, namespace_id, id, organization_namespace_id, organization_id, unit)
VALUES (:'namespace', :'soup', :'namespace', :'sugar', :'namespace', :'organization', 'spoon');
SELECT pg_temp.act(:'author');
SELECT fork_namespace_id, fork_id FROM fork_recipes(:'namespace', :'soup', 9) fork (fork_namespace_id, fork_id) \gset
DELETE FROM parameters WHERE owner_id = :'fork_id' AND id = :'sugar';
SELECT pg_temp.act(:'admin');
UPDATE parameter_choices SET parameter_id = :'sugar' WHERE owner_id = :'soup' AND id = :'fine';
SELECT pg_temp.act(:'author');
SELECT lives_ok(format('SELECT refresh_recipes(%L, %L)', :'fork_namespace_id', :'fork_id'), 'a fork that deleted a parameter a live choice moved to is refreshed');
RESET ROLE;
SELECT results_eq(format('SELECT parameter_id FROM parameter_choices WHERE owner_id = %L AND id = %L', :'fork_id', :'fine'), format('VALUES (%L::uuid)', :'salt'),
  'the choice keeps the parameter of the fork');
SELECT results_eq(format('SELECT id, base_present, live_present, fork_present FROM parameters_conflicts WHERE owner_id = %L', :'fork_id'),
  format('VALUES (%L::uuid, TRUE, TRUE, FALSE)', :'sugar'), 'the deleted parameter becomes a conflict');
SELECT is_empty(format('SELECT 1 FROM parameter_choices_conflicts WHERE owner_id = %L', :'fork_id'), 'and the choice does not');

SELECT * FROM finish();
ROLLBACK;
