BEGIN;
SET search_path = public, authz, test_tools;
\i /schema/tests/fixture.sql
SELECT no_plan();
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001','10000000-0000-7000-8000-000000000002');
SET ROLE abuse_service;
SELECT authz.impose_platform_user_block('10000000-0000-7000-8000-000000000001',NULL,'refused_grant 3 per 60s','30000000-0000-7000-8000-000000000001');
SELECT results_eq($query$SELECT reason,session_id,expires_at FROM authz.platform_user_block('10000000-0000-7000-8000-000000000001')$query$,
  $expected$VALUES ('refused_grant 3 per 60s'::text,'30000000-0000-7000-8000-000000000001'::uuid,NULL::timestamptz)$expected$,
  'abuse service reads back the reason and starting session of a block');
SELECT throws_ok($query$SELECT count(*) FROM account_events$query$,'42501',NULL,'abuse service cannot read account events');
SELECT authz.impose_platform_user_block('10000000-0000-7000-8000-000000000001',now()+interval '1 day','rejected_write 5 per 60s','30000000-0000-7000-8000-000000000002');
SELECT results_eq($query$SELECT reason,session_id FROM authz.platform_user_block('10000000-0000-7000-8000-000000000001')$query$,
  $expected$VALUES ('rejected_write 5 per 60s'::text,'30000000-0000-7000-8000-000000000002'::uuid)$expected$,
  'a replacing block carries its own reason and starting session');
SELECT authz.impose_platform_user_block('10000000-0000-7000-8000-000000000001',now()+interval '2 days','rejected_write 5 per 60s','30000000-0000-7000-8000-000000000002');
SELECT ok(authz.lift_platform_user_block('10000000-0000-7000-8000-000000000001'),'lifting reports the block');
SELECT ok(NOT authz.lift_platform_user_block('10000000-0000-7000-8000-000000000001'),'lifting again reports no block');
SELECT throws_ok($query$SELECT authz.impose_platform_user_block('10000000-0000-7000-8000-000000000002',NULL,'',NULL)$query$,'23514',NULL,'an empty reason is refused');
SELECT throws_ok($query$SELECT authz.impose_platform_user_block('10000000-0000-7000-8000-000000000002',NULL,repeat('x',256),NULL)$query$,'23514',NULL,'a reason over 255 characters is refused');
SELECT throws_ok($query$SELECT authz.impose_platform_user_block('10000000-0000-7000-8000-000000000002',NULL,NULL,NULL)$query$,'23502',NULL,'a block without a reason is refused');
RESET ROLE;
SELECT results_eq($query$SELECT operation::text,session_id,reason FROM account_events
  WHERE user_id='10000000-0000-7000-8000-000000000001' AND operation IN ('banned','ban_lifted') ORDER BY id$query$,
  $expected$VALUES ('banned','30000000-0000-7000-8000-000000000001'::uuid,'refused_grant 3 per 60s'::text),
    ('banned','30000000-0000-7000-8000-000000000002'::uuid,'rejected_write 5 per 60s'::text),
    ('banned','30000000-0000-7000-8000-000000000002'::uuid,'rejected_write 5 per 60s'::text),
    ('ban_lifted','30000000-0000-7000-8000-000000000002'::uuid,NULL::text)$expected$,
  'each imposed block term records banned and the lift records ban_lifted against the starting session');
SELECT is_empty($query$SELECT FROM account_events WHERE user_id='10000000-0000-7000-8000-000000000002'$query$,'a refused block records no event');
SELECT * FROM finish();
ROLLBACK;
