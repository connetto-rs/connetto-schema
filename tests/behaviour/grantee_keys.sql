\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(34);

SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001','10000000-0000-7000-8000-000000000002');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
INSERT INTO teams (namespace_id, id, organization_namespace_id, organization_id) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '30000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001');
INSERT INTO apps (id, organization_namespace_id, organization_id, name, namespace_id) VALUES
  ('80000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', 'key app', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'));
RESET ROLE;
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
  SELECT namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
SET ROLE authenticated;
INSERT INTO app_installations (namespace_id, id, app_id, organization_namespace_id, organization_id, app_namespace_id, accepted_version) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '90000000-0000-7000-8000-000000000001', '80000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 1);
INSERT INTO share_links (namespace_id, id, organization_namespace_id, organization_id, created_by_id) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'a0000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001');
RESET ROLE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
SELECT pg_temp.found_organization(pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'),'20000000-0000-7000-8000-000000000002');
INSERT INTO teams(namespace_id,id,organization_namespace_id,organization_id) VALUES
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'),'30000000-0000-7000-8000-000000000002',pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'),'20000000-0000-7000-8000-000000000002');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SELECT throws_ok(format('INSERT INTO organizations(namespace_id,id,created_by_id) VALUES (%L,%L,%L)',namespace,identifier,'10000000-0000-7000-8000-000000000001'),'42501',NULL,'organization refuses ' || label || ' before namespace constraints')
FROM (VALUES
  ('ffffffff-ffff-7fff-8fff-ffffffffffff'::uuid,'20000000-0000-7000-8000-000000000009','absent namespace'),
  ('bc3cf2e2-768c-4af9-bf86-65f23378a212'::uuid,'20000000-0000-7000-8000-000000000009','reserved namespace'),
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'),'30000000-0000-7000-8000-000000000002','foreign kind collision')
) AS attempts(namespace,identifier,label);
SELECT throws_ok(format('INSERT INTO teams(namespace_id,id,organization_namespace_id,organization_id) VALUES (%L,%L,%L,%L)',namespace,identifier,pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'),'20000000-0000-7000-8000-000000000001'),'42501',NULL,'team refuses ' || label || ' before namespace constraints')
FROM (VALUES
  ('ffffffff-ffff-7fff-8fff-ffffffffffff'::uuid,'30000000-0000-7000-8000-000000000009','absent namespace'),
  ('bc3cf2e2-768c-4af9-bf86-65f23378a212'::uuid,'30000000-0000-7000-8000-000000000009','reserved namespace'),
  (pg_temp.namespace_of('10000000-0000-7000-8000-000000000002'),'20000000-0000-7000-8000-000000000002','foreign kind collision')
) AS attempts(namespace,identifier,label);
SELECT throws_ok($statement$INSERT INTO organizations(namespace_id,id,created_by_id) VALUES(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'),'30000000-0000-7000-8000-000000000001','10000000-0000-7000-8000-000000000001')$statement$,'23503',NULL,'authorized organization collision fails the subtype key');
SELECT throws_ok($statement$INSERT INTO teams(namespace_id,id,organization_namespace_id,organization_id) VALUES(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'),'20000000-0000-7000-8000-000000000001',pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'),'20000000-0000-7000-8000-000000000001')$statement$,'23503',NULL,'authorized team collision fails the subtype key');
RESET ROLE;
SELECT count(*) AS grantee_count FROM grantees \gset
SET ROLE authenticated;
SELECT lives_ok($statement$INSERT INTO organizations(namespace_id,id,created_by_id) VALUES(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'),'20000000-0000-7000-8000-000000000001','10000000-0000-7000-8000-000000000001') ON CONFLICT DO NOTHING; SET CONSTRAINTS ALL IMMEDIATE; SET CONSTRAINTS ALL DEFERRED$statement$,'organization skipped on its key satisfies commit constraints');
RESET ROLE;
SELECT is((SELECT count(*) FROM grantees),(:grantee_count)::bigint,'skipped organization leaves grantees unchanged');
SET ROLE authenticated;
SELECT lives_ok($statement$INSERT INTO teams(namespace_id,id,organization_namespace_id,organization_id) VALUES(pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'),'30000000-0000-7000-8000-000000000001',pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'),'20000000-0000-7000-8000-000000000001') ON CONFLICT DO NOTHING; SET CONSTRAINTS ALL IMMEDIATE; SET CONSTRAINTS ALL DEFERRED$statement$,'team skipped on its key satisfies commit constraints');
RESET ROLE;
SELECT is((SELECT count(*) FROM grantees),(:grantee_count)::bigint,'skipped team leaves grantees unchanged');
SELECT is((SELECT count(*) FROM pg_constraint WHERE conrelid IN ('organizations'::regclass,'teams'::regclass) AND confrelid='grantees'::regclass AND contype='f' AND NOT condeferrable),2::bigint,'organization and team grantee keys are immediate');
SELECT ok(EXISTS (SELECT FROM organizations organization JOIN grantees grantee USING(namespace_id,id,kind)),'organization has its grantee before transaction end');
SELECT ok(EXISTS (SELECT FROM teams team JOIN grantees grantee USING(namespace_id,id,kind)),'team has its grantee before transaction end');
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;

-- A subtype row never commits without its grantee row.
SELECT throws_ok($statement$INSERT INTO grantees (namespace_id, id, kind) VALUES ('bc3cf2e2-768c-4af9-bf86-65f23378a212', '10000000-0000-7000-8000-000000000001', 'user')$statement$, '23514', NULL, 'a user cannot be a grantee');
SAVEPOINT grantee_deletion;
DELETE FROM grantees WHERE id = '20000000-0000-7000-8000-000000000001';
SET CONSTRAINTS ALL IMMEDIATE;
SELECT count(*) AS subtype_count FROM organizations WHERE id = '20000000-0000-7000-8000-000000000001' \gset
ROLLBACK TO SAVEPOINT grantee_deletion;
RELEASE SAVEPOINT grantee_deletion;
SELECT is((:subtype_count)::BIGINT, 0::BIGINT, 'deleting its grantee deletes the organization');
SAVEPOINT grantee_deletion;
DELETE FROM grantees WHERE id = '30000000-0000-7000-8000-000000000001';
SET CONSTRAINTS ALL IMMEDIATE;
SELECT count(*) AS subtype_count FROM teams WHERE id = '30000000-0000-7000-8000-000000000001' \gset
ROLLBACK TO SAVEPOINT grantee_deletion;
RELEASE SAVEPOINT grantee_deletion;
SELECT is((:subtype_count)::BIGINT, 0::BIGINT, 'deleting its grantee deletes the team');
SAVEPOINT grantee_deletion;
DELETE FROM grantees WHERE id = '90000000-0000-7000-8000-000000000001';
SET CONSTRAINTS ALL IMMEDIATE;
SELECT count(*) AS subtype_count FROM app_installations WHERE id = '90000000-0000-7000-8000-000000000001' \gset
ROLLBACK TO SAVEPOINT grantee_deletion;
RELEASE SAVEPOINT grantee_deletion;
SELECT is((:subtype_count)::BIGINT, 0::BIGINT, 'deleting its grantee deletes the installation');
SAVEPOINT grantee_deletion;
DELETE FROM grantees WHERE id = 'a0000000-0000-7000-8000-000000000001';
SET CONSTRAINTS ALL IMMEDIATE;
SELECT count(*) AS subtype_count FROM share_links WHERE id = 'a0000000-0000-7000-8000-000000000001' \gset
ROLLBACK TO SAVEPOINT grantee_deletion;
RELEASE SAVEPOINT grantee_deletion;
SELECT is((:subtype_count)::BIGINT, 0::BIGINT, 'deleting its grantee deletes the share link');
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;

-- The grantee row is written after the insert, so a row the insert skips writes none.
SET ROLE authenticated;
SELECT lives_ok($statement$INSERT INTO share_links (namespace_id, id, organization_namespace_id, organization_id, created_by_id) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'a0000000-0000-7000-8000-000000000001', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001') ON CONFLICT (namespace_id, id) DO NOTHING; SET CONSTRAINTS ALL IMMEDIATE; SET CONSTRAINTS ALL DEFERRED$statement$, 'a share link skipped on its key commits');
RESET ROLE;
SELECT is((SELECT count(*) FROM grantees WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = 'a0000000-0000-7000-8000-000000000001'), 1::bigint, 'a skipped share link keeps one grantee row');
SET ROLE authenticated;
SELECT lives_ok($statement$INSERT INTO share_links (namespace_id, id, organization_namespace_id, organization_id, created_by_id) VALUES (pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), 'a0000000-0000-7000-8000-000000000003', pg_temp.namespace_of('10000000-0000-7000-8000-000000000001'), '20000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000001'); DELETE FROM share_links WHERE namespace_id = pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AND id = 'a0000000-0000-7000-8000-000000000003'; SET CONSTRAINTS ALL IMMEDIATE; SET CONSTRAINTS ALL DEFERRED$statement$, 'a share link created and deleted in one transaction commits');
RESET ROLE;

-- A grantee subtype keeps its key, so no role can leave a grantee row behind by moving the row.
SET ROLE identity_writer;
SELECT throws_ok($statement$UPDATE public.users SET id = '10000000-0000-7000-8000-000000000009' WHERE id = '10000000-0000-7000-8000-000000000001'$statement$, '42501', NULL, 'a user key cannot change');
RESET ROLE;
SET ROLE authz_writer;
SELECT throws_ok($statement$UPDATE public.organizations SET id = '20000000-0000-7000-8000-000000000009' WHERE id = '20000000-0000-7000-8000-000000000001'$statement$, '42501', NULL, 'an organization key cannot change');
RESET ROLE;

-- The owner can still move a row to another key, and the grantee row of the old key goes with it.
SELECT lives_ok($statement$UPDATE share_links SET id = 'a0000000-0000-7000-8000-000000000004' WHERE id = 'a0000000-0000-7000-8000-000000000001'; SET CONSTRAINTS ALL IMMEDIATE; SET CONSTRAINTS ALL DEFERRED$statement$, 'a share link moves onto another key');
SELECT is((SELECT count(*) FROM grantees WHERE id = 'a0000000-0000-7000-8000-000000000001'), 0::bigint, 'a moved share link leaves no grantee row under its old key');
SELECT throws_ok($statement$UPDATE grantees SET kind = 'user' WHERE kind = 'everyone'; SET CONSTRAINTS ALL IMMEDIATE$statement$, '23514', NULL, 'a grantee cannot change into a user');

-- A subtype's kind is derived from its table.
SELECT throws_ok($statement$UPDATE organizations SET kind = 'team'$statement$, '23514', NULL, 'an organization kind remains organization');
SELECT throws_ok($statement$UPDATE app_installations SET kind = 'installation'$statement$, '428C9', NULL, 'an installation kind is never rewritten');
SELECT lives_ok($statement$UPDATE teams SET id='30000000-0000-7000-8000-000000000009' WHERE id='30000000-0000-7000-8000-000000000001'$statement$,'team key change keeps its immediate grantee key');
SELECT is((SELECT count(*) FROM grantees WHERE id='30000000-0000-7000-8000-000000000001'),0::bigint,'team key change removes its previous grantee');
DELETE FROM teams WHERE id='30000000-0000-7000-8000-000000000009';
SELECT is((SELECT count(*) FROM grantees WHERE id='30000000-0000-7000-8000-000000000009'),0::bigint,'team deletion removes its grantee in the transaction');
DELETE FROM organizations WHERE id='20000000-0000-7000-8000-000000000001';
SELECT is((SELECT count(*) FROM grantees WHERE id='20000000-0000-7000-8000-000000000001'),0::bigint,'organization deletion removes its grantee in the transaction');

SET CONSTRAINTS ALL IMMEDIATE;
SELECT * FROM finish();
ROLLBACK;
