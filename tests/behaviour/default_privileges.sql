\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
SELECT no_plan();

SELECT ok(NOT has_table_privilege(kind, relation.oid, privilege),
  format('%s cannot %s %s', kind, privilege, relation.relname))
FROM pg_class relation
JOIN pg_namespace namespace ON namespace.oid = relation.relnamespace
CROSS JOIN unnest(ARRAY['anon', 'authenticated', 'bot', 'bot_installation', 'delegated', 'authz_mover', 'identity_writer', 'app_registrar']) AS kinds(kind)
CROSS JOIN unnest(ARRAY['TRUNCATE', 'REFERENCES', 'TRIGGER', 'MAINTAIN']) AS privileges(privilege)
WHERE namespace.nspname = 'public' AND relation.relkind IN ('r', 'p')
ORDER BY relation.relname, kind, privilege;

SELECT ok(NOT has_sequence_privilege(kind, relation.oid, privilege),
  format('%s cannot %s sequence %s', kind, privilege, relation.relname))
FROM pg_class relation
JOIN pg_namespace namespace ON namespace.oid = relation.relnamespace
CROSS JOIN unnest(ARRAY['anon', 'authenticated', 'bot', 'bot_installation', 'delegated', 'authz_mover', 'identity_writer', 'app_registrar']) AS kinds(kind)
CROSS JOIN unnest(ARRAY['SELECT', 'UPDATE', 'USAGE']) AS privileges(privilege)
WHERE namespace.nspname = 'public' AND relation.relkind = 'S'
ORDER BY relation.relname, kind, privilege;

SELECT ok(NOT EXISTS (
  SELECT FROM aclexplode(COALESCE(relation.relacl, acldefault(CASE WHEN relation.relkind = 'S' THEN 'S'::"char" ELSE 'r'::"char" END, relation.relowner))) permission
  WHERE permission.grantee = 0
), format('PUBLIC has no privileges on %s', relation.relname))
FROM pg_class relation JOIN pg_namespace namespace ON namespace.oid = relation.relnamespace
WHERE namespace.nspname = 'public' AND relation.relkind IN ('r', 'p', 'S')
ORDER BY relation.relname;

SELECT * FROM finish();
ROLLBACK;
