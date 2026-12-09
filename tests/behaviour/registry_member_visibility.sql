BEGIN;
SET search_path = public, test_tools;
SELECT no_plan();
\ir ../fixture.sql
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002', '10000000-0000-7000-8000-000000000003', '10000000-0000-7000-8000-000000000004');
SELECT pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AS publisher_namespace,
       pg_temp.namespace_of('10000000-0000-7000-8000-000000000004') AS customer_namespace \gset
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(:'publisher_namespace', '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.add_member(:'publisher_namespace', '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000004');
SET ROLE authenticated;
SELECT pg_temp.found_organization(:'customer_namespace', '20000000-0000-7000-8000-000000000004');
RESET ROLE;
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name)
VALUES (:'publisher_namespace', '80000000-0000-7000-8000-000000000001', :'publisher_namespace', '20000000-0000-7000-8000-000000000001', 'Private app');
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
SELECT namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO app_list_entries (app_namespace_id, app_id, organization_namespace_id, organization_id, version, table_name, verb, optional)
SELECT app_namespace_id, app_id, organization_namespace_id, organization_id, version, 'resources', 'read', true FROM app_list_versions;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
VALUES (:'publisher_namespace', '90000000-0000-7000-8000-000000000001', :'publisher_namespace', '80000000-0000-7000-8000-000000000001', :'publisher_namespace', '20000000-0000-7000-8000-000000000001', 1);
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role)
SELECT namespace_id, id, organization_namespace_id, organization_id, 'organization', 'reader' FROM app_installations;
INSERT INTO installation_optional_tables (installation_namespace_id, installation_id, organization_namespace_id, organization_id, table_name)
SELECT namespace_id, id, organization_namespace_id, organization_id, 'resources' FROM app_installations;
SET CONSTRAINTS ALL IMMEDIATE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT is((SELECT count(*) FROM app_installations), 1::bigint, 'Members read installations before consenting');
SELECT is((SELECT count(*) FROM installation_permissions), 1::bigint, 'Members read installation permissions');
SELECT is((SELECT count(*) FROM installation_optional_tables), 1::bigint, 'Members read accepted optional tables');
SELECT is((SELECT count(*) FROM apps), 1::bigint, 'Publisher members read private apps');
SELECT is((SELECT count(*) FROM app_list_versions), 1::bigint, 'Publisher members read list versions');
SELECT is((SELECT count(*) FROM app_list_entries), 1::bigint, 'Publisher members read list entries');
INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id)
VALUES ('10000000-0000-7000-8000-000000000002', :'publisher_namespace', '90000000-0000-7000-8000-000000000001', :'publisher_namespace', '20000000-0000-7000-8000-000000000001');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000003');
SET ROLE authenticated;
SELECT is((SELECT count(*) FROM apps), 0::bigint, 'Outsiders cannot read private apps');
SELECT is((SELECT count(*) FROM app_list_versions), 0::bigint, 'Outsiders cannot read private list versions');
SELECT is((SELECT count(*) FROM app_list_entries), 0::bigint, 'Outsiders cannot read private list entries');
SELECT throws_ok(format('INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id) VALUES (%L, %L, %L, %L, %L)',
  '10000000-0000-7000-8000-000000000003', :'publisher_namespace', '90000000-0000-7000-8000-000000000001', :'publisher_namespace', '20000000-0000-7000-8000-000000000001'), '42501', NULL, 'Outsiders cannot consent');
SELECT is((SELECT count(*) FROM agent_consents WHERE user_id = '10000000-0000-7000-8000-000000000002'), 0::bigint, 'Other users cannot read consent');
RESET ROLE;
SET CONSTRAINTS ALL DEFERRED;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
VALUES (:'customer_namespace', '90000000-0000-7000-8000-000000000004', :'publisher_namespace', '80000000-0000-7000-8000-000000000001', :'customer_namespace', '20000000-0000-7000-8000-000000000004', 1);
SET CONSTRAINTS ALL IMMEDIATE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000004');
SET ROLE authenticated;
SELECT is((SELECT count(*) FROM apps), 1::bigint, 'Customer members read installed private apps');
SELECT is((SELECT count(*) FROM app_list_versions), 1::bigint, 'Customer members read installed list versions');
SELECT is((SELECT count(*) FROM app_list_entries), 1::bigint, 'Customer members read installed list entries');
RESET ROLE;
SELECT has_column('public', 'apps', 'listed', 'Apps declare public listing');
SELECT hasnt_column('public', 'apps', 'wake_url', 'App metadata excludes private endpoints');
SELECT has_table('public', 'app_wake_endpoints', 'Wake endpoints have separate access control');
UPDATE apps SET listed = true;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000003');
SET ROLE authenticated;
SELECT is((SELECT count(*) FROM apps), 1::bigint, 'Outsiders read listed apps');
SELECT is((SELECT count(*) FROM app_list_versions), 1::bigint, 'Outsiders read listed list versions');
SELECT is((SELECT count(*) FROM app_list_entries), 1::bigint, 'Outsiders read listed list entries');
RESET ROLE;
SET ROLE anon;
SELECT is((SELECT count(*) FROM apps), 1::bigint, 'Anonymous callers read listed apps');
SELECT is((SELECT count(*) FROM app_list_versions), 1::bigint, 'Anonymous callers read listed versions');
SELECT is((SELECT count(*) FROM app_list_entries), 1::bigint, 'Anonymous callers read listed entries');
RESET ROLE;
UPDATE apps SET listed = false;
SET ROLE anon;
SELECT is((SELECT count(*) FROM apps), 0::bigint, 'Anonymous callers cannot read private apps');
SELECT is((SELECT count(*) FROM app_list_versions), 0::bigint, 'Anonymous callers cannot read private versions');
SELECT is((SELECT count(*) FROM app_list_entries), 0::bigint, 'Anonymous callers cannot read private entries');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT lives_ok(format('INSERT INTO app_wake_endpoints (app_namespace_id, app_id, organization_namespace_id, organization_id, wake_url) VALUES (%L, %L, %L, %L, %L)', :'publisher_namespace', '80000000-0000-7000-8000-000000000001', :'publisher_namespace', '20000000-0000-7000-8000-000000000001', 'https://private.example.test/wake'), 'Publisher admins create endpoints');
SELECT is((SELECT count(*) FROM app_wake_endpoints), 1::bigint, 'Publisher admins read endpoints');
SELECT lives_ok($$UPDATE app_wake_endpoints SET wake_url = 'https://private.example.test/updated'$$, 'Publisher admins update endpoints');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT is((SELECT count(*) FROM app_wake_endpoints), 0::bigint, 'Publisher members cannot read endpoints');
WITH changed AS (UPDATE app_wake_endpoints SET wake_url = 'https://attacker.example.test/' RETURNING *) SELECT is(count(*), 0::bigint, 'Publisher members cannot update endpoints') FROM changed;
WITH removed AS (DELETE FROM app_wake_endpoints RETURNING *) SELECT is(count(*), 0::bigint, 'Publisher members cannot delete endpoints') FROM removed;
SELECT throws_ok(format('INSERT INTO app_wake_endpoints (app_namespace_id, app_id, organization_namespace_id, organization_id, wake_url) VALUES (%L, %L, %L, %L, %L)', :'publisher_namespace', '80000000-0000-7000-8000-000000000001', :'publisher_namespace', '20000000-0000-7000-8000-000000000001', 'https://private.example.test/wake'), '42501', NULL, 'Publisher members cannot create endpoints');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000004');
SET ROLE authenticated;
SELECT is((SELECT count(*) FROM app_wake_endpoints), 0::bigint, 'Customer admins cannot read endpoints');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
WITH removed AS (DELETE FROM app_wake_endpoints RETURNING *) SELECT is(count(*), 1::bigint, 'Publisher admins delete endpoints') FROM removed;
RESET ROLE;
SELECT ok(NOT has_table_privilege('bot', 'app_wake_endpoints', 'SELECT'), 'Bots cannot read endpoints');
SELECT ok(NOT has_table_privilege('bot_installation', 'app_wake_endpoints', 'SELECT'), 'Installations cannot read endpoints');
SELECT ok(NOT has_table_privilege('delegated', 'app_wake_endpoints', 'SELECT'), 'Delegated callers cannot read endpoints');
SELECT ok(NOT has_table_privilege('app_registrar', 'app_wake_endpoints', 'SELECT'), 'Registrars cannot read endpoints');
UPDATE apps SET listed = true;
INSERT INTO user_blocks (organization_namespace_id, organization_id, user_id)
VALUES (:'publisher_namespace', '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT is((SELECT count(*) FROM apps), 0::bigint, 'Publisher blocks restrict apps');
SELECT is((SELECT count(*) FROM app_list_versions), 0::bigint, 'Publisher blocks restrict list versions');
SELECT is((SELECT count(*) FROM app_list_entries), 0::bigint, 'Publisher blocks restrict list entries');
SELECT is((SELECT count(*) FROM app_installations), 0::bigint, 'Organization blocks restrict installations');
SELECT is((SELECT count(*) FROM installation_permissions), 0::bigint, 'Organization blocks restrict permissions');
SELECT is((SELECT count(*) FROM installation_optional_tables), 0::bigint, 'Organization blocks restrict optional tables');
SELECT is((SELECT count(*) FROM agent_consents), 1::bigint, 'Blocked users read their own consent');
WITH changed AS (UPDATE agent_consents SET allowance_percent = 50 RETURNING *) SELECT is(count(*), 0::bigint, 'Blocked users cannot update consent') FROM changed;
WITH removed AS (DELETE FROM agent_consents RETURNING *) SELECT is(count(*), 1::bigint, 'Blocked users revoke their own consent') FROM removed;
SELECT throws_ok(format('INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id) VALUES (%L, %L, %L, %L, %L)',
  '10000000-0000-7000-8000-000000000002', :'publisher_namespace', '90000000-0000-7000-8000-000000000001', :'publisher_namespace', '20000000-0000-7000-8000-000000000001'), '42501', NULL, 'Blocked members cannot consent');
RESET ROLE;
UPDATE apps SET listed = false;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000004');
SELECT set_config('app.app_namespace_id', :'publisher_namespace', false), set_config('app.app_id', '80000000-0000-7000-8000-000000000001', false);
SET ROLE bot;
SELECT set_config('app.bot_list', 'apps:read,app_list_versions:read,app_list_entries:read,installation_optional_tables:read,installation_permissions:read', false);
SELECT is((SELECT count(*) FROM apps), 1::bigint, 'Bots retain their own app metadata');
SELECT is((SELECT count(*) FROM app_list_versions), 1::bigint, 'Bots retain their own list versions');
SELECT is((SELECT count(*) FROM app_list_entries), 1::bigint, 'Bots retain their own list entries');
RESET ROLE;
SELECT set_config('app.app_id', '80000000-0000-7000-8000-000000000009', false);
SET ROLE bot;
SELECT is((SELECT count(*) FROM apps), 0::bigint, 'Bots gain no publisher membership visibility');
SELECT is((SELECT count(*) FROM app_list_versions), 0::bigint, 'Bots gain no membership list visibility');
SELECT is((SELECT count(*) FROM installation_optional_tables), 0::bigint, 'Bots gain no membership optional table visibility');
RESET ROLE;
SET ROLE delegated;
SELECT is((SELECT count(*) FROM installation_permissions), 0::bigint, 'Delegated callers gain no membership permission visibility');
SELECT is((:'customer_namespace'::uuid, '90000000-0000-7000-8000-000000000004'::uuid) IN (SELECT * FROM authz.visible_installations()), false, 'Delegated callers gain no membership installation visibility');
RESET ROLE;
SAVEPOINT admin_reads;
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
VALUES (:'publisher_namespace', '20000000-0000-7000-8000-000000000001', 'organization',
  :'publisher_namespace', '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000003', 'admin');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000003');
SET ROLE authenticated;
SELECT is((SELECT count(*) FROM authz.organizations_with('admin')), 1::bigint, 'A direct grant can administer an organization without membership');
SELECT is((SELECT count(*) FROM authz.member_organizations()), 0::bigint, 'Administration does not invent a membership');
SELECT is((SELECT count(*) FROM app_installations), 1::bigint, 'Administrators retain installation reads');
SELECT is((SELECT count(*) FROM installation_permissions), 1::bigint, 'Administrators retain permission reads');
SELECT is((SELECT count(*) FROM installation_optional_tables), 1::bigint, 'Administrators retain optional table reads');
SELECT throws_ok(format('INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id) VALUES (%L, %L, %L, %L, %L)',
  '10000000-0000-7000-8000-000000000003', :'publisher_namespace', '90000000-0000-7000-8000-000000000001', :'publisher_namespace', '20000000-0000-7000-8000-000000000001'), '42501', NULL, 'Administration does not substitute for consent membership');
RESET ROLE;
ROLLBACK TO admin_reads;
DELETE FROM app_wake_endpoints;
DELETE FROM audit_events WHERE table_name = 'app_wake_endpoints';
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
INSERT INTO app_wake_endpoints VALUES (:'publisher_namespace', '80000000-0000-7000-8000-000000000001',
  :'publisher_namespace', '20000000-0000-7000-8000-000000000001', 'https://publisher.example.test/wake');
UPDATE app_wake_endpoints SET wake_url = 'https://publisher.example.test/updated';
UPDATE app_wake_endpoints SET wake_url = 'https://publisher.example.test/updated';
DELETE FROM app_wake_endpoints;
SELECT results_eq($query$SELECT operation::TEXT FROM audit_events WHERE table_name = 'app_wake_endpoints' ORDER BY id$query$,
  $$VALUES ('INSERT'::TEXT), ('UPDATE'::TEXT), ('DELETE'::TEXT)$$, 'Endpoint changes audit once per changed row');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
