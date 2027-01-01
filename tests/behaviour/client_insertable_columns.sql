\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
SELECT plan(3);

-- A replica fills every column of the row it inserts and uploads all of them.
CREATE TEMP VIEW refused_columns AS
SELECT format('%s %s.%s', kind, relation.relname, attribute.attname) AS refused,
  attribute.attnum = ANY(primary_key.conkey) AS is_key,
  attribute.attnotnull AND NOT attribute.atthasdef AND attribute.attidentity = '' AS is_required,
  pg_get_expr(stored.adbin, stored.adrelid) AS default_expression
FROM pg_class relation
CROSS JOIN unnest(ARRAY['anon', 'authenticated', 'bot', 'bot_installation', 'delegated']) AS kinds(kind)
JOIN pg_attribute attribute ON attribute.attrelid = relation.oid AND attribute.attnum > 0 AND NOT attribute.attisdropped
LEFT JOIN pg_constraint primary_key ON primary_key.conrelid = relation.oid AND primary_key.contype = 'p'
LEFT JOIN pg_attrdef stored ON stored.adrelid = relation.oid AND stored.adnum = attribute.attnum
WHERE relation.relnamespace = 'public'::regnamespace AND relation.relkind IN ('r', 'p') AND attribute.attgenerated = ''
  AND has_any_column_privilege(kind, relation.oid, 'INSERT')
  AND NOT has_column_privilege(kind, relation.oid, attribute.attnum, 'INSERT');

SELECT is_empty('SELECT refused FROM refused_columns WHERE is_key',
  'a caller kind that inserts into a table may insert its whole primary key');
SELECT is_empty('SELECT refused FROM refused_columns WHERE is_required',
  'a caller kind that inserts into a table may insert every required column without a default');
-- The replica computes its own value of such a default, and the server stores another.
SELECT is_empty($$SELECT refused, default_expression FROM refused_columns
    WHERE default_expression !~ '^(''[^'']*''|-?[0-9.]+|true|false)(::[a-z_. ]+)?$'$$,
  'a caller kind that inserts into a table may insert every column whose default is computed');

SELECT * FROM finish();
ROLLBACK;
