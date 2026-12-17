\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT no_plan();
\set founder '10000000-0000-7000-8000-000000000001'
\set subject '10000000-0000-7000-8000-000000000002'
\set organization '20000000-0000-7000-8000-000000000001'
\set other_organization '20000000-0000-7000-8000-000000000002'
\set folder '40000000-0000-7000-8000-000000000001'
\set project '50000000-0000-7000-8000-000000000001'
\set ownable '60000000-0000-7000-8000-000000000001'
\set app '80000000-0000-7000-8000-000000000001'
\set other_app '80000000-0000-7000-8000-000000000002'
\set installation '90000000-0000-7000-8000-000000000001'
\set sibling '90000000-0000-7000-8000-000000000002'
\set other_installation '90000000-0000-7000-8000-000000000003'
\set full_scope 'resources:read,resources:insert,resources:update,resources:delete,grants:read,grants:insert,grants:update,grants:delete,user_grants:read,user_grants:insert,user_grants:update,user_grants:delete'
SELECT pg_temp.provision(:'founder', :'subject');
SELECT pg_temp.namespace_of(:'founder') AS namespace, pg_temp.namespace_of(:'subject') AS subject_namespace \gset
SELECT pg_temp.act(:'founder');
SET ROLE authenticated;
SELECT pg_temp.found_organization(:'namespace', :'organization');
SELECT pg_temp.found_organization(:'namespace', :'other_organization');
SELECT pg_temp.add_member(:'namespace', :'organization', :'subject');
SELECT pg_temp.add_member(:'namespace', :'other_organization', :'subject');
SELECT pg_temp.create_child_resource(:'folder', 'folder', :'namespace', :'organization');
SELECT pg_temp.create_child_resource(:'project', 'project', :'namespace', :'folder');
SELECT pg_temp.create_ownable(:'ownable', :'namespace', :'organization', :'namespace', :'project', :'founder');
RESET ROLE;
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name) VALUES
  (:'namespace', :'app', :'namespace', :'organization', 'primary'),
  (:'namespace', :'other_app', :'namespace', :'other_organization', 'secondary');
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
SELECT namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version) VALUES
  (:'namespace', :'installation', :'namespace', :'app', :'namespace', :'organization', 1),
  (:'namespace', :'sibling', :'namespace', :'app', :'namespace', :'organization', 1),
  (:'namespace', :'other_installation', :'namespace', :'other_app', :'namespace', :'other_organization', 1);
INSERT INTO installation_permissions
SELECT namespace_id, id, organization_namespace_id, organization_id, kinds.kind, 'admin'
FROM app_installations CROSS JOIN unnest('{organization,folder,project,ownable}'::authz.resource_kind[]) AS kinds(kind);
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role) VALUES
  (:'namespace', :'organization', 'organization', :'namespace', :'organization', :'subject', 'admin'),
  (:'namespace', :'other_organization', 'organization', :'namespace', :'other_organization', :'subject', 'admin');
INSERT INTO grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role)
VALUES (:'namespace', :'organization', 'organization', :'namespace', :'organization', :'namespace', :'installation', 'installation', 'admin');
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;
SELECT pg_temp.act(:'subject');
SELECT set_config('app.app_namespace_id', :'namespace', true), set_config('app.app_id', :'app', true),
  set_config('app.installation_namespace_id', :'namespace', true), set_config('app.installation_id', :'installation', true),
  set_config('app.bot_list', :'full_scope', true);
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resources), 0::bigint, 'no consent denies delegated reads');
RESET ROLE;
INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id) VALUES
  (:'founder', :'namespace', :'installation', :'namespace', :'organization'),
  (:'subject', :'namespace', :'sibling', :'namespace', :'organization'),
  (:'subject', :'namespace', :'other_installation', :'namespace', :'other_organization');
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resources), 0::bigint, 'other users and installations cannot supply consent');
RESET ROLE;
INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id)
VALUES (:'subject', :'namespace', :'installation', :'namespace', :'organization');
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resources), 4::bigint, 'unexpired matching consent reads every kind in the permitted organization');
SELECT is((SELECT count(*) FROM resources WHERE id = :'other_organization'), 0::bigint, 'user reach in another organization does not cross the installation cap');
SELECT is((SELECT count(*) FROM pg_temp.resources_with(required_role)), 4::bigint, 'inherited user reach satisfies ' || required_role::text)
FROM unnest(enum_range(NULL::authz.role)) AS roles(required_role);
SELECT set_eq($query$WITH changed AS (UPDATE resources SET writers_can_share = true RETURNING kind::text) SELECT kind FROM changed$query$,
  $expected$VALUES ('organization'::text), ('folder'), ('project'), ('ownable')$expected$, 'admin can update every inherited resource kind');
SELECT lives_ok(format('INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id, created_by_installation_namespace_id, created_by_installation_id) VALUES (%L, %L, ''ownable'', %L, %L, %L, %L, ''project'', %L, %L, %L)',
  :'subject_namespace', '60000000-0000-7000-8000-000000000099', :'namespace', :'organization', :'namespace', :'project', :'subject', :'namespace', :'installation'), 'delegated user creates an ownable attributed to the user and the installation');
SELECT results_eq($query$DELETE FROM resources WHERE id = '60000000-0000-7000-8000-000000000099' RETURNING id::text$query$,
  $expected$VALUES ('60000000-0000-7000-8000-000000000099'::text)$expected$, 'delegated admin deletes its created ownable');
SELECT throws_ok(format('INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id) VALUES (%L, %L, ''ownable'', %L, %L, %L, %L, ''project'', %L)',
  :'subject_namespace', '60000000-0000-7000-8000-000000000098', :'namespace', :'organization', :'namespace', :'project', :'founder'), '42501', NULL, 'delegated user cannot attribute creation to another user');
SELECT throws_ok(format('INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id) VALUES (%L, %L, ''ownable'', %L, %L, %L, %L, ''project'', %L)',
  :'subject_namespace', '60000000-0000-7000-8000-000000000098', :'namespace', :'organization', :'namespace', :'project', :'subject'), '42501', NULL, 'delegated creation cannot omit the acting installation');
SELECT throws_ok(format('INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id, created_by_installation_namespace_id, created_by_installation_id) VALUES (%L, %L, ''ownable'', %L, %L, %L, %L, ''project'', %L, %L, %L)',
  :'subject_namespace', '60000000-0000-7000-8000-000000000098', :'namespace', :'organization', :'namespace', :'project', :'subject', :'namespace', :'sibling'), '42501', NULL, 'delegated creation cannot name another installation');
SELECT throws_ok(format('INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_installation_namespace_id, created_by_installation_id) VALUES (%L, %L, ''ownable'', %L, %L, %L, %L, ''project'', %L, %L)',
  :'subject_namespace', '60000000-0000-7000-8000-000000000098', :'namespace', :'organization', :'namespace', :'project', :'namespace', :'installation'), '42501', NULL, 'delegated user cannot claim installation creation');
SELECT throws_ok(format('INSERT INTO grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role) VALUES (%L, %L, ''project'', %L, %L, %L, %L, ''installation'', ''reader'')',
  :'namespace', :'project', :'namespace', :'organization', :'namespace', :'installation'), '42501', NULL, 'delegation cannot grant to its installation');
SELECT throws_ok(format('INSERT INTO grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role) VALUES (%L, %L, ''project'', %L, %L, %L, %L, ''installation'', ''reader'')',
  :'namespace', :'project', :'namespace', :'organization', :'namespace', :'sibling'), '42501', NULL, 'delegation cannot grant to a sibling installation');
RESET ROLE;
SAVEPOINT user_reach;
DELETE FROM user_grants WHERE user_id = :'subject' AND organization_id = :'organization';
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resources), 0::bigint, 'installation grants add no delegated reach');
SELECT is_empty($query$UPDATE resources SET writers_can_share = false RETURNING id$query$, 'removing user reach denies writes despite installation admin');
ROLLBACK TO user_reach;
SAVEPOINT organization_permission;
DELETE FROM installation_permissions WHERE installation_id = :'installation';
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resources), 0::bigint, 'removing installation organization permission denies reads');
SELECT is_empty($query$UPDATE resources SET writers_can_share = false RETURNING id$query$, 'removing installation organization permission denies writes');
ROLLBACK TO organization_permission;
SAVEPOINT reader_cap;
UPDATE installation_permissions SET max_role = 'reader' WHERE installation_id = :'installation';
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resources), 4::bigint, 'reader maximum role retains reads');
SELECT is_empty($query$SELECT * FROM pg_temp.resources_with('writer')$query$, 'reader maximum role removes writer reach');
SELECT is_empty($query$UPDATE resources SET writers_can_share = false RETURNING id$query$, 'reader maximum role removes admin writes');
SELECT throws_ok(format('INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id, created_by_installation_namespace_id, created_by_installation_id) VALUES (%L, %L, ''ownable'', %L, %L, %L, %L, ''project'', %L, %L, %L)',
  :'subject_namespace', '60000000-0000-7000-8000-000000000099', :'namespace', :'organization', :'namespace', :'project', :'subject', :'namespace', :'installation'), '42501', NULL, 'reader maximum role denies ownable creation');
ROLLBACK TO reader_cap;
SAVEPOINT writer_cap;
UPDATE installation_permissions SET max_role = 'writer' WHERE installation_id = :'installation';
SET ROLE delegated;
SELECT is((SELECT count(*) FROM pg_temp.resources_with('writer')), 4::bigint, 'writer maximum role retains inherited writer reach');
SELECT is_empty($query$UPDATE resources SET writers_can_share = false RETURNING id$query$, 'writer maximum role denies admin updates');
SELECT lives_ok(format('INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id, created_by_installation_namespace_id, created_by_installation_id) VALUES (%L, %L, ''ownable'', %L, %L, %L, %L, ''project'', %L, %L, %L)',
  :'subject_namespace', '60000000-0000-7000-8000-000000000099', :'namespace', :'organization', :'namespace', :'project', :'subject', :'namespace', :'installation'), 'writer maximum role permits ownable creation');
ROLLBACK TO writer_cap;
SET ROLE delegated;
SELECT set_config('app.bot_list', 'grants:read,grants:update', true);
SELECT is((SELECT count(*) FROM resources), 0::bigint, 'credential without the resource table entry denies reads');
SELECT is_empty($query$UPDATE resources SET writers_can_share = false RETURNING id$query$, 'credential without the resource table entry denies updates');
SELECT set_config('app.bot_list', 'resources:read,resources:insert,resources:delete', true);
SELECT is((SELECT count(*) FROM resources), 4::bigint, 'credential retains read independently of update');
SELECT is_empty($query$UPDATE resources SET writers_can_share = false RETURNING id$query$, 'credential without the update verb denies updates');
SELECT set_config('app.bot_list', :'full_scope', true);
SELECT results_eq($query$WITH changed AS (UPDATE resources SET writers_can_share = false RETURNING id) SELECT count(*) FROM changed$query$, $expected$VALUES (4::bigint)$expected$, 'credential with the update verb permits updates');
RESET ROLE;
SAVEPOINT direct_reach;
DELETE FROM user_grants WHERE user_id = :'subject' AND organization_id = :'organization';
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
SELECT namespace_id, id, kind, organization_namespace_id, organization_id, :'subject', 'admin' FROM resources WHERE organization_id = :'organization';
SET ROLE delegated;
SELECT is((SELECT count(*) FROM pg_temp.resources_with(required_role)), 4::bigint, 'direct user reach satisfies ' || required_role::text)
FROM unnest(enum_range(NULL::authz.role)) AS roles(required_role);
SELECT results_eq($query$WITH changed AS (UPDATE resources SET writers_can_share = true RETURNING id) SELECT count(*) FROM changed$query$, $expected$VALUES (4::bigint)$expected$, 'direct user admin permits updates');
RESET ROLE;
UPDATE user_grants SET role = 'reader' WHERE user_id = :'subject' AND organization_id = :'organization';
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resources), 4::bigint, 'direct reader grants permit every resource kind');
SELECT is_empty($query$UPDATE resources SET writers_can_share = false RETURNING id$query$, 'direct reader grants deny admin updates despite installation admin');
RESET ROLE;
UPDATE user_grants SET role = 'writer' WHERE user_id = :'subject' AND organization_id = :'organization';
SET ROLE delegated;
SELECT is((SELECT count(*) FROM pg_temp.resources_with('writer')), 4::bigint, 'direct writer grants retain writer reach');
SELECT is_empty($query$UPDATE resources SET writers_can_share = false RETURNING id$query$, 'direct writer grants deny admin updates despite installation admin');
RESET ROLE;
DELETE FROM user_grants WHERE user_id = :'subject' AND organization_id = :'organization' AND resource_id <> :'ownable';
UPDATE user_grants SET role = 'admin' WHERE user_id = :'subject' AND resource_id = :'ownable';
SET ROLE delegated;
SELECT is((SELECT count(*) FROM pg_temp.resources_with(required_role)), 1::bigint, 'isolated direct ownable grant satisfies ' || required_role::text)
FROM unnest(enum_range(NULL::authz.role)) AS roles(required_role);
SELECT results_eq($query$UPDATE resources SET writers_can_share = true RETURNING id::text$query$,
  $expected$VALUES ('60000000-0000-7000-8000-000000000001'::text)$expected$, 'isolated direct grant permits only its ownable update');
RESET ROLE;
DELETE FROM memberships WHERE user_id = :'subject' AND organization_id = :'organization';
SET ROLE delegated;
SELECT is_empty($query$SELECT * FROM pg_temp.resources_with('reader')$query$, 'membership removal also defeats an isolated direct ownable grant');
SELECT is_empty($query$UPDATE resources SET writers_can_share = false RETURNING id$query$, 'membership removal denies isolated direct ownable updates');
ROLLBACK TO direct_reach;
SAVEPOINT consent_expiry;
UPDATE agent_consents SET expires_at = now() + interval '1 second' WHERE user_id = :'subject' AND installation_id = :'installation';
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resources), 4::bigint, 'consent before its expiry remains live');
RESET ROLE;
UPDATE agent_consents SET expires_at = now() WHERE user_id = :'subject' AND installation_id = :'installation';
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resources), 0::bigint, 'consent is dead at the exact transaction clock boundary');
SELECT is_empty($query$UPDATE resources SET writers_can_share = true RETURNING id$query$, 'exact consent expiry denies updates');
RESET ROLE;
UPDATE agent_consents SET expires_at = now() - interval '1 second' WHERE user_id = :'subject' AND installation_id = :'installation';
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resources), 0::bigint, 'consent expired before the boundary denies reads');
ROLLBACK TO consent_expiry;
SAVEPOINT consent_revocation;
DELETE FROM agent_consents WHERE user_id = :'subject' AND installation_id = :'installation';
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resources), 0::bigint, 'deleting matching consent revokes reads despite other consents');
SELECT is_empty($query$UPDATE resources SET writers_can_share = true RETURNING id$query$, 'deleting matching consent revokes updates');
ROLLBACK TO consent_revocation;
SAVEPOINT user_ban;
INSERT INTO user_blocks (organization_namespace_id, organization_id, user_id) VALUES (:'namespace', :'organization', :'subject');
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resources), 0::bigint, 'user organization ban defeats live consent and installation grants');
SELECT is_empty($query$UPDATE resources SET writers_can_share = true RETURNING id$query$, 'user organization ban revokes updates');
ROLLBACK TO user_ban;
SAVEPOINT membership_removal;
DELETE FROM memberships WHERE user_id = :'subject' AND organization_id = :'organization';
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resources), 0::bigint, 'membership removal defeats the direct organization grant and inherited reach');
SELECT is_empty($query$UPDATE resources SET writers_can_share = true RETURNING id$query$, 'membership removal revokes updates');
ROLLBACK TO membership_removal;
SET ROLE delegated;
SELECT is((SELECT count(*) FROM resources), 4::bigint, 'restoring every intersection factor restores reads');
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
SELECT * FROM finish();
ROLLBACK;
