BEGIN;
SET search_path = public, authz, test_tools;
SELECT no_plan();

SET ROLE bot;
SELECT is(authz.acting_app_namespace_id(), NULL::UUID, 'absent app namespace is null');
SELECT is(authz.acting_app_id(), NULL::UUID, 'absent app id is null');
RESET ROLE;

SET LOCAL app.app_namespace_id = '';
SET LOCAL app.app_id = '';
SET ROLE bot_installation;
SELECT is(authz.acting_app_namespace_id(), NULL::UUID, 'empty app namespace is null');
SELECT is(authz.acting_app_id(), NULL::UUID, 'empty app id is null');
RESET ROLE;

SET LOCAL app.app_namespace_id = '10000000-0000-7000-8000-000000000001';
SET LOCAL app.app_id = '80000000-0000-7000-8000-000000000001';
SET ROLE bot;
SELECT is(authz.acting_app_namespace_id(), '10000000-0000-7000-8000-000000000001'::UUID, 'bot reads typed app namespace');
SELECT is(authz.acting_app_id(), '80000000-0000-7000-8000-000000000001'::UUID, 'bot reads typed app id');
RESET ROLE;
SET ROLE bot_installation;
SELECT is(authz.acting_app_namespace_id(), '10000000-0000-7000-8000-000000000001'::UUID, 'installation reads typed app namespace');
SELECT is(authz.acting_app_id(), '80000000-0000-7000-8000-000000000001'::UUID, 'installation reads typed app id');
RESET ROLE;
SET ROLE delegated;
SELECT is(authz.acting_app_namespace_id(), '10000000-0000-7000-8000-000000000001'::UUID, 'delegated reads typed app namespace');
SELECT is(authz.acting_app_id(), '80000000-0000-7000-8000-000000000001'::UUID, 'delegated reads typed app id');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
