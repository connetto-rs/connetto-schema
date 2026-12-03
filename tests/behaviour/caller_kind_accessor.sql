\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
SELECT plan(6);
SELECT has_function('authz', 'caller_kind', ARRAY[]::TEXT[], 'caller kind has one accessor');
CREATE FUNCTION pg_temp.caller_kind_from_owner() RETURNS TEXT LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  RETURN authz.caller_kind();
END
$$;
GRANT EXECUTE ON FUNCTION pg_temp.caller_kind_from_owner() TO anon, authenticated, bot, bot_installation, delegated;
SET LOCAL ROLE anon;
SELECT results_eq('SELECT pg_temp.caller_kind_from_owner()', $$VALUES ('anon'::TEXT)$$, 'owner-rights helper retains anon');
SET LOCAL ROLE authenticated;
SELECT results_eq('SELECT pg_temp.caller_kind_from_owner()', $$VALUES ('authenticated'::TEXT)$$, 'owner-rights helper retains authenticated');
SET LOCAL ROLE bot;
SELECT results_eq('SELECT pg_temp.caller_kind_from_owner()', $$VALUES ('bot'::TEXT)$$, 'owner-rights helper retains bot');
SET LOCAL ROLE bot_installation;
SELECT results_eq('SELECT pg_temp.caller_kind_from_owner()', $$VALUES ('bot_installation'::TEXT)$$, 'owner-rights helper retains bot installation');
SET LOCAL ROLE delegated;
SELECT results_eq('SELECT pg_temp.caller_kind_from_owner()', $$VALUES ('delegated'::TEXT)$$, 'owner-rights helper retains delegated');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
