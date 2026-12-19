\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(5);

-- User 1 founds organization 1, installs app 1 there as installation 1 and creates a live link 1, a revoked link 2, an
-- expired link 3 and an unpresented link 4, each granting reader on folder 1. User 2 holds no membership.
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.create_child_resource('40000000-0000-7000-8000-000000000001', 'folder', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
INSERT INTO share_links (namespace_id, id, organization_namespace_id, organization_id, created_by_id, revoked_at, expires_at)
  SELECT authz.caller_namespace(), link.id, authz.caller_namespace(), '20000000-0000-7000-8000-000000000001', authz.user_id(), link.revoked_at, link.expires_at
  FROM (VALUES ('a0000000-0000-7000-8000-000000000001'::uuid, NULL::timestamptz, NULL::timestamptz),
    ('a0000000-0000-7000-8000-000000000002', now(), NULL),
    ('a0000000-0000-7000-8000-000000000003', NULL, now() - interval '1 day'),
    ('a0000000-0000-7000-8000-000000000004', NULL, NULL)) AS link (id, revoked_at, expires_at);
INSERT INTO grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role)
  SELECT authz.caller_namespace(), '40000000-0000-7000-8000-000000000001', 'folder', authz.caller_namespace(), '20000000-0000-7000-8000-000000000001', link.namespace_id, link.id, 'link', 'reader'
  FROM share_links link;
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name)
  VALUES (authz.caller_namespace(), '70000000-0000-7000-8000-000000000001', authz.caller_namespace(), '20000000-0000-7000-8000-000000000001', 'link app');
RESET ROLE;
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
  SELECT namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
SET ROLE authenticated;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
  VALUES (authz.caller_namespace(), '80000000-0000-7000-8000-000000000001', authz.caller_namespace(), '70000000-0000-7000-8000-000000000001', authz.caller_namespace(), '20000000-0000-7000-8000-000000000001', 1);
RESET ROLE;

SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SELECT set_config('app.link_ids', (SELECT jsonb_agg(jsonb_build_object('namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'id', link.id))
  FROM (VALUES ('a0000000-0000-7000-8000-000000000001'), ('a0000000-0000-7000-8000-000000000002'), ('a0000000-0000-7000-8000-000000000003')) AS link (id))::text, false);
SET ROLE authenticated;
SELECT results_eq($query$SELECT id FROM share_links ORDER BY id$query$, $query$VALUES ('a0000000-0000-7000-8000-000000000001'::uuid)$query$,
  'an authenticated bearer sees exactly the live link it presents');
RESET ROLE;
SET ROLE anon;
SELECT results_eq($query$SELECT id FROM share_links ORDER BY id$query$, $query$VALUES ('a0000000-0000-7000-8000-000000000001'::uuid)$query$,
  'an anonymous bearer sees exactly the live link it presents');
RESET ROLE;

SELECT set_config('app.installation_namespace_id', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001')::text, false),
  set_config('app.installation_id', '80000000-0000-7000-8000-000000000001', false);
SET ROLE anon;
SELECT is_empty($query$SELECT 1 FROM share_links$query$, 'an anonymous bearer through an uncapped installation sees no presented link');
RESET ROLE;
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '80000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'organization', 'reader');
SET ROLE anon;
SELECT results_eq($query$SELECT id FROM share_links ORDER BY id$query$, $query$VALUES ('a0000000-0000-7000-8000-000000000001'::uuid)$query$,
  'an anonymous bearer through an installation capped at reader sees the live link it presents');
RESET ROLE;

SELECT set_config('app.installation_namespace_id', '', false), set_config('app.installation_id', '', false);
INSERT INTO user_blocks (organization_namespace_id, organization_id, user_id)
  VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT is_empty($query$SELECT 1 FROM share_links$query$, 'an authenticated bearer blocked by the organization sees no presented link');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
