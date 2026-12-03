\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
SELECT plan(26);

SELECT ok(EXISTS (SELECT FROM pg_roles WHERE rolname = kind), kind || ' exists')
FROM unnest(ARRAY['anon', 'authenticated', 'bot_installation', 'bot', 'delegated']) AS kinds(kind);

SELECT ok(COALESCE((
  SELECT NOT rolcanlogin AND NOT rolsuper AND NOT rolbypassrls
    AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication
    AND NOT EXISTS (SELECT FROM pg_auth_members WHERE member = pg_roles.oid)
  FROM pg_roles WHERE rolname = kind
), FALSE), kind || ' has no login, privileged attributes or inherited roles')
FROM unnest(ARRAY['anon', 'authenticated', 'bot_installation', 'bot', 'delegated']) AS kinds(kind);

SELECT ok(NOT EXISTS (
  SELECT FROM pg_namespace namespace
  WHERE namespace.nspname IN ('authz_private', 'authz_write')
    AND (has_schema_privilege(kind, namespace.oid, 'USAGE')
      OR has_schema_privilege(kind, namespace.oid, 'CREATE'))
), kind || ' cannot access internal helper schemas')
FROM unnest(ARRAY['anon', 'authenticated', 'bot_installation', 'bot', 'delegated']) AS kinds(kind);

SELECT ok(has_schema_privilege(kind, 'authz', 'USAGE') AND NOT EXISTS (
  SELECT FROM pg_namespace namespace
  WHERE namespace.nspname IN ('public', 'authz', 'authz_private', 'authz_write')
    AND has_schema_privilege(kind, namespace.oid, 'CREATE')
), kind || ' can resolve public helpers without creating application objects')
FROM unnest(ARRAY['anon', 'authenticated', 'bot_installation', 'bot', 'delegated']) AS kinds(kind);


SELECT ok(NOT EXISTS (
  SELECT FROM pg_proc routine
  JOIN pg_namespace namespace ON namespace.oid = routine.pronamespace
  WHERE namespace.nspname = 'authz_private'
    AND has_function_privilege(kind, routine.oid, 'EXECUTE')
), kind || ' cannot spoof a private helper kind')
FROM unnest(ARRAY['anon', 'authenticated', 'bot_installation', 'bot', 'delegated']) AS kinds(kind);
SELECT ok(NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'app'), 'the undifferentiated caller role is absent');
SELECT * FROM finish();
ROLLBACK;
