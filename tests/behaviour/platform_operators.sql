\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(3);

SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;

INSERT INTO platform_operators (id) VALUES ('10000000-0000-7000-8000-000000000002');
    SELECT set_config('app.user_id', '10000000-0000-7000-8000-000000000002', true);
    SET LOCAL ROLE authenticated;
SELECT results_eq($query$SELECT id FROM platform_operators$query$, $expected$VALUES ('10000000-0000-7000-8000-000000000002'::uuid)$expected$, 'platform operator reads their own operator row');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT is_empty($query$SELECT * FROM platform_operators$query$, 'platform operator rows are hidden from other users');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, true);
SELECT set_config('app.installation_id', '90000000-0000-7000-8000-000000000099', true);
RESET ROLE;
SET ROLE delegated;
SELECT throws_ok($query$SELECT * FROM platform_operators$query$, '42501', NULL, 'platform operator rows are hidden from installations acting for an operator');

SET CONSTRAINTS ALL IMMEDIATE;
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
