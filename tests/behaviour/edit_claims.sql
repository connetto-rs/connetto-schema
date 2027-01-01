\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT no_plan();

-- User 1 founds the organization, user 2 writes and user 3 reads its project, user 4 founds another organization.
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000003', '10000000-0000-7000-8000-000000000004');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000004');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000004'), '20000000-0000-7000-8000-000000000004');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002'), pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000003');
SELECT pg_temp.create_child_resource('40000000-0000-7000-8000-000000000001', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_ownable('50000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_ownable('50000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001');
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'writer'),
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000003', 'reader');
RESET ROLE;
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '70000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'editor');
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
  SELECT namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
  SELECT namespace_id, '80000000-0000-7000-8000-000000000001', namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role)
  SELECT namespace_id, id, organization_namespace_id, organization_id, kinds.kind, kinds.max_role
  FROM app_installations CROSS JOIN (VALUES ('organization'::authz.resource_kind, 'reader'::authz.role), ('project', 'writer'), ('ownable', 'writer')) kinds (kind, max_role);
INSERT INTO grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role)
  SELECT namespace_id, '40000000-0000-7000-8000-000000000001', 'project', organization_namespace_id, organization_id, namespace_id, id, 'installation', 'writer'
  FROM app_installations;
INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id)
  SELECT '10000000-0000-7000-8000-000000000002', namespace_id, id, organization_namespace_id, organization_id FROM app_installations;
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '60000000-0000-7000-8000-000000000001', 'fork', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000002');
SET CONSTRAINTS ALL IMMEDIATE;

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT lives_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000002', NULL, NULL, TRUE)
$query$, 'a writer claims an ownable');
SELECT is((SELECT expires_at - started_at FROM edit_claims WHERE id = 'b0000000-0000-7000-8000-000000000001'), interval '60 seconds', 'the database sets a lease of 60 seconds');
SELECT throws_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000002', NULL, NULL, FALSE)
$query$, '23505', NULL, 'an editor holds one claim on a resource');
SELECT throws_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000003', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000002', 'ownable', '10000000-0000-7000-8000-000000000001', NULL, NULL, TRUE)
$query$, '42501', NULL, 'a writer cannot claim as another user');
SELECT throws_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000003', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000002', 'ownable', '10000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', TRUE)
$query$, '42501', NULL, 'a user cannot claim as an installation');
SELECT throws_ok($query$
  INSERT INTO edit_claims (namespace_id, id, expires_at) VALUES ((SELECT authz.caller_namespace()), gen_random_uuid(), now() + interval '1 year')
$query$, '42501', NULL, 'an editor cannot choose the lease of a new claim');
SELECT throws_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000003', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001', 'project', '10000000-0000-7000-8000-000000000002', NULL, NULL, TRUE)
$query$, '23514', NULL, 'a project cannot be claimed');
SELECT throws_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000003', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000002', NULL, NULL, TRUE)
$query$, '23503', 'the row names no resource of its organization and kind', 'a claim names its resource under its own kind');
SELECT lives_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000020', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '60000000-0000-7000-8000-000000000001', 'fork', '10000000-0000-7000-8000-000000000002', TRUE)
$query$, 'the author of a fork claims it');
SELECT isnt_empty($query$DELETE FROM edit_claims WHERE id = 'b0000000-0000-7000-8000-000000000020' RETURNING 1$query$, 'the author of a fork releases it');
SELECT isnt_empty($query$UPDATE edit_claims SET expires_at = now() + interval '1 year' WHERE id = 'b0000000-0000-7000-8000-000000000001' RETURNING 1$query$, 'an editor refreshes a claim');
SELECT is((SELECT expires_at FROM edit_claims WHERE id = 'b0000000-0000-7000-8000-000000000001'), now() + interval '60 seconds', 'a refresh gives the lease of the database, whatever the editor asks');
SELECT throws_ok($query$
  UPDATE edit_claims SET holding = FALSE WHERE id = 'b0000000-0000-7000-8000-000000000001'
$query$, '42501', NULL, 'an editor changes nothing of a claim but its lease');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000003');
SET ROLE authenticated;
SELECT is((SELECT count(*) FROM edit_claims WHERE id = 'b0000000-0000-7000-8000-000000000001'), 1::BIGINT, 'a reader of the ownable sees who edits it');
SELECT throws_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000021', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '60000000-0000-7000-8000-000000000001', 'fork', '10000000-0000-7000-8000-000000000003', TRUE)
$query$, '23503', 'the row names no resource of its organization and kind', 'a reader of the ownable cannot claim the fork of another');
SELECT throws_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000004', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000003', NULL, NULL, FALSE)
$query$, '42501', NULL, 'a reader cannot claim an ownable');
SELECT is_empty($query$DELETE FROM edit_claims WHERE id = 'b0000000-0000-7000-8000-000000000001' RETURNING 1$query$, 'a reader cannot release the claim of another');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000004');
SET ROLE authenticated;
SELECT is((SELECT count(*) FROM edit_claims), 0::BIGINT, 'a stranger sees no claim');
SELECT throws_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000005', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000004', NULL, NULL, TRUE)
$query$, '23503', 'the row names no resource of its organization and kind', 'a stranger naming a claimed ownable learns nothing of it');
SELECT throws_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000005', pg_temp.namespace_of('10000000-0000-7000-8000-000000000004'), '20000000-0000-7000-8000-000000000004', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000004', NULL, NULL, TRUE)
$query$, '23503', 'the row names no resource of its organization and kind', 'a stranger naming a claimed ownable under its own organization learns nothing of it');
SELECT throws_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000005', pg_temp.namespace_of('10000000-0000-7000-8000-000000000004'), '20000000-0000-7000-8000-000000000004', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000099', 'ownable', '10000000-0000-7000-8000-000000000004', NULL, NULL, TRUE)
$query$, '23503', 'the row names no resource of its organization and kind', 'a stranger naming a missing ownable is refused alike');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT throws_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000006', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000001', NULL, NULL, TRUE)
$query$, '23505', NULL, 'a second holding claim is refused');
SELECT lives_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000007', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000001', NULL, NULL, FALSE)
$query$, 'a claim that does not hold stands beside a holding one');
SELECT is_empty($query$UPDATE edit_claims SET expires_at = now() WHERE id = 'b0000000-0000-7000-8000-000000000001' RETURNING 1$query$, 'an admin cannot refresh the claim of another');
SELECT is_empty($query$DELETE FROM edit_claims WHERE id = 'b0000000-0000-7000-8000-000000000001' RETURNING 1$query$, 'an admin cannot release the claim of another');

RESET ROLE;
SET session_replication_role = replica;
UPDATE edit_claims SET expires_at = now() - interval '1 second' WHERE id = 'b0000000-0000-7000-8000-000000000001';
SET session_replication_role = origin;

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT is_empty($query$SELECT 1 FROM edit_claims WHERE id = 'b0000000-0000-7000-8000-000000000001'$query$, 'an expired claim is hidden');
SELECT is_empty($query$UPDATE edit_claims SET expires_at = now() WHERE id = 'b0000000-0000-7000-8000-000000000001' RETURNING 1$query$, 'an expired claim cannot be refreshed');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT isnt_empty($query$DELETE FROM edit_claims WHERE id = 'b0000000-0000-7000-8000-000000000007' RETURNING 1$query$, 'an editor releases a claim');
SELECT lives_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000008', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000001', NULL, NULL, TRUE)
$query$, 'an expired claim gives way to the claim of another editor');

RESET ROLE;
SELECT is((SELECT array_agg(id) FROM edit_claims), ARRAY['b0000000-0000-7000-8000-000000000008'::UUID], 'the expired claim is deleted');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, false), set_config('app.installation_id', '80000000-0000-7000-8000-000000000001', false),
  set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, false), set_config('app.app_id', '70000000-0000-7000-8000-000000000001', false),
  set_config('app.bot_list', 'resources:read,edit_claims:read,edit_claims:insert,edit_claims:update,edit_claims:delete', false);
SET ROLE delegated;
SELECT throws_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000009', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000002', NULL, NULL, FALSE)
$query$, '42501', NULL, 'an app acting for a user cannot claim as the user alone');
SELECT throws_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000009', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', NULL, pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', FALSE)
$query$, '42501', NULL, 'an app acting for a user cannot claim as itself alone');
SELECT lives_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000009', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', FALSE)
$query$, 'an app acting for a user claims as both');

RESET ROLE;
SELECT pg_temp.act('80000000-0000-7000-8000-000000000001');
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, false), set_config('app.installation_id', '80000000-0000-7000-8000-000000000001', false),
  set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, false), set_config('app.app_id', '70000000-0000-7000-8000-000000000001', false),
  set_config('app.bot_list', 'resources:read,edit_claims:read,edit_claims:insert,edit_claims:update,edit_claims:delete', false);
SET ROLE bot_installation;
SELECT throws_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000010', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', FALSE)
$query$, '42501', NULL, 'an installation cannot claim as a user');
SELECT lives_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000010', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', NULL, pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', FALSE)
$query$, 'an installation claims as itself');
SELECT lives_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000011', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000002', 'ownable', NULL, pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', TRUE)
$query$, 'an installation holds an ownable');
SELECT isnt_empty($query$DELETE FROM edit_claims WHERE id = 'b0000000-0000-7000-8000-000000000011' RETURNING 1$query$, 'an installation releases its claim');
SELECT set_config('app.bot_list', 'resources:read,edit_claims:read', false);
SELECT throws_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000012', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000002', 'ownable', NULL, pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', FALSE)
$query$, '42501', NULL, 'an installation whose list leaves out claims cannot create one');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT lives_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000013', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', 'ownable', '10000000-0000-7000-8000-000000000002', NULL, NULL, FALSE)
$query$, 'a user claims beside the app acting for that user');

RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
UPDATE resources SET archived_at = now() WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = '40000000-0000-7000-8000-000000000001';
SELECT throws_ok($query$
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, installation_namespace_id, installation_id, holding)
    VALUES ((SELECT authz.caller_namespace()), 'b0000000-0000-7000-8000-000000000014', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000002', 'ownable', '10000000-0000-7000-8000-000000000001', NULL, NULL, TRUE)
$query$, '55000', 'an archived resource cannot be claimed', 'an archived ownable cannot be claimed');
SELECT throws_ok($query$UPDATE edit_claims SET expires_at = now() WHERE id = 'b0000000-0000-7000-8000-000000000008'$query$, '55000', 'an archived resource cannot be claimed', 'a claim on an ownable archived since cannot be refreshed');
SELECT isnt_empty($query$DELETE FROM edit_claims WHERE id = 'b0000000-0000-7000-8000-000000000008' RETURNING 1$query$, 'a claim on an ownable archived since can be released');

RESET ROLE;
DELETE FROM app_installations;
SELECT is((SELECT array_agg(id) FROM edit_claims), ARRAY['b0000000-0000-7000-8000-000000000013'::UUID], 'deleting an installation deletes its claims');
DELETE FROM resources WHERE id = '50000000-0000-7000-8000-000000000001';
SELECT is((SELECT count(*) FROM edit_claims), 0::BIGINT, 'deleting an ownable deletes the claims on it');

SET CONSTRAINTS ALL IMMEDIATE;
SELECT * FROM finish();
ROLLBACK;
