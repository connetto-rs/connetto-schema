CREATE TABLE claimable_tables (
  table_schema TEXT NOT NULL CHECK (table_schema <> '' AND length(table_schema) <= 63),
  table_name TEXT NOT NULL CHECK (table_name <> '' AND length(table_name) <= 63),
  namespace_column TEXT NOT NULL CHECK (namespace_column <> '' AND length(namespace_column) <= 63),
  id_column TEXT NOT NULL CHECK (id_column <> '' AND length(id_column) <= 63),
  PRIMARY KEY (table_schema, table_name),
  CHECK (namespace_column <> id_column)
);
COMMENT ON TABLE claimable_tables IS 'Application tables whose rows belong to an ownable or to a copy of one, written by the generator in `roots/`. An edit claim on the ownable covers them.';
COMMENT ON COLUMN claimable_tables.table_schema IS 'Schema of the table.';
COMMENT ON COLUMN claimable_tables.table_name IS 'Name of the table within its schema.';
COMMENT ON COLUMN claimable_tables.namespace_column IS 'Column of the table holding the namespace of the ownable or copy a row belongs to.';
COMMENT ON COLUMN claimable_tables.id_column IS 'Column of the table holding the identifier of the ownable or copy a row belongs to.';
ALTER TABLE claimable_tables ENABLE ROW LEVEL SECURITY;
ALTER TABLE claimable_tables FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE claimable_tables
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
GRANT SELECT ON claimable_tables TO authenticated, bot_installation, delegated;
CREATE POLICY claimable_tables_select ON claimable_tables FOR SELECT TO authenticated, bot_installation, delegated
  USING (TRUE);

CREATE POLICY claimable_tables_bot_block ON claimable_tables AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY claimable_tables_delegated_consent ON claimable_tables AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY claimable_tables_bot_read ON claimable_tables AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('claimable_tables', 'read'::authz.list_verb)));

CREATE POLICY claimable_tables_platform_user_block ON claimable_tables AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));
