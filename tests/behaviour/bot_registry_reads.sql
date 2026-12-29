\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT no_plan();
SELECT pg_temp.provision('10000000-0000-7000-8000-000000000001');
SELECT pg_temp.namespace_of('10000000-0000-7000-8000-000000000001') AS namespace \gset
SELECT pg_temp.act('10000000-0000-7000-8000-000000000001');
SELECT pg_temp.found_organization(:'namespace', '20000000-0000-7000-8000-000000000001');
INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name, listed)
  SELECT namespace_id, app, namespace_id, id, app::TEXT, true FROM organizations
  CROSS JOIN (VALUES ('80000000-0000-7000-8000-000000000001'::UUID), ('80000000-0000-7000-8000-000000000002'::UUID)) apps(app);
INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
  SELECT namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO app_list_entries (app_namespace_id, app_id, organization_namespace_id, organization_id, version, table_name, verb, optional)
  SELECT app_namespace_id, app_id, organization_namespace_id, organization_id, version, 'resources', 'read', true FROM app_list_versions;
INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version)
  SELECT namespace_id, id, namespace_id, id, organization_namespace_id, organization_id, 1 FROM apps;
INSERT INTO installation_optional_tables (installation_namespace_id, installation_id, organization_namespace_id, organization_id, table_name)
  SELECT namespace_id, id, organization_namespace_id, organization_id, 'resources' FROM app_installations;
SET CONSTRAINTS ALL IMMEDIATE;

-- The app of every registry row the caller reads. An installation shares its app's identifier here.
CREATE FUNCTION pg_temp.registry_rows() RETURNS TABLE (relation TEXT, app UUID) LANGUAGE sql AS $$
  SELECT 'app_installations', app_id FROM public.app_installations UNION ALL
  SELECT 'app_list_entries', app_id FROM public.app_list_entries UNION ALL
  SELECT 'app_list_versions', app_id FROM public.app_list_versions UNION ALL
  SELECT 'apps', id FROM public.apps UNION ALL
  SELECT 'installation_optional_tables', installation_id FROM public.installation_optional_tables
  ORDER BY 1, 2
$$;
GRANT EXECUTE ON FUNCTION pg_temp.registry_rows() TO bot, bot_installation;
SELECT pg_temp.act(NULL);
SET ROLE bot;
SELECT is_empty('SELECT * FROM pg_temp.registry_rows()', 'a bot naming no app reads no registry row');
SELECT set_config('app.app_namespace_id', :'namespace', true), set_config('app.app_id', '80000000-0000-7000-8000-000000000001', true);
SELECT results_eq('SELECT * FROM pg_temp.registry_rows()', $expected$VALUES
  ('app_installations', '80000000-0000-7000-8000-000000000001'::UUID),
  ('app_list_entries', '80000000-0000-7000-8000-000000000001'),
  ('app_list_versions', '80000000-0000-7000-8000-000000000001'),
  ('apps', '80000000-0000-7000-8000-000000000001'),
  ('installation_optional_tables', '80000000-0000-7000-8000-000000000001')$expected$, 'a bot with an empty list reads its own registry rows alone');
RESET ROLE;
SELECT set_config('app.installation_namespace_id', :'namespace', true), set_config('app.installation_id', '80000000-0000-7000-8000-000000000001', true);
SET ROLE bot_installation;
SELECT results_eq('SELECT * FROM pg_temp.registry_rows()', $expected$VALUES
  ('app_installations', '80000000-0000-7000-8000-000000000001'::UUID)$expected$, 'an installation with an empty list reads its own row alone');
RESET ROLE;
SELECT set_config('app.installation_namespace_id', '', true), set_config('app.installation_id', '', true);
INSERT INTO app_blocks (app_namespace_id, app_id) SELECT namespace_id, id FROM apps;
SET ROLE bot;
SELECT is_empty('SELECT * FROM pg_temp.registry_rows()', 'a live app block hides the registry rows');
SELECT results_eq('SELECT app_id FROM app_blocks', $expected$VALUES ('80000000-0000-7000-8000-000000000001'::UUID)$expected$, 'the bot still reads its own app block');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
