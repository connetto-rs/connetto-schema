\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(10);

-- User 1 founds organization 1. User 3 founds organization 2, adds users 2 and 4, puts user 2 in team 2 and installs
-- installation 2 there with a folder permission and the optional resources table. User 1 then names team 2 and
-- installation 2 under organization 1, for a key organization 2 holds and for one it does not.
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000003', '10000000-0000-7000-8000-000000000004');
SELECT pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AS first_namespace,
       pg_temp.namespace_of('10000000-0000-7000-8000-000000000003') AS second_namespace \gset
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(:'first_namespace', '20000000-0000-7000-8000-000000000001');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000003');
SET ROLE authenticated;
SELECT pg_temp.found_organization(:'second_namespace', '20000000-0000-7000-8000-000000000002');
SELECT pg_temp.add_member(:'second_namespace', '20000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.add_member(:'second_namespace', '20000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000004');
INSERT INTO teams (namespace_id, id, organization_namespace_id, organization_id)
VALUES (:'second_namespace', '30000000-0000-7000-8000-000000000002', :'second_namespace', '20000000-0000-7000-8000-000000000002');
INSERT INTO team_members (team_namespace_id, team_id, organization_namespace_id, organization_id, user_id, team_role)
VALUES (:'second_namespace', '30000000-0000-7000-8000-000000000002', :'second_namespace', '20000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000002', 'member');
RESET ROLE;
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name)
VALUES (:'second_namespace', '80000000-0000-7000-8000-000000000002', :'second_namespace', '20000000-0000-7000-8000-000000000002', 'probed');
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
SELECT namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO app_list_entries (app_namespace_id, app_id, organization_namespace_id, organization_id, version, table_name, verb, optional)
SELECT app_namespace_id, app_id, organization_namespace_id, organization_id, version, 'resources', 'read', true FROM app_list_versions;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
VALUES (:'second_namespace', '90000000-0000-7000-8000-000000000002', :'second_namespace', '80000000-0000-7000-8000-000000000002', :'second_namespace', '20000000-0000-7000-8000-000000000002', 1);
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role)
SELECT namespace_id, id, organization_namespace_id, organization_id, 'folder', 'reader' FROM app_installations;
INSERT INTO installation_optional_tables (installation_namespace_id, installation_id, organization_namespace_id, organization_id, table_name)
SELECT namespace_id, id, organization_namespace_id, organization_id, 'resources' FROM app_installations;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT throws_ok(format($query$INSERT INTO team_members (team_namespace_id, team_id, organization_namespace_id, organization_id, user_id, team_role)
    VALUES (%L, '30000000-0000-7000-8000-000000000002', %L, '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'member')$query$, :'second_namespace', :'first_namespace'),
  '23503', 'a team member names no team of its organization', 'an admin naming a foreign team member under its own organization is refused before the key check');
SELECT throws_ok(format($query$INSERT INTO team_members (team_namespace_id, team_id, organization_namespace_id, organization_id, user_id, team_role)
    VALUES (%L, '30000000-0000-7000-8000-000000000002', %L, '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000004', 'member')$query$, :'second_namespace', :'first_namespace'),
  '23503', 'a team member names no team of its organization', 'an admin naming a foreign team non-member under its own organization is refused alike');
SELECT throws_ok(format($query$INSERT INTO team_members (team_namespace_id, team_id, organization_namespace_id, organization_id, user_id, team_role)
    VALUES (%L, '30000000-0000-7000-8000-000000000002', %L, '20000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000004', 'member')$query$, :'second_namespace', :'second_namespace'),
  '23503', 'a team member names no team of its organization', 'an admin naming a hidden team under that team''s organization learns nothing of it');
SELECT throws_ok(format($query$INSERT INTO team_members (team_namespace_id, team_id, organization_namespace_id, organization_id, user_id, team_role)
    VALUES (%L, '30000000-0000-7000-8000-000000000009', %L, '20000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000004', 'member')$query$, :'second_namespace', :'second_namespace'),
  '23503', 'a team member names no team of its organization', 'an admin naming a missing team under that organization is refused alike');
SELECT throws_ok(format($query$INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role)
    VALUES (%L, '90000000-0000-7000-8000-000000000002', %L, '20000000-0000-7000-8000-000000000001', 'folder', 'reader')$query$, :'second_namespace', :'first_namespace'),
  '42501', NULL, 'an admin naming a held foreign installation permission is refused by the policy');
SELECT throws_ok(format($query$INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role)
    VALUES (%L, '90000000-0000-7000-8000-000000000002', %L, '20000000-0000-7000-8000-000000000001', 'project', 'reader')$query$, :'second_namespace', :'first_namespace'),
  '42501', NULL, 'an admin naming an absent foreign installation permission is refused alike');
SELECT throws_ok(format($query$INSERT INTO installation_optional_tables (installation_namespace_id, installation_id, organization_namespace_id, organization_id, table_name)
    VALUES (%L, '90000000-0000-7000-8000-000000000002', %L, '20000000-0000-7000-8000-000000000001', 'resources')$query$, :'second_namespace', :'first_namespace'),
  '42501', NULL, 'an admin naming a held foreign optional table is refused by the policy');
SELECT throws_ok(format($query$INSERT INTO installation_optional_tables (installation_namespace_id, installation_id, organization_namespace_id, organization_id, table_name)
    VALUES (%L, '90000000-0000-7000-8000-000000000002', %L, '20000000-0000-7000-8000-000000000001', 'grants')$query$, :'second_namespace', :'first_namespace'),
  '42501', NULL, 'an admin naming an absent foreign optional table is refused alike');
RESET ROLE;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000003');
SET ROLE authenticated;
SELECT lives_ok(format($query$INSERT INTO team_members (team_namespace_id, team_id, organization_namespace_id, organization_id, user_id, team_role)
    VALUES (%L, '30000000-0000-7000-8000-000000000002', %L, '20000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000004', 'member')$query$, :'second_namespace', :'second_namespace'),
  'the organization admin adds a member to its own team');
SELECT lives_ok(format($query$INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role)
    VALUES (%L, '90000000-0000-7000-8000-000000000002', %L, '20000000-0000-7000-8000-000000000002', 'project', 'reader')$query$, :'second_namespace', :'second_namespace'),
  'the organization admin caps its own installation');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
