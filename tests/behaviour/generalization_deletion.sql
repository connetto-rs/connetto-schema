\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT no_plan();
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AS owner_namespace,
 pg_temp.namespace_of('10000000-0000-7000-8000-000000000002') AS retired_namespace \gset
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SELECT pg_temp.found_organization(:'owner_namespace','20000000-0000-7000-8000-000000000001');
SELECT pg_temp.found_organization(:'owner_namespace','20000000-0000-7000-8000-000000000002');
INSERT INTO teams (namespace_id,id,organization_namespace_id,organization_id)
VALUES (:'owner_namespace','60000000-0000-7000-8000-000000000001',:'owner_namespace','20000000-0000-7000-8000-000000000001');
INSERT INTO share_links (namespace_id,id,organization_namespace_id,organization_id,created_by_id)
VALUES (:'owner_namespace','70000000-0000-7000-8000-000000000001',:'owner_namespace','20000000-0000-7000-8000-000000000001','10000000-0000-7000-8000-000000000001');
INSERT INTO apps (namespace_id,id,organization_namespace_id,organization_id,name)
VALUES (:'owner_namespace','80000000-0000-7000-8000-000000000001',:'owner_namespace','20000000-0000-7000-8000-000000000001','Generalization');
INSERT INTO app_list_versions (app_namespace_id,app_id,organization_namespace_id,organization_id,version)
SELECT namespace_id,id,organization_namespace_id,organization_id,1 FROM apps;
INSERT INTO app_installations (namespace_id,id,app_namespace_id,app_id,organization_namespace_id,organization_id,accepted_version)
SELECT namespace_id,'90000000-0000-7000-8000-000000000001',namespace_id,id,organization_namespace_id,organization_id,1 FROM apps;
SELECT owned_namespace_id AS installation_namespace FROM app_installations \gset
SET CONSTRAINTS ALL IMMEDIATE;
SAVEPOINT deletion_probe;
INSERT INTO grants (resource_namespace_id,resource_id,resource_kind,organization_namespace_id,organization_id,grantee_namespace_id,grantee_id,grantee_kind,role)
VALUES (:'owner_namespace','20000000-0000-7000-8000-000000000001','organization',:'owner_namespace','20000000-0000-7000-8000-000000000001',:'owner_namespace','20000000-0000-7000-8000-000000000002','organization','reader');
SELECT lives_ok($query$DELETE FROM organizations WHERE id='20000000-0000-7000-8000-000000000002'$query$, 'organizations deletes from its subtype side');
SELECT is((SELECT count(*) FROM organizations WHERE id='20000000-0000-7000-8000-000000000002'),0::bigint,'organizations subtype is removed');
SELECT is((SELECT count(*) FROM grantees WHERE id='20000000-0000-7000-8000-000000000002'),0::bigint,'organizations grantee is removed');
SELECT is((SELECT count(*) FROM grants WHERE grantee_id='20000000-0000-7000-8000-000000000002'),0::bigint,'organizations grants are removed');
ROLLBACK TO deletion_probe;
SAVEPOINT deletion_probe;
INSERT INTO grants (resource_namespace_id,resource_id,resource_kind,organization_namespace_id,organization_id,grantee_namespace_id,grantee_id,grantee_kind,role)
VALUES (:'owner_namespace','20000000-0000-7000-8000-000000000001','organization',:'owner_namespace','20000000-0000-7000-8000-000000000001',:'owner_namespace','20000000-0000-7000-8000-000000000002','organization','reader');
SELECT lives_ok($query$DELETE FROM grantees WHERE id='20000000-0000-7000-8000-000000000002'$query$, 'organizations deletes from its grantee side');
SELECT is((SELECT count(*) FROM organizations WHERE id='20000000-0000-7000-8000-000000000002'),0::bigint,'organizations subtype is removed');
SELECT is((SELECT count(*) FROM grantees WHERE id='20000000-0000-7000-8000-000000000002'),0::bigint,'organizations grantee is removed');
SELECT is((SELECT count(*) FROM grants WHERE grantee_id='20000000-0000-7000-8000-000000000002'),0::bigint,'organizations grants are removed');
ROLLBACK TO deletion_probe;
SAVEPOINT deletion_probe;
INSERT INTO grants (resource_namespace_id,resource_id,resource_kind,organization_namespace_id,organization_id,grantee_namespace_id,grantee_id,grantee_kind,role)
VALUES (:'owner_namespace','20000000-0000-7000-8000-000000000001','organization',:'owner_namespace','20000000-0000-7000-8000-000000000001',:'owner_namespace','60000000-0000-7000-8000-000000000001','team','reader');
SELECT lives_ok($query$DELETE FROM teams WHERE id='60000000-0000-7000-8000-000000000001'$query$, 'teams deletes from its subtype side');
SELECT is((SELECT count(*) FROM teams WHERE id='60000000-0000-7000-8000-000000000001'),0::bigint,'teams subtype is removed');
SELECT is((SELECT count(*) FROM grantees WHERE id='60000000-0000-7000-8000-000000000001'),0::bigint,'teams grantee is removed');
SELECT is((SELECT count(*) FROM grants WHERE grantee_id='60000000-0000-7000-8000-000000000001'),0::bigint,'teams grants are removed');
ROLLBACK TO deletion_probe;
SAVEPOINT deletion_probe;
INSERT INTO grants (resource_namespace_id,resource_id,resource_kind,organization_namespace_id,organization_id,grantee_namespace_id,grantee_id,grantee_kind,role)
VALUES (:'owner_namespace','20000000-0000-7000-8000-000000000001','organization',:'owner_namespace','20000000-0000-7000-8000-000000000001',:'owner_namespace','60000000-0000-7000-8000-000000000001','team','reader');
SELECT lives_ok($query$DELETE FROM grantees WHERE id='60000000-0000-7000-8000-000000000001'$query$, 'teams deletes from its grantee side');
SELECT is((SELECT count(*) FROM teams WHERE id='60000000-0000-7000-8000-000000000001'),0::bigint,'teams subtype is removed');
SELECT is((SELECT count(*) FROM grantees WHERE id='60000000-0000-7000-8000-000000000001'),0::bigint,'teams grantee is removed');
SELECT is((SELECT count(*) FROM grants WHERE grantee_id='60000000-0000-7000-8000-000000000001'),0::bigint,'teams grants are removed');
ROLLBACK TO deletion_probe;
SAVEPOINT deletion_probe;
INSERT INTO grants (resource_namespace_id,resource_id,resource_kind,organization_namespace_id,organization_id,grantee_namespace_id,grantee_id,grantee_kind,role)
VALUES (:'owner_namespace','20000000-0000-7000-8000-000000000001','organization',:'owner_namespace','20000000-0000-7000-8000-000000000001',:'owner_namespace','70000000-0000-7000-8000-000000000001','link','reader');
SELECT lives_ok($query$DELETE FROM share_links WHERE id='70000000-0000-7000-8000-000000000001'$query$, 'share_links deletes from its subtype side');
SELECT is((SELECT count(*) FROM share_links WHERE id='70000000-0000-7000-8000-000000000001'),0::bigint,'share_links subtype is removed');
SELECT is((SELECT count(*) FROM grantees WHERE id='70000000-0000-7000-8000-000000000001'),0::bigint,'share_links grantee is removed');
SELECT is((SELECT count(*) FROM grants WHERE grantee_id='70000000-0000-7000-8000-000000000001'),0::bigint,'share_links grants are removed');
ROLLBACK TO deletion_probe;
SAVEPOINT deletion_probe;
INSERT INTO grants (resource_namespace_id,resource_id,resource_kind,organization_namespace_id,organization_id,grantee_namespace_id,grantee_id,grantee_kind,role)
VALUES (:'owner_namespace','20000000-0000-7000-8000-000000000001','organization',:'owner_namespace','20000000-0000-7000-8000-000000000001',:'owner_namespace','70000000-0000-7000-8000-000000000001','link','reader');
SELECT lives_ok($query$DELETE FROM grantees WHERE id='70000000-0000-7000-8000-000000000001'$query$, 'share_links deletes from its grantee side');
SELECT is((SELECT count(*) FROM share_links WHERE id='70000000-0000-7000-8000-000000000001'),0::bigint,'share_links subtype is removed');
SELECT is((SELECT count(*) FROM grantees WHERE id='70000000-0000-7000-8000-000000000001'),0::bigint,'share_links grantee is removed');
SELECT is((SELECT count(*) FROM grants WHERE grantee_id='70000000-0000-7000-8000-000000000001'),0::bigint,'share_links grants are removed');
ROLLBACK TO deletion_probe;
SAVEPOINT deletion_probe;
INSERT INTO grants (resource_namespace_id,resource_id,resource_kind,organization_namespace_id,organization_id,grantee_namespace_id,grantee_id,grantee_kind,role)
VALUES (:'owner_namespace','20000000-0000-7000-8000-000000000001','organization',:'owner_namespace','20000000-0000-7000-8000-000000000001',:'owner_namespace','90000000-0000-7000-8000-000000000001','installation','reader');
SELECT lives_ok($query$DELETE FROM app_installations WHERE id='90000000-0000-7000-8000-000000000001'$query$, 'app_installations deletes from its subtype side');
SELECT is((SELECT count(*) FROM app_installations WHERE id='90000000-0000-7000-8000-000000000001'),0::bigint,'app_installations subtype is removed');
SELECT is((SELECT count(*) FROM grantees WHERE id='90000000-0000-7000-8000-000000000001'),0::bigint,'app_installations grantee is removed');
SELECT is((SELECT count(*) FROM grants WHERE grantee_id='90000000-0000-7000-8000-000000000001'),0::bigint,'app_installations grants are removed');
ROLLBACK TO deletion_probe;
SAVEPOINT deletion_probe;
INSERT INTO grants (resource_namespace_id,resource_id,resource_kind,organization_namespace_id,organization_id,grantee_namespace_id,grantee_id,grantee_kind,role)
VALUES (:'owner_namespace','20000000-0000-7000-8000-000000000001','organization',:'owner_namespace','20000000-0000-7000-8000-000000000001',:'owner_namespace','90000000-0000-7000-8000-000000000001','installation','reader');
SELECT lives_ok($query$DELETE FROM grantees WHERE id='90000000-0000-7000-8000-000000000001'$query$, 'app_installations deletes from its grantee side');
SELECT is((SELECT count(*) FROM app_installations WHERE id='90000000-0000-7000-8000-000000000001'),0::bigint,'app_installations subtype is removed');
SELECT is((SELECT count(*) FROM grantees WHERE id='90000000-0000-7000-8000-000000000001'),0::bigint,'app_installations grantee is removed');
SELECT is((SELECT count(*) FROM grants WHERE grantee_id='90000000-0000-7000-8000-000000000001'),0::bigint,'app_installations grants are removed');
ROLLBACK TO deletion_probe;
DELETE FROM app_installations;
SELECT is((SELECT count(*) FROM namespaces WHERE id=:'installation_namespace'),1::bigint,'An uninstalled app leaves its key allocator');
DELETE FROM users WHERE id='10000000-0000-7000-8000-000000000002';
SELECT is((SELECT count(*) FROM namespaces WHERE id=:'retired_namespace'),1::bigint,'A deleted user leaves its key allocator');
SELECT * FROM finish();
ROLLBACK;
