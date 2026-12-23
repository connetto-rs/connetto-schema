\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
SELECT no_plan();

-- A cluster still carrying the policy-change event trigger and its function.
CREATE FUNCTION public.connetto_policy_changes_trigger() RETURNS event_trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF to_regprocedure('public.connetto_mark_policy_changes()') IS NOT NULL THEN
    PERFORM public.connetto_mark_policy_changes();
  END IF;
END
$$;
CREATE EVENT TRIGGER connetto_policy_changes_trigger ON ddl_command_end
  WHEN TAG IN ('CREATE FUNCTION', 'GRANT', 'REVOKE') EXECUTE FUNCTION public.connetto_policy_changes_trigger();

\set publication connetto_pub_17
\set major 17
\i /schema/layers/connetto/privileged/install.sql
SELECT ok(NOT EXISTS (SELECT FROM pg_event_trigger WHERE evtname = 'connetto_policy_changes_trigger'),
  'install drops a leftover policy-change event trigger');
SELECT ok(to_regprocedure('public.connetto_policy_changes_trigger()') IS NULL,
  'install drops a leftover policy-change trigger function');

\set publication connetto_pub_18
\set major 18
\i /schema/layers/connetto/privileged/install.sql
SELECT is((SELECT count(*) FROM pg_event_trigger WHERE evtname = 'connetto_policy_changes_trigger'), 0::bigint,
  'a second major installs no event trigger');
SELECT set_eq($$SELECT tablename::TEXT FROM pg_publication_tables WHERE pubname = 'connetto_pub_17'$$,
  $$SELECT relname::TEXT FROM pg_class JOIN pg_namespace ON pg_namespace.oid = relnamespace
    WHERE nspname = 'public' AND relkind = 'r' AND relname NOT LIKE 'connetto\_%'
    UNION ALL VALUES ('connetto_policy_changes'), ('connetto_writers'), ('connetto_settlements'), ('connetto_sync_events'),
      ('connetto_sync_event_writes'), ('connetto_sync_event_downloads'),
      ('connetto_file_principal_keys'), ('connetto_file_attachments')$$,
  'the publication carries every core table and the published layer tables');
SELECT set_eq($$SELECT tablename::TEXT FROM pg_publication_tables WHERE pubname = 'connetto_pub_18'$$,
  $$SELECT tablename::TEXT FROM pg_publication_tables WHERE pubname = 'connetto_pub_17'$$, 'each major publishes the same tables');
SELECT is_empty($$SELECT tablename FROM pg_publication_tables JOIN pg_class ON relname = tablename
  WHERE pubname = 'connetto_pub_17' AND relreplident <> 'f'$$, 'every published table carries its full previous image');
SELECT lives_ok(format(statement, tablename, attname), format('the publication lets %s %s', tablename, allowed))
  FROM (VALUES ('UPDATE public.%I SET %2$I = %2$I WHERE false', 'be updated'),
      ('DELETE FROM public.%I WHERE false', 'be deleted from')) AS attempt(statement, allowed)
    CROSS JOIN pg_publication_tables CROSS JOIN LATERAL (
    SELECT attname FROM pg_attribute
      WHERE attrelid = format('public.%I', tablename)::regclass AND attnum > 0 AND NOT attisdropped AND attgenerated = '' AND attidentity = ''
      ORDER BY attnum LIMIT 1) AS written
  WHERE pubname = 'connetto_pub_17' ORDER BY tablename, allowed;
SELECT is((SELECT count(*) FROM pg_inherits WHERE inhparent = 'connetto_oplog_entries'::regclass), 2::bigint, 'each major has its log partition');

UPDATE connetto_policy_changes SET changed = false;
CREATE FUNCTION pg_temp.layer_probe() RETURNS INTEGER LANGUAGE sql AS 'SELECT 1';
SELECT is((SELECT changed FROM connetto_policy_changes), false, 'creating a function leaves the policy marker unchanged');
REVOKE ALL ON FUNCTION pg_temp.layer_probe() FROM PUBLIC;
SELECT is((SELECT changed FROM connetto_policy_changes), false, 'a revoke leaves the policy marker unchanged');

CREATE ROLE layer_test_migration NOLOGIN;
GRANT EXECUTE ON FUNCTION public.connetto_mark_policy_changes() TO layer_test_migration;
SET ROLE layer_test_migration;
SELECT public.connetto_mark_policy_changes();
RESET ROLE;
SELECT is((SELECT changed FROM connetto_policy_changes), true, 'a migration granted EXECUTE flips the policy marker');

\set publication connetto_pub_17
\set major 17
\i /schema/layers/connetto/privileged/uninstall.sql
SELECT ok(NOT EXISTS (SELECT FROM pg_publication WHERE pubname = 'connetto_pub_17'), 'uninstall drops its publication');
SELECT ok(EXISTS (SELECT FROM pg_publication WHERE pubname = 'connetto_pub_18'), 'uninstall keeps another major''s publication');
SELECT is((SELECT relreplident FROM pg_class WHERE oid = 'resources'::regclass), 'f'::"char", 'core tables stay fully identified while a major remains');
SELECT results_eq('SELECT inhrelid::regclass::TEXT FROM pg_inherits WHERE inhparent = $$connetto_oplog_entries$$::regclass',
  $$VALUES ('connetto_oplog_entries_18')$$, 'uninstall drops only its major''s log');

\set publication connetto_pub_18
\set major 18
\i /schema/layers/connetto/privileged/uninstall.sql
SELECT is_empty($$SELECT relname FROM pg_class JOIN pg_namespace ON pg_namespace.oid = relnamespace
  WHERE nspname = 'public' AND relkind = 'r' AND (relname NOT LIKE 'connetto\_%' OR relname IN ('connetto_file_principal_keys', 'connetto_file_attachments'))
    AND relreplident <> 'd'$$,
  'the last uninstall restores default replica identity on core tables, principal keys and file attachments');
SELECT is((SELECT relreplident FROM pg_class WHERE oid = 'connetto_policy_changes'::regclass), 'f'::"char",
  'the portable layer keeps the marker fully identified');

\set publication connetto_pub_17
\set major 17
\i /schema/layers/connetto/privileged/install.sql
\i /schema/layers/connetto/007-file-caps/down.sql
\i /schema/layers/connetto/006-files/down.sql
\i /schema/layers/connetto/005-caps/down.sql
\i /schema/layers/connetto/004-oplog/down.sql
\i /schema/layers/connetto/003-sync-events/down.sql
\i /schema/layers/connetto/002-writers/down.sql
\i /schema/layers/connetto/001-state/down.sql
SELECT ok(to_regclass('connetto_policy_changes') IS NULL, 'the layer can be removed under an installed publication');

SELECT * FROM finish();
ROLLBACK;
