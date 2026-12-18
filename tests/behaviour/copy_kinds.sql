\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(15);
\set creator '10000000-0000-7000-8000-000000000001'
\set organization '20000000-0000-7000-8000-000000000001'
\set project '40000000-0000-7000-8000-000000000001'
\set ownable '50000000-0000-7000-8000-000000000001'
\set fork '60000000-0000-7000-8000-000000000001'
\set submission '60000000-0000-7000-8000-000000000002'
\set installation '90000000-0000-7000-8000-000000000001'
SELECT pg_temp.provision(:'creator');
SELECT pg_temp.namespace_of(:'creator') AS namespace \gset
SELECT pg_temp.act(:'creator');
SELECT pg_temp.found_organization(:'namespace', :'organization');
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind)
VALUES (:'namespace', :'project', 'project', :'namespace', :'organization', :'namespace', :'organization', 'organization');
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
VALUES (:'namespace', :'ownable', 'ownable', :'namespace', :'organization', :'namespace', :'project', 'project', :'creator');
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name)
VALUES (:'namespace', '80000000-0000-7000-8000-000000000001', :'namespace', :'organization', 'copies');
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
SELECT namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
SELECT namespace_id, :'installation', namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
SET CONSTRAINTS ALL IMMEDIATE;
PREPARE place (UUID, authz.resource_kind, UUID, authz.resource_kind, UUID) AS
  INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), $1, $2, pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'),
    '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), $3, $4, $5);

SELECT lives_ok(format('EXECUTE place(%L, ''fork'', %L, ''ownable'', %L)', :'fork', :'ownable', :'creator'), 'a fork sits under an ownable and names its creator');
SELECT lives_ok(format('EXECUTE place(%L, ''savepoint'', %L, ''fork'', NULL)', '60000000-0000-7000-8000-000000000003', :'fork'), 'a savepoint sits under a fork');
SELECT lives_ok(format('EXECUTE place(%L, ''submission'', %L, ''fork'', NULL)', :'submission', :'fork'), 'a submission sits under a fork');
SELECT lives_ok(format('EXECUTE place(%L, ''proposal'', %L, ''submission'', NULL)', '60000000-0000-7000-8000-000000000004', :'submission'), 'a proposal sits under a submission');
SELECT lives_ok(format('EXECUTE place(%L, ''revision'', %L, ''ownable'', NULL)', '60000000-0000-7000-8000-000000000005', :'ownable'), 'a revision sits under an ownable');
SELECT throws_ok(format('EXECUTE place(%L, ''fork'', %L, ''project'', %L)', '60000000-0000-7000-8000-000000000006', :'project', :'creator'), '23514', NULL, 'a fork never sits under a project');
SELECT throws_ok(format('EXECUTE place(%L, ''fork'', %L, ''fork'', %L)', '60000000-0000-7000-8000-000000000006', :'fork', :'creator'), '23514', NULL, 'a fork never sits under another fork');
SELECT throws_ok(format('EXECUTE place(%L, ''savepoint'', %L, ''ownable'', NULL)', '60000000-0000-7000-8000-000000000006', :'ownable'), '23514', NULL, 'a savepoint never sits under a live root');
SELECT throws_ok(format('EXECUTE place(%L, ''proposal'', %L, ''fork'', NULL)', '60000000-0000-7000-8000-000000000006', :'fork'), '23514', NULL, 'a proposal never sits outside a submission');
SELECT throws_ok(format('EXECUTE place(%L, ''submission'', %L, ''ownable'', NULL)', '60000000-0000-7000-8000-000000000006', :'ownable'), '23514', NULL, 'a submission never sits under a live root');
SELECT throws_ok(format('EXECUTE place(%L, ''fork'', %L, ''ownable'', NULL)', '60000000-0000-7000-8000-000000000006', :'ownable'), '23514', NULL, 'a fork always identifies its creator');
SELECT throws_ok(format('EXECUTE place(%L, ''revision'', %L, ''ownable'', %L)', '60000000-0000-7000-8000-000000000006', :'ownable', :'creator'), '23514', NULL, 'a revision names no creator');

SELECT throws_ok(format('INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role) VALUES (%L, %L, %L, %L, ''fork'', ''admin'')', :'namespace', :'installation', :'namespace', :'organization'),
  '23514', NULL, 'an installation cap never names a copy kind');
SELECT set_config('app.bot_list', 'resources:read,resources:propose', true);
SELECT ok(authz_private.list_allows('bot_installation', 'resources', 'propose'), 'a bot list grants propose');
SELECT ok(authz_private.list_allows('bot_installation', 'resources', 'read'), 'a propose entry leaves the rest of the bot list valid');
SELECT * FROM finish();
ROLLBACK;
