\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
SELECT no_plan();
CREATE TEMP TABLE operation_cases (kind TEXT, command TEXT, permitted BOOLEAN, description TEXT);
INSERT INTO operation_cases
SELECT kind, format('SELECT * FROM %I LIMIT 0', relation.relname),
  NOT EXISTS (SELECT FROM pg_attribute attribute WHERE attribute.attrelid=relation.oid
    AND attribute.attnum>0 AND NOT attribute.attisdropped
    AND NOT has_column_privilege(kind,relation.oid,attribute.attnum,'SELECT')),
  kind || ' executes read on ' || relation.relname
FROM pg_class relation JOIN pg_namespace namespace ON namespace.oid = relation.relnamespace
CROSS JOIN (VALUES ('anon'), ('authenticated'), ('bot_installation'), ('bot'), ('delegated')) kinds(kind)
WHERE namespace.nspname = 'public' AND relation.relkind IN ('r', 'v');
INSERT INTO operation_cases
SELECT kind, format('DELETE FROM %I WHERE false', relation.relname), has_table_privilege(kind, relation.oid, 'DELETE'), kind || ' executes delete on ' || relation.relname
FROM pg_class relation JOIN pg_namespace namespace ON namespace.oid = relation.relnamespace
CROSS JOIN (VALUES ('anon'), ('authenticated'), ('bot_installation'), ('bot'), ('delegated')) kinds(kind)
WHERE namespace.nspname = 'public' AND relation.relkind IN ('r', 'v');
INSERT INTO operation_cases
SELECT kind,
  format('INSERT INTO %I (%s) SELECT %s WHERE false', relation.relname,
    string_agg(format('%I', attribute.attname), ', ' ORDER BY attribute.attnum),
    string_agg('NULL::' || format_type(attribute.atttypid, attribute.atttypmod), ', ' ORDER BY attribute.attnum)),
  bool_or(has_column_privilege(kind, relation.oid, attribute.attnum, 'INSERT')),
  kind || ' executes insert on ' || relation.relname
FROM pg_class relation JOIN pg_namespace namespace ON namespace.oid = relation.relnamespace
JOIN pg_attribute attribute ON attribute.attrelid = relation.oid
CROSS JOIN (VALUES ('anon'), ('authenticated'), ('bot_installation'), ('bot'), ('delegated')) kinds(kind)
WHERE namespace.nspname = 'public' AND relation.relkind IN ('r', 'v')
  AND attribute.attnum > 0 AND NOT attribute.attisdropped AND attribute.attgenerated = '' AND attribute.attidentity = ''
  AND (has_column_privilege(kind, relation.oid, attribute.attnum, 'INSERT') OR NOT has_any_column_privilege(kind, relation.oid, 'INSERT'))
GROUP BY kind, relation.relname;
INSERT INTO operation_cases
SELECT kind,
  format('UPDATE %I SET %s WHERE false', relation.relname,
    string_agg(format('%I = %I', attribute.attname, attribute.attname), ', ' ORDER BY attribute.attnum)),
  bool_or(has_column_privilege(kind, relation.oid, attribute.attnum, 'UPDATE')),
  kind || ' executes update on ' || relation.relname
FROM pg_class relation JOIN pg_namespace namespace ON namespace.oid = relation.relnamespace
JOIN pg_attribute attribute ON attribute.attrelid = relation.oid
CROSS JOIN (VALUES ('anon'), ('authenticated'), ('bot_installation'), ('bot'), ('delegated')) kinds(kind)
WHERE namespace.nspname = 'public' AND relation.relkind IN ('r', 'v')
  AND attribute.attnum > 0 AND NOT attribute.attisdropped AND attribute.attgenerated = '' AND attribute.attidentity = ''
  AND (has_column_privilege(kind, relation.oid, attribute.attnum, 'UPDATE') OR NOT has_any_column_privilege(kind, relation.oid, 'UPDATE'))
GROUP BY kind, relation.relname;
GRANT SELECT ON operation_cases TO anon, authenticated, bot_installation, bot, delegated;
CREATE FUNCTION pg_temp.run_kind_operations() RETURNS SETOF TEXT LANGUAGE plpgsql AS $$
DECLARE
  operation_case RECORD;
BEGIN
  FOR operation_case IN SELECT * FROM operation_cases ORDER BY kind, description LOOP
    PERFORM set_config('role', operation_case.kind, true);
    IF operation_case.permitted THEN
      RETURN NEXT test_tools.lives_ok(operation_case.command, operation_case.description);
    ELSE
      RETURN NEXT test_tools.throws_ok(operation_case.command, '42501', NULL, operation_case.description);
    END IF;
    RESET ROLE;
  END LOOP;
END
$$;
SELECT * FROM pg_temp.run_kind_operations();
SELECT * FROM finish();
ROLLBACK;
