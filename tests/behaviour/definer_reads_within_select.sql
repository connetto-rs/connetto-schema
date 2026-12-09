\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql

SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000003');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.add_member(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
INSERT INTO user_grants (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, role, user_id) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'organization', 'admin', '10000000-0000-7000-8000-000000000002');
INSERT INTO teams (namespace_id, id, organization_namespace_id, organization_id) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '30000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
INSERT INTO team_members (team_namespace_id, team_id, organization_namespace_id, organization_id, user_id, team_role) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '30000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', 'admin');
INSERT INTO invitations (namespace_id, id, organization_namespace_id, organization_id, email, expires_at, invited_by_id) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '70000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002@example.com', now() + interval '1 day', '10000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_child_resource('40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_child_resource('50000000-0000-7000-8000-000000000001', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_ownable('60000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001');
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'audit app');
RESET ROLE;
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
  SELECT namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
SET ROLE authenticated;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 1);
RESET ROLE;
INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id)
  SELECT person.id, installation.namespace_id, installation.id, installation.organization_namespace_id, installation.organization_id
  FROM users person CROSS JOIN app_installations installation;
SET ROLE authenticated;
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'organization', 'admin');
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;
RESET ROLE;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000003');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000002');
SELECT pg_temp.create_child_resource('50000000-0000-7000-8000-000000000002', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000002');
RESET ROLE;
INSERT INTO grants (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, grantee_namespace_id, grantee_id, grantee_kind, role) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '50000000-0000-7000-8000-000000000002', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'organization', 'reader');

SELECT pg_temp.act('10000000-0000-7000-8000-000000000003');
SET ROLE authenticated;
SELECT pg_temp.create_child_resource('50000000-0000-7000-8000-000000000003', 'project', pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000002');
SELECT pg_temp.create_ownable('60000000-0000-7000-8000-000000000003', pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000002', pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '50000000-0000-7000-8000-000000000003', '10000000-0000-7000-8000-000000000003');
INSERT INTO share_links (namespace_id, id, organization_namespace_id, organization_id, created_by_id, expires_at)
SELECT pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), link.id,
  pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '20000000-0000-7000-8000-000000000002',
  '10000000-0000-7000-8000-000000000003', link.expires_at
FROM (VALUES
  ('a0000000-0000-7000-8000-000000000001'::UUID, now() + interval '1 day'),
  ('a0000000-0000-7000-8000-000000000002'::UUID, now() + interval '1 day'),
  ('a0000000-0000-7000-8000-000000000003'::UUID, now() - interval '1 day')
) link(id, expires_at);
INSERT INTO grants (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, grantee_namespace_id, grantee_id, grantee_kind, role)
SELECT organization_namespace_id, organization_id, organization_namespace_id, '50000000-0000-7000-8000-000000000003', 'project',
  namespace_id, id, 'link', 'writer' FROM share_links;
UPDATE share_links SET revoked_at = now() WHERE id = 'a0000000-0000-7000-8000-000000000002';
UPDATE resources SET archived_at = now() WHERE id = '50000000-0000-7000-8000-000000000003';
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
INSERT INTO grants (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, grantee_namespace_id, grantee_id, grantee_kind, role)
VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'),
  '20000000-0000-7000-8000-000000000001', 'organization', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'),
  '90000000-0000-7000-8000-000000000001', 'installation', 'admin');
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role)
VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001',
  pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'project', 'writer');
UPDATE resources SET archived_at = now() WHERE id = '40000000-0000-7000-8000-000000000001';
RESET ROLE;

SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;

-- Organization 3 stays unfounded, which its deferred admin check allows until commit.
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
INSERT INTO organizations (namespace_id, id, created_by_id) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '20000000-0000-7000-8000-000000000003', '10000000-0000-7000-8000-000000000002');
RESET ROLE;
INSERT INTO user_blocks (organization_namespace_id, organization_id, user_id) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
INSERT INTO user_blocks (organization_namespace_id, organization_id, user_id) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'), '20000000-0000-7000-8000-000000000003', '10000000-0000-7000-8000-000000000002');
INSERT INTO user_blocks (organization_namespace_id, organization_id, user_id) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000003');

CREATE TEMP TABLE subset_principals AS
WITH subjects AS (
  SELECT id AS user_id FROM users
  UNION ALL SELECT NULL::UUID
), installations AS (
  SELECT namespace_id, id FROM app_installations
  UNION ALL SELECT NULL::UUID, NULL::UUID
)
SELECT subjects.user_id, installations.namespace_id AS installation_namespace_id,
  installations.id AS installation_id, ''::TEXT AS link_ids,
  coalesce(subjects.user_id::TEXT, 'anonymous') ||
    coalesce(' installation ' || installations.namespace_id::TEXT || '/' || installations.id::TEXT, '') AS label
FROM subjects CROSS JOIN installations
UNION ALL
SELECT NULL::UUID, NULL::UUID, NULL::UUID,
  jsonb_build_array(jsonb_build_object('namespace_id', namespace_id, 'id', id))::TEXT,
  'link ' || namespace_id::TEXT || '/' || id::TEXT
FROM share_links;
GRANT SELECT ON subset_principals TO anon, authenticated, bot_installation, delegated;
SELECT plan((SELECT count(*)::INTEGER * 7 + 11 FROM subset_principals));

SELECT pg_temp.act(NULL);
SET ROLE anon;
SELECT is_empty($query$SELECT resource FROM pg_temp.resources_with('reader') resource$query$, 'anonymous without links reaches nothing');
SELECT set_config('app.link_ids', link_ids, false) FROM subset_principals WHERE label LIKE 'link %/a0000000-0000-7000-8000-000000000001';
SELECT results_eq($query$SELECT namespace_id, id FROM pg_temp.resources_with('writer') ORDER BY namespace_id, id$query$,
  $expected$VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '50000000-0000-7000-8000-000000000003'::UUID), (pg_temp.namespace_of('10000000-0000-7000-8000-000000000003'), '60000000-0000-7000-8000-000000000003'::UUID)$expected$,
  'active link alone reaches archived project and its ownable');
SELECT results_eq($query$SELECT archived, parent_archived FROM resources ORDER BY id$query$,
  $expected$VALUES (TRUE, FALSE), (TRUE, TRUE)$expected$, 'link reads archived project and archived-parent ownable');
SELECT set_config('app.link_ids', link_ids, false) FROM subset_principals WHERE label LIKE 'link %/a0000000-0000-7000-8000-000000000002';
SELECT is_empty($query$SELECT resource FROM pg_temp.resources_with('reader') resource$query$, 'revoked link reaches nothing');
SELECT set_config('app.link_ids', link_ids, false) FROM subset_principals WHERE label LIKE 'link %/a0000000-0000-7000-8000-000000000003';
SELECT is_empty($query$SELECT resource FROM pg_temp.resources_with('reader') resource$query$, 'expired link reaches nothing');
SELECT pg_temp.act(NULL);
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::TEXT, false),
  set_config('app.installation_id', '90000000-0000-7000-8000-000000000001', false);
SELECT set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, false),
  set_config('app.app_id', '80000000-0000-7000-8000-000000000001', false),
  set_config('app.bot_list', 'namespaces:read,namespaces:insert,namespaces:update,namespaces:delete,grantees:read,grantees:insert,grantees:update,grantees:delete,users:read,users:insert,users:update,users:delete,organizations:read,organizations:insert,organizations:update,organizations:delete,memberships:read,memberships:insert,memberships:update,memberships:delete,teams:read,teams:insert,teams:update,teams:delete,team_members:read,team_members:insert,team_members:update,team_members:delete,resources:read,resources:insert,resources:update,resources:delete,resource_moves:read,resource_moves:insert,resource_moves:update,resource_moves:delete,grants:read,grants:insert,grants:update,grants:delete,user_grants:read,user_grants:insert,user_grants:update,user_grants:delete,user_blocks:read,user_blocks:insert,user_blocks:update,user_blocks:delete,installation_blocks:read,installation_blocks:insert,installation_blocks:update,installation_blocks:delete,audit_events:read,audit_events:insert,audit_events:update,audit_events:delete,apps:read,apps:insert,apps:update,apps:delete,app_installations:read,app_installations:insert,app_installations:update,app_installations:delete,share_links:read,share_links:insert,share_links:update,share_links:delete,invitations:read,invitations:insert,invitations:update,invitations:delete', false);
SELECT set_config('app.user_id', '90000000-0000-7000-8000-000000000001', false);
RESET ROLE;
SET ROLE bot_installation;
SELECT results_eq($query$SELECT namespace_id, id FROM pg_temp.resources_with('reader') ORDER BY namespace_id, id$query$,
  $expected$VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001'::UUID), (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001'::UUID)$expected$,
  'standalone installation reaches only capped kinds');
SELECT results_eq($query$SELECT namespace_id, id FROM pg_temp.resources_with('admin') ORDER BY namespace_id, id$query$,
  $expected$VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001'::UUID)$expected$, 'installation project capability stops at writer');
SELECT results_eq($query$SELECT archived, parent_archived FROM resources WHERE id = '50000000-0000-7000-8000-000000000001'$query$,
  $expected$VALUES (TRUE, TRUE)$expected$, 'installation reads project with archived parent');
RESET ROLE;

CREATE FUNCTION pg_temp.check_definer_subset() RETURNS SETOF TEXT LANGUAGE plpgsql AS $$
DECLARE
  principal RECORD;
  minimum_role authz.role;
BEGIN
  FOR principal IN SELECT * FROM subset_principals ORDER BY label LOOP
    RESET ROLE;
    PERFORM pg_temp.act(coalesce(principal.user_id, principal.installation_id)::TEXT);
    PERFORM set_config('app.installation_namespace_id', coalesce(principal.installation_namespace_id::TEXT, ''), false);
    PERFORM set_config('app.installation_id', coalesce(principal.installation_id::TEXT, ''), false);
    PERFORM set_config('app.link_ids', principal.link_ids, false);
    PERFORM set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, false),
  set_config('app.app_id', '80000000-0000-7000-8000-000000000001', false),
  set_config('app.bot_list', 'namespaces:read,namespaces:insert,namespaces:update,namespaces:delete,grantees:read,grantees:insert,grantees:update,grantees:delete,users:read,users:insert,users:update,users:delete,organizations:read,organizations:insert,organizations:update,organizations:delete,memberships:read,memberships:insert,memberships:update,memberships:delete,teams:read,teams:insert,teams:update,teams:delete,team_members:read,team_members:insert,team_members:update,team_members:delete,resources:read,resources:insert,resources:update,resources:delete,resource_moves:read,resource_moves:insert,resource_moves:update,resource_moves:delete,grants:read,grants:insert,grants:update,grants:delete,user_grants:read,user_grants:insert,user_grants:update,user_grants:delete,user_blocks:read,user_blocks:insert,user_blocks:update,user_blocks:delete,installation_blocks:read,installation_blocks:insert,installation_blocks:update,installation_blocks:delete,audit_events:read,audit_events:insert,audit_events:update,audit_events:delete,apps:read,apps:insert,apps:update,apps:delete,app_installations:read,app_installations:insert,app_installations:update,app_installations:delete,share_links:read,share_links:insert,share_links:update,share_links:delete,invitations:read,invitations:insert,invitations:update,invitations:delete', false);
    IF principal.installation_id IS NOT NULL THEN
      IF principal.user_id IS NULL THEN
        SET ROLE bot_installation;
      ELSE
        SET ROLE delegated;
      END IF;
    ELSIF principal.user_id IS NULL THEN
      SET ROLE anon;
    ELSE
      SET ROLE authenticated;
    END IF;
    FOREACH minimum_role IN ARRAY enum_range(NULL::authz.role) LOOP
      RETURN NEXT is_empty(format(
        'SELECT namespace_id, id FROM authz.residual_read_resources(%L::authz.role, true) EXCEPT SELECT namespace_id, id FROM resources',
        minimum_role), principal.label || ' residual_read_resources ' || minimum_role::TEXT || ' stays within resources_select');
      RETURN NEXT is_empty(format(
        'SELECT namespace_id, id FROM authz.organization_kinds_with(%L::authz.role) EXCEPT SELECT namespace_id, id FROM resources WHERE kind = ''organization''',
        minimum_role), principal.label || ' organization_kinds_with ' || minimum_role::TEXT || ' stays within readable organizations');
    END LOOP;
    RETURN NEXT is_empty(
      'SELECT namespace_id, id FROM authz.writer_sharable_resources() EXCEPT SELECT namespace_id, id FROM resources',
      principal.label || ' writer_sharable_resources stays within resources_select');
  END LOOP;
  RESET ROLE;
END
$$;
GRANT EXECUTE ON FUNCTION pg_temp.check_definer_subset() TO authenticated;
SELECT * FROM pg_temp.check_definer_subset();
RESET ROLE;
UPDATE installation_permissions SET max_role = 'reader' WHERE kind = 'organization';
UPDATE grants SET role = 'writer' WHERE grantee_kind = 'installation';
SELECT pg_temp.act(NULL);
SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::TEXT, false),
  set_config('app.installation_id', '90000000-0000-7000-8000-000000000001', false);
SELECT set_config('app.app_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, false),
  set_config('app.app_id', '80000000-0000-7000-8000-000000000001', false),
  set_config('app.bot_list', 'namespaces:read,namespaces:insert,namespaces:update,namespaces:delete,grantees:read,grantees:insert,grantees:update,grantees:delete,users:read,users:insert,users:update,users:delete,organizations:read,organizations:insert,organizations:update,organizations:delete,memberships:read,memberships:insert,memberships:update,memberships:delete,teams:read,teams:insert,teams:update,teams:delete,team_members:read,team_members:insert,team_members:update,team_members:delete,resources:read,resources:insert,resources:update,resources:delete,resource_moves:read,resource_moves:insert,resource_moves:update,resource_moves:delete,grants:read,grants:insert,grants:update,grants:delete,user_grants:read,user_grants:insert,user_grants:update,user_grants:delete,user_blocks:read,user_blocks:insert,user_blocks:update,user_blocks:delete,installation_blocks:read,installation_blocks:insert,installation_blocks:update,installation_blocks:delete,audit_events:read,audit_events:insert,audit_events:update,audit_events:delete,apps:read,apps:insert,apps:update,apps:delete,app_installations:read,app_installations:insert,app_installations:update,app_installations:delete,share_links:read,share_links:insert,share_links:update,share_links:delete,invitations:read,invitations:insert,invitations:update,invitations:delete', false);
SELECT set_config('app.user_id', '90000000-0000-7000-8000-000000000001', false);
SET ROLE bot_installation;
SELECT results_eq($query$SELECT namespace_id, id FROM pg_temp.resources_with('writer') ORDER BY namespace_id, id$query$,
  $expected$VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001'::UUID)$expected$,
  'writer organization grant respects each row kind cap');
RESET ROLE;
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role)
VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001',
  pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'folder', 'reader');
SET ROLE bot_installation;
SELECT results_eq($query$SELECT namespace_id, id FROM pg_temp.resources_with('writer') ORDER BY namespace_id, id$query$,
  $expected$VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001'::UUID)$expected$,
  'reader folder cap does not confer writer on folders');
RESET ROLE;
UPDATE installation_permissions SET max_role = 'writer' WHERE kind = 'folder';
SET ROLE bot_installation;
SELECT results_eq($query$SELECT namespace_id, id FROM pg_temp.resources_with('writer') ORDER BY namespace_id, id$query$,
  $expected$VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '40000000-0000-7000-8000-000000000001'::UUID), (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '50000000-0000-7000-8000-000000000001'::UUID)$expected$,
  'writer folder cap confers writer on folders without writer on the organization');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
