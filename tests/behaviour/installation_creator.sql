\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(4);
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name)
SELECT namespace_id, '80000000-0000-7000-8000-000000000001', namespace_id, id, 'creator' FROM organizations;
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
SELECT namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
SELECT namespace_id, '90000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind)
SELECT namespace_id, '40000000-0000-7000-8000-000000000001', 'project', namespace_id, id, namespace_id, id, 'organization' FROM organizations;
SET CONSTRAINTS ALL IMMEDIATE;
SELECT lives_ok($query$
  INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_installation_namespace_id, created_by_installation_id)
  SELECT owned_namespace_id, '50000000-0000-7000-8000-000000000001', 'ownable', organization_namespace_id, organization_id, organization_namespace_id, '40000000-0000-7000-8000-000000000001', 'project', namespace_id, id FROM app_installations
$query$, 'an installation can be the sole ownable creator');
SELECT lives_ok($query$UPDATE resources SET created_by_id = '10000000-0000-7000-8000-000000000001' WHERE kind = 'ownable'$query$, 'an ownable names both the user and the installation acting for it');
SELECT lives_ok($query$UPDATE resources SET created_by_installation_id = '90000000-0000-7000-8000-000000000099' WHERE kind = 'ownable'$query$, 'attribution can name an installation that no longer exists');
SELECT throws_ok($query$UPDATE resources SET created_by_id = NULL, created_by_installation_namespace_id = NULL, created_by_installation_id = NULL WHERE kind = 'ownable'$query$, '23514', NULL, 'an ownable always identifies its creator');
SELECT * FROM finish();
ROLLBACK;
