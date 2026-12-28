\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT no_plan();
CREATE FUNCTION pg_temp.allows(list TEXT, table_name TEXT, verb authz.list_verb) RETURNS BOOLEAN LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config('app.bot_list', list, true);
  RETURN authz.list_allows(table_name, verb);
END
$$;
GRANT EXECUTE ON FUNCTION pg_temp.allows(TEXT, TEXT, authz.list_verb) TO authenticated, bot;
SET ROLE bot;
SELECT is(current_setting('app.bot_list', true), NULL, 'the session starts with no list');
SELECT ok(NOT authz.list_allows('orders', 'read'), 'an unset list allows nothing');
SELECT ok(NOT pg_temp.allows('', 'orders', 'read'), 'an empty list allows nothing');
SELECT ok(pg_temp.allows('orders:read,orders:insert', 'orders', 'read'), 'a list allows its first entry');
SELECT ok(pg_temp.allows('orders:read,orders:insert', 'orders', 'insert'), 'a list allows its last entry');
SELECT ok(NOT pg_temp.allows('orders:read,orders:insert', 'orders', 'update'), 'a list refuses a verb it does not name');
SELECT ok(NOT pg_temp.allows('orders:read,orders:insert', 'users', 'read'), 'a list refuses a table it does not name');
SELECT ok(pg_temp.allows('_a9:' || verb, '_a9', verb), 'a lone entry allows ' || verb)
FROM unnest(enum_range(NULL::authz.list_verb)) AS verbs (verb);
SELECT ok(NOT pg_temp.allows(list, table_name, 'read'), 'a malformed list allows nothing: ' || quote_literal(list))
FROM (VALUES
  ('*', 'a'), ('orders:read,', 'orders'), ('a:read,B:read', 'a'), ('a:read,B:read', 'B'), ('a:drop', 'a'),
  ('a:read:read', 'a'), ('a:read:read', 'a:read'), ('a"b:read', 'a"b')) AS malformed (list, table_name);
SELECT ok(NOT pg_temp.allows(replace(placed, '?', entry), 'orders', 'read'),
  'one malformed entry refuses the whole list: ' || quote_literal(replace(placed, '?', entry)))
FROM (VALUES (''), ('users'), (':read'), ('read'), ('users:'), ('users:drop'), ('users:READ'), ('users:reads'), ('users:rea'),
  ('Users:read'), ('1users:read'), ('us ers:read'), (' users:read'), ('users:read '), (E'users:read\n'), ('usérs:read'),
  ('us-ers:read'), ('users:read:read'), ('users::read'), ('*')) AS malformed (entry)
CROSS JOIN (VALUES ('orders:read,?'), ('?,orders:read'), ('orders:read,?,orders:read')) AS placement (placed);
RESET ROLE;
SET ROLE authenticated;
SELECT ok(pg_temp.allows('*', 'orders', 'read'), 'the list does not bind an authenticated user');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
