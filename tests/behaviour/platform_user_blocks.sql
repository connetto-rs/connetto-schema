BEGIN;
SET search_path = public, authz, test_tools;
\i /schema/tests/fixture.sql
SELECT no_plan();
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001', '10000000-0000-7000-8000-000000000002');
SELECT pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AS namespace \gset
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SET ROLE authenticated;
SELECT pg_temp.found_organization(:'namespace', '20000000-0000-7000-8000-000000000001');
RESET ROLE;
INSERT INTO platform_operators VALUES ('10000000-0000-7000-8000-000000000002');
INSERT INTO apps(namespace_id,id,organization_namespace_id,organization_id,name) VALUES
(:'namespace','80000000-0000-7000-8000-000000000001',:'namespace','20000000-0000-7000-8000-000000000001','consent test');
INSERT INTO app_list_versions(app_namespace_id,app_id,organization_namespace_id,organization_id,version) VALUES
(:'namespace','80000000-0000-7000-8000-000000000001',:'namespace','20000000-0000-7000-8000-000000000001',1);
INSERT INTO app_installations(namespace_id,id,app_namespace_id,app_id,organization_namespace_id,organization_id,accepted_version) VALUES
(:'namespace','90000000-0000-7000-8000-000000000001',:'namespace','80000000-0000-7000-8000-000000000001',:'namespace','20000000-0000-7000-8000-000000000001',1),
(:'namespace','90000000-0000-7000-8000-000000000002',:'namespace','80000000-0000-7000-8000-000000000001',:'namespace','20000000-0000-7000-8000-000000000001',1);
INSERT INTO agent_consents(user_id,installation_namespace_id,installation_id,organization_namespace_id,organization_id)
SELECT '10000000-0000-7000-8000-000000000001',namespace_id,id,organization_namespace_id,organization_id FROM app_installations;
SET CONSTRAINTS ALL IMMEDIATE;
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
INSERT INTO platform_user_blocks(id,reason) VALUES ('10000000-0000-7000-8000-000000000001','operator review');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SELECT is((SELECT count(*) FROM platform_user_blocks),1::bigint,'blocked user reads own sanction');
SELECT is((SELECT count(*) FROM users),0::bigint,'blocked user cannot read own user');
SELECT is((SELECT count(*) FROM resources),0::bigint,'blocked user cannot read resources');
SELECT is((SELECT count(*) FROM agent_consents),2::bigint,'blocked user reads own consents');
SELECT results_eq($query$DELETE FROM agent_consents WHERE installation_id='90000000-0000-7000-8000-000000000001' RETURNING installation_id::text$query$,
  $expected$VALUES ('90000000-0000-7000-8000-000000000001'::text)$expected$,'blocked user revokes one consent');
SELECT is((SELECT count(*) FROM agent_consents),1::bigint,'targeted revocation keeps the other consent');
SELECT throws_ok($query$INSERT INTO platform_user_blocks(id,reason) VALUES ('10000000-0000-7000-8000-000000000002','retaliation')$query$,'42501',NULL,'blocked user cannot impose sanctions');
RESET ROLE;
SELECT is((SELECT actor_id FROM platform_audit_events WHERE table_name='platform_user_blocks' ORDER BY id DESC LIMIT 1),'10000000-0000-7000-8000-000000000002'::uuid,'sanction audit names imposing operator');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
UPDATE platform_user_blocks SET expires_at=now() WHERE id='10000000-0000-7000-8000-000000000001';
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SELECT is((SELECT count(*) FROM users WHERE id='10000000-0000-7000-8000-000000000001'),1::bigint,'expiry equality admits user');
RESET ROLE;
SELECT results_eq($query$SELECT operation::text,session_id,reason FROM account_events
  WHERE user_id='10000000-0000-7000-8000-000000000001' AND operation IN ('banned','ban_lifted') ORDER BY id$query$,
  $expected$VALUES ('banned',NULL::uuid,'operator review'::text),('banned',NULL::uuid,'operator review'::text)$expected$,
  'operator writes record a banned event for the block and for its changed expiry');
UPDATE platform_user_blocks SET expires_at=NULL;
SELECT set_config('app.app_namespace_id', :'namespace', true), set_config('app.app_id','80000000-0000-7000-8000-000000000001',true),
  set_config('app.installation_namespace_id', :'namespace',true), set_config('app.installation_id','90000000-0000-7000-8000-000000000002',true),
  set_config('app.bot_list','resources:read',true);
SET ROLE delegated;
SELECT is((SELECT count(*) FROM platform_user_blocks),1::bigint,'delegated user sees own ban outside list cap');
SELECT is((SELECT count(*) FROM resources),0::bigint,'delegation cannot evade platform ban');
RESET ROLE;
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='platform_user_blocks'::regclass AND contype='f'),'platform sanctions have no foreign keys');
SELECT pg_temp.act('10000000-0000-7000-8000-000000000002');
SET ROLE authenticated;
DELETE FROM platform_user_blocks WHERE id='10000000-0000-7000-8000-000000000001';
RESET ROLE;
SELECT results_eq($query$SELECT operation::text,session_id,reason FROM account_events
  WHERE user_id='10000000-0000-7000-8000-000000000001' AND operation='ban_lifted'$query$,
  $expected$VALUES ('ban_lifted',NULL::uuid,NULL::text)$expected$,'an operator deleting a block records ban_lifted');
SELECT * FROM finish();
ROLLBACK;
