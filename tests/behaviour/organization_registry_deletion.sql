\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT no_plan();
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001');
SELECT pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AS owner_namespace \gset
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SELECT pg_temp.found_organization(:'owner_namespace', '20000000-0000-7000-8000-000000000001');
SELECT pg_temp.found_organization(:'owner_namespace', '20000000-0000-7000-8000-000000000002');
INSERT INTO apps (namespace_id,id,organization_namespace_id,organization_id,name,listed)
VALUES (:'owner_namespace','80000000-0000-7000-8000-000000000001',:'owner_namespace','20000000-0000-7000-8000-000000000001','Owned app',true);
INSERT INTO app_list_versions (app_namespace_id,app_id,organization_namespace_id,organization_id,version)
SELECT namespace_id,id,organization_namespace_id,organization_id,1 FROM apps;
INSERT INTO app_installations (namespace_id,id,app_namespace_id,app_id,organization_namespace_id,organization_id,accepted_version)
VALUES (:'owner_namespace','90000000-0000-7000-8000-000000000001',:'owner_namespace','80000000-0000-7000-8000-000000000001',:'owner_namespace','20000000-0000-7000-8000-000000000001',1),
 (:'owner_namespace','90000000-0000-7000-8000-000000000002',:'owner_namespace','80000000-0000-7000-8000-000000000001',:'owner_namespace','20000000-0000-7000-8000-000000000002',1);
INSERT INTO installation_permissions (installation_namespace_id,installation_id,organization_namespace_id,organization_id,kind,max_role)
SELECT namespace_id,id,organization_namespace_id,organization_id,'organization','admin' FROM app_installations;
INSERT INTO grants (resource_namespace_id,resource_id,resource_kind,organization_namespace_id,organization_id,grantee_namespace_id,grantee_id,grantee_kind,role)
VALUES (:'owner_namespace','20000000-0000-7000-8000-000000000001','organization',:'owner_namespace','20000000-0000-7000-8000-000000000001',:'owner_namespace','90000000-0000-7000-8000-000000000001','installation','admin');
INSERT INTO agent_consents (user_id,installation_namespace_id,installation_id,organization_namespace_id,organization_id)
VALUES ('10000000-0000-7000-8000-000000000001',:'owner_namespace','90000000-0000-7000-8000-000000000001',:'owner_namespace','20000000-0000-7000-8000-000000000001');
INSERT INTO invitations (namespace_id,id,organization_namespace_id,organization_id,email,expires_at,invited_by_id)
VALUES (:'owner_namespace','30000000-0000-7000-8000-000000000001',:'owner_namespace','20000000-0000-7000-8000-000000000001','invitee@example.test',now()+interval '1 hour','10000000-0000-7000-8000-000000000001');
INSERT INTO share_links (namespace_id,id,organization_namespace_id,organization_id,created_by_id)
VALUES (:'owner_namespace','70000000-0000-7000-8000-000000000001',:'owner_namespace','20000000-0000-7000-8000-000000000001','10000000-0000-7000-8000-000000000001');
SET CONSTRAINTS ALL IMMEDIATE;
SELECT set_config('app.app_namespace_id', :'owner_namespace', true), set_config('app.app_id','80000000-0000-7000-8000-000000000001',true),
  set_config('app.installation_namespace_id', :'owner_namespace', true), set_config('app.installation_id','90000000-0000-7000-8000-000000000001',true),
  set_config('app.bot_list','resources:read,organizations:read,organizations:delete',true);
SET ROLE delegated;
SELECT is((SELECT count(*) FROM authz.organizations_with('admin')), 1::bigint, 'Delegated caller has administrator reach in the target organization');
SELECT lives_ok($query$DELETE FROM organizations WHERE id='20000000-0000-7000-8000-000000000001'$query$, 'Delegated administrator deletes an organization with registry children');
RESET ROLE;
SELECT is((SELECT count(*) FROM organizations), 1::bigint, 'Only the other organization remains');
SELECT is((SELECT count(*) FROM apps), 0::bigint, 'Organization deletion withdraws its apps');
SELECT is((SELECT count(*) FROM app_installations), 0::bigint, 'Organization deletion withdraws installations in both organizations');
SELECT is((SELECT count(*) FROM installation_permissions), 0::bigint, 'Installation permissions follow their installations');
SELECT is((SELECT count(*) FROM invitations), 0::bigint, 'Invitations follow their organization');
SELECT is((SELECT count(*) FROM share_links), 0::bigint, 'Share links follow their organization');
SELECT is((SELECT count(*) FROM agent_consents), 0::bigint, 'Consents follow their installations');
SELECT * FROM finish();
ROLLBACK;
