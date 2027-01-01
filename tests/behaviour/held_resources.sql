\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT no_plan();

-- User 1 founds the organization, user 2 administers its two projects, and the app administers the first.
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.create_child_resource('40000000-0000-7000-8000-000000000001', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001'), pg_temp.create_child_resource('40000000-0000-7000-8000-000000000002', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_ownable('50000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_ownable('50000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000001');
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'admin'),
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000002', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'admin');
RESET ROLE;
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '70000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'editor');
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
  SELECT namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
  SELECT namespace_id, '80000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role)
  SELECT namespace_id, id, organization_namespace_id, organization_id, kinds.kind, kinds.max_role
  FROM app_installations CROSS JOIN (VALUES ('organization'::authz.resource_kind, 'reader'::authz.role), ('project', 'admin'), ('ownable', 'admin')) kinds (kind, max_role);
INSERT INTO grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role)
  SELECT namespace_id, '40000000-0000-7000-8000-000000000001', 'project', organization_namespace_id, organization_id, namespace_id, id, 'installation', 'admin' FROM app_installations;
INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id)
  SELECT '10000000-0000-7000-8000-000000000002', namespace_id, id, organization_namespace_id, organization_id FROM app_installations;
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '60000000-0000-7000-8000-000000000001', 'fork', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000002');
-- User 2 holds both ownables, user 1 only shows on the first, and the app holds the fork of user 2.
INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'b0000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000002', NULL, NULL, TRUE),
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'b0000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000002', 'ownable', '10000000-0000-7000-8000-000000000002', NULL, NULL, TRUE),
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'b0000000-0000-7000-8000-000000000003', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000001', NULL, NULL, FALSE),
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'b0000000-0000-7000-8000-000000000004', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '60000000-0000-7000-8000-000000000001', 'fork', '10000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', TRUE);
SET CONSTRAINTS ALL IMMEDIATE;


RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT throws_ok($query$UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '50000000-0000-7000-8000-000000000001'$query$, '55006', 'another editor holds this resource', 'an admin cannot archive an ownable another editor holds');
SELECT throws_ok($query$UPDATE resources SET parent_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), parent_id = '40000000-0000-7000-8000-000000000002' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '50000000-0000-7000-8000-000000000001'$query$, '55006', 'another editor holds this resource', 'an admin cannot move an ownable another editor holds');
SELECT throws_ok($query$DELETE FROM resources WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '50000000-0000-7000-8000-000000000001'$query$, '55006', 'another editor holds this resource', 'an admin cannot delete an ownable another editor holds');
SELECT isnt_empty($query$UPDATE resources SET writers_can_share = NOT writers_can_share WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '50000000-0000-7000-8000-000000000001' RETURNING 1$query$, 'an admin changes who shares a held ownable');
SELECT lives_ok($query$INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'admin')$query$, 'an admin grants a role on a held ownable');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT isnt_empty($query$UPDATE resources SET parent_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), parent_id = '40000000-0000-7000-8000-000000000002' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '50000000-0000-7000-8000-000000000001' RETURNING 1$query$, 'the holder moves the ownable');
SELECT isnt_empty($query$UPDATE resources SET parent_namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), parent_id = '40000000-0000-7000-8000-000000000001' WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '50000000-0000-7000-8000-000000000001' RETURNING 1$query$, 'the holder moves the ownable back');
SELECT isnt_empty($query$UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '50000000-0000-7000-8000-000000000001' RETURNING 1$query$, 'the holder archives the ownable');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT throws_ok($query$UPDATE resources SET archived_at = NULL WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '50000000-0000-7000-8000-000000000001'$query$, '55006', 'another editor holds this resource', 'an admin cannot restore an ownable another editor holds');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT isnt_empty($query$UPDATE resources SET archived_at = NULL WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '50000000-0000-7000-8000-000000000001' RETURNING 1$query$, 'the holder restores the ownable');
SELECT throws_ok($query$DELETE FROM resources WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '60000000-0000-7000-8000-000000000001'$query$, '55006', 'another editor holds this resource', 'a user cannot delete a fork the app acting for that user holds');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, false), set_config('app.installation_id', '80000000-0000-7000-8000-000000000001', false),
  set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, false), set_config('app.app_id', '70000000-0000-7000-8000-000000000001', false),
  set_config('app.bot_list', 'resources:read,resources:update,resources:delete', false);
SET ROLE delegated;
SELECT is((SELECT count(*) FROM edit_claims), 0::BIGINT, 'the app does not read the claims');
SELECT throws_ok($query$UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '50000000-0000-7000-8000-000000000001'$query$, '55006', 'another editor holds this resource', 'an app acting for the holder cannot archive the ownable');
SELECT throws_ok($query$DELETE FROM resources WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '50000000-0000-7000-8000-000000000001'$query$, '55006', 'another editor holds this resource', 'an app acting for the holder cannot delete the ownable');

RESET ROLE;
SELECT pg_temp.act('80000000-0000-7000-8000-000000000001');
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, false), set_config('app.installation_id', '80000000-0000-7000-8000-000000000001', false),
  set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, false), set_config('app.app_id', '70000000-0000-7000-8000-000000000001', false),
  set_config('app.bot_list', 'resources:read,resources:update,resources:delete', false);
SET ROLE bot_installation;
SELECT throws_ok($query$UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '50000000-0000-7000-8000-000000000001'$query$, '55006', 'another editor holds this resource', 'an installation cannot archive an ownable a user holds');
SELECT throws_ok($query$DELETE FROM resources WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '50000000-0000-7000-8000-000000000001'$query$, '55006', 'another editor holds this resource', 'an installation cannot delete an ownable a user holds');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SELECT isnt_empty($query$UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '50000000-0000-7000-8000-000000000001' RETURNING 1$query$, 'a role that is no caller archives a held ownable');
SELECT isnt_empty($query$UPDATE resources SET archived_at = NULL WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '50000000-0000-7000-8000-000000000001' RETURNING 1$query$, 'a role that is no caller restores a held ownable');

SET session_replication_role = replica;
UPDATE edit_claims SET expires_at = now() - interval '1 second' WHERE id = 'b0000000-0000-7000-8000-000000000001';
SET session_replication_role = origin;
SET ROLE authenticated;
SELECT isnt_empty($query$UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '50000000-0000-7000-8000-000000000001' RETURNING 1$query$, 'an admin archives an ownable whose claim expired');
SELECT isnt_empty($query$UPDATE resources SET archived_at = NULL WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '50000000-0000-7000-8000-000000000001' RETURNING 1$query$, 'an admin restores an ownable whose claim expired');

RESET ROLE;
SET session_replication_role = replica;
UPDATE edit_claims SET expires_at = now() + interval '1 minute' WHERE id = 'b0000000-0000-7000-8000-000000000001';
SET session_replication_role = origin;
SET ROLE authenticated;
SELECT isnt_empty($query$UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000001' RETURNING 1$query$, 'an admin archives a project holding a held ownable');
SELECT isnt_empty($query$UPDATE resources SET archived_at = NULL WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000001' RETURNING 1$query$, 'an admin restores a project holding a held ownable');
SELECT isnt_empty($query$DELETE FROM resources WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000001' RETURNING 1$query$, 'an admin deletes a project holding a held ownable');
SELECT isnt_empty($query$DELETE FROM organizations WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '20000000-0000-7000-8000-000000000001' RETURNING 1$query$, 'an admin deletes an organization holding a held ownable');

RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
SELECT is((SELECT count(*) FROM resources), 0::BIGINT, 'the held ownables go with what holds them');
SELECT is((SELECT count(*) FROM edit_claims), 0::BIGINT, 'the claims go with their ownables');

SELECT * FROM finish();
ROLLBACK;
