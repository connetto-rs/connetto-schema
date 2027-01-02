-- Marks a text column several editors change at once. A claim on one of its values never keeps another editor out.
CREATE DOMAIN authz.co_edited_text AS TEXT;

CREATE TABLE co_edited_columns (
  table_schema TEXT NOT NULL CHECK (table_schema <> '' AND length(table_schema) <= 63),
  table_name TEXT NOT NULL CHECK (table_name <> '' AND length(table_name) <= 63),
  column_name TEXT NOT NULL CHECK (column_name <> '' AND length(column_name) <= 63),
  PRIMARY KEY (table_schema, table_name, column_name),
  CONSTRAINT co_edited_columns_table_fkey
    FOREIGN KEY (table_schema, table_name) REFERENCES claimable_tables (table_schema, table_name) ON DELETE CASCADE
);
COMMENT ON TABLE co_edited_columns IS 'Columns of type `authz.co_edited_text` in the claimable tables, written by the generator in `roots/`. A field claim names one of their values.';
COMMENT ON COLUMN co_edited_columns.table_schema IS 'Schema of the table holding the column.';
COMMENT ON COLUMN co_edited_columns.table_name IS 'Name of the table holding the column.';
COMMENT ON COLUMN co_edited_columns.column_name IS 'Name of the column within its table.';
ALTER TABLE co_edited_columns ENABLE ROW LEVEL SECURITY;
ALTER TABLE co_edited_columns FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE co_edited_columns
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
GRANT SELECT ON co_edited_columns TO authenticated, bot_installation, delegated;
CREATE POLICY co_edited_columns_select ON co_edited_columns FOR SELECT TO authenticated, bot_installation, delegated
  USING (TRUE);

CREATE POLICY co_edited_columns_bot_block ON co_edited_columns AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY co_edited_columns_delegated_consent ON co_edited_columns AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY co_edited_columns_bot_read ON co_edited_columns AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('co_edited_columns', 'read'::authz.list_verb)));

CREATE POLICY co_edited_columns_platform_user_block ON co_edited_columns AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE TABLE field_claims (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  resource_namespace_id UUID NOT NULL,
  resource_id UUID NOT NULL,
  resource_kind authz.resource_kind NOT NULL CHECK (resource_kind IN ('ownable'::authz.resource_kind, 'fork'::authz.resource_kind)),
  user_id UUID REFERENCES users (id) ON DELETE CASCADE,
  installation_namespace_id UUID,
  installation_id UUID,
  table_schema TEXT NOT NULL CHECK (table_schema <> '' AND length(table_schema) <= 63),
  table_name TEXT NOT NULL CHECK (table_name <> '' AND length(table_name) <= 63),
  column_name TEXT NOT NULL CHECK (column_name <> '' AND length(column_name) <= 63),
  row_namespace_id UUID NOT NULL,
  row_id UUID NOT NULL,
  started_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (namespace_id, id),
  CONSTRAINT field_claims_editor_key
    UNIQUE NULLS NOT DISTINCT (resource_namespace_id, resource_id, user_id, installation_namespace_id, installation_id,
      row_namespace_id, row_id, table_schema, table_name, column_name),
  CHECK ((installation_namespace_id IS NULL) = (installation_id IS NULL)),
  CHECK (user_id IS NOT NULL OR installation_id IS NOT NULL),
  CONSTRAINT field_claims_installation_fkey
    FOREIGN KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
    REFERENCES app_installations (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE,
  CONSTRAINT field_claims_column_fkey
    FOREIGN KEY (table_schema, table_name, column_name)
    REFERENCES co_edited_columns (table_schema, table_name, column_name) ON DELETE CASCADE,
  CONSTRAINT field_claims_resource_fkey
    FOREIGN KEY (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE
);
COMMENT ON TABLE field_claims IS 'Who is editing one co-edited field of an ownable or a fork, each claim lasting until its lease expires unless the editor refreshes it. It keeps no other editor out.';
COMMENT ON COLUMN field_claims.namespace_id IS 'Namespace of the editor who created the claim.';
COMMENT ON COLUMN field_claims.id IS 'Claim identifier within its namespace.';
COMMENT ON COLUMN field_claims.organization_namespace_id IS 'Namespace of the organization containing the claimed resource.';
COMMENT ON COLUMN field_claims.organization_id IS 'Identifier of the organization containing the claimed resource.';
COMMENT ON COLUMN field_claims.resource_namespace_id IS 'Namespace of the claimed resource.';
COMMENT ON COLUMN field_claims.resource_id IS 'Identifier of the claimed resource.';
COMMENT ON COLUMN field_claims.resource_kind IS 'Kind of the claimed resource, `ownable` or `fork`.';
COMMENT ON COLUMN field_claims.user_id IS 'User editing, absent for an installation acting on its own.';
COMMENT ON COLUMN field_claims.installation_namespace_id IS 'Namespace of the installation editing, absent for a user without an app.';
COMMENT ON COLUMN field_claims.installation_id IS 'Identifier of the installation editing, absent for a user without an app.';
COMMENT ON COLUMN field_claims.table_schema IS 'Schema of the table holding the field.';
COMMENT ON COLUMN field_claims.table_name IS 'Name of the table holding the field.';
COMMENT ON COLUMN field_claims.column_name IS 'Co-edited column of the field.';
COMMENT ON COLUMN field_claims.row_namespace_id IS 'Namespace of the row holding the field.';
COMMENT ON COLUMN field_claims.row_id IS 'Identifier of the row holding the field.';
COMMENT ON COLUMN field_claims.started_at IS 'Time the claim was created, set by the database.';
COMMENT ON COLUMN field_claims.expires_at IS 'Time the lease ends, set by the database on creation and on every refresh.';
-- Supports cascading deletion of a co-edited column.
CREATE INDEX ON field_claims (table_schema, table_name, column_name);
-- Supports cascading installation deletion and the claims in an organization.
CREATE INDEX ON field_claims (organization_namespace_id, organization_id, installation_namespace_id, installation_id);
-- Supports cascading user deletion.
CREATE INDEX ON field_claims (user_id);
ALTER TABLE field_claims ENABLE ROW LEVEL SECURITY;
ALTER TABLE field_claims FORCE ROW LEVEL SECURITY;

-- Deletes the expired field claims on a resource, whoever holds them, so a new claim takes their place.
CREATE FUNCTION authz_write.delete_expired_field_claims() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  DELETE FROM public.field_claims
  WHERE resource_namespace_id = NEW.resource_namespace_id AND resource_id = NEW.resource_id AND expires_at <= now();
  RETURN NEW;
END
$$;
ALTER FUNCTION authz_write.delete_expired_field_claims() OWNER TO authz_writer;
GRANT SELECT, DELETE ON field_claims TO authz_writer;
REVOKE EXECUTE ON FUNCTION authz_write.delete_expired_field_claims() FROM PUBLIC, authenticated;

-- Before a field claim is created or refreshed, checks its resource is not archived.
CREATE TRIGGER field_claims_check_archive BEFORE INSERT OR UPDATE OF expires_at ON field_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_edit_claim_archive();
-- Before field claim insertion, checks the resource belongs to the claim's organization and kind.
CREATE TRIGGER field_claims_check_resource BEFORE INSERT ON field_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_grant_resource();
-- Before field claim insertion, deletes the expired claims on its resource.
CREATE TRIGGER field_claims_delete_expired BEFORE INSERT ON field_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.delete_expired_field_claims();
-- Before field claim insertion, stamps its start and its lease.
CREATE TRIGGER field_claims_stamp BEFORE INSERT ON field_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.stamp_edit_claim();
-- Before a field claim is refreshed, extends its lease.
CREATE TRIGGER field_claims_refresh BEFORE UPDATE OF expires_at ON field_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.refresh_edit_claim();

REVOKE ALL ON TABLE field_claims
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
GRANT SELECT,
  INSERT (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind,
    user_id, installation_namespace_id, installation_id, table_schema, table_name, column_name, row_namespace_id, row_id,
    started_at, expires_at),
  UPDATE (expires_at), DELETE
  ON field_claims TO authenticated, bot_installation, delegated;
CREATE POLICY field_claims_select ON field_claims FOR SELECT TO authenticated, bot_installation, delegated
  USING (expires_at > (SELECT now())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('reader'))
      OR EXISTS (SELECT 1 FROM authz.residual_reader_resources reached
        WHERE reached.namespace_id = field_claims.resource_namespace_id AND reached.id = field_claims.resource_id)));
CREATE POLICY field_claims_insert ON field_claims FOR INSERT TO authenticated, bot_installation, delegated
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
    AND user_id IS NOT DISTINCT FROM (SELECT authz.user_id())
    AND installation_namespace_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_namespace_id())
    AND installation_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_id())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = field_claims.resource_namespace_id AND reached.id = field_claims.resource_id)));
CREATE POLICY field_claims_update ON field_claims FOR UPDATE TO authenticated, bot_installation, delegated
  USING (user_id IS NOT DISTINCT FROM (SELECT authz.user_id())
    AND installation_namespace_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_namespace_id())
    AND installation_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_id())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = field_claims.resource_namespace_id AND reached.id = field_claims.resource_id)))
  WITH CHECK (user_id IS NOT DISTINCT FROM (SELECT authz.user_id())
    AND installation_namespace_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_namespace_id())
    AND installation_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_id())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = field_claims.resource_namespace_id AND reached.id = field_claims.resource_id)));
CREATE POLICY field_claims_delete ON field_claims FOR DELETE TO authenticated, bot_installation, delegated
  USING (user_id IS NOT DISTINCT FROM (SELECT authz.user_id())
    AND installation_namespace_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_namespace_id())
    AND installation_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_id()));

CREATE POLICY field_claims_blocked ON field_claims AS RESTRICTIVE FOR ALL TO authenticated, bot_installation, delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));

CREATE POLICY field_claims_bot_block ON field_claims AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY field_claims_delegated_consent ON field_claims AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY field_claims_bot_read ON field_claims AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('field_claims', 'read'::authz.list_verb)));

CREATE POLICY field_claims_bot_insert ON field_claims AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('field_claims', 'insert'::authz.list_verb)));

CREATE POLICY field_claims_bot_update ON field_claims AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('field_claims', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('field_claims', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('field_claims', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('field_claims', 'read'::authz.list_verb)));

CREATE POLICY field_claims_bot_delete ON field_claims AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('field_claims', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('field_claims', 'read'::authz.list_verb)));

CREATE POLICY field_claims_platform_user_block ON field_claims AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

-- Deletes the expired claims of every resource for `claim_service` and returns how many. Each deployment schedules the
-- call. It skips a claim another transaction is refreshing or replacing, so it never deadlocks with an editor.
CREATE FUNCTION authz.purge_expired_claims() RETURNS BIGINT
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  purged_edits BIGINT;
  purged_fields BIGINT;
BEGIN
  DELETE FROM public.edit_claims WHERE (namespace_id, id) IN (
    SELECT claim.namespace_id, claim.id FROM public.edit_claims claim WHERE claim.expires_at <= now() FOR UPDATE SKIP LOCKED);
  GET DIAGNOSTICS purged_edits = ROW_COUNT;
  DELETE FROM public.field_claims WHERE (namespace_id, id) IN (
    SELECT claim.namespace_id, claim.id FROM public.field_claims claim WHERE claim.expires_at <= now() FOR UPDATE SKIP LOCKED);
  GET DIAGNOSTICS purged_fields = ROW_COUNT;
  RETURN purged_edits + purged_fields;
END
$$;
ALTER FUNCTION authz.purge_expired_claims() OWNER TO authz_writer;
-- Locking a row takes the right to update a column of it.
GRANT UPDATE (expires_at) ON edit_claims, field_claims TO authz_writer;
REVOKE EXECUTE ON FUNCTION authz.purge_expired_claims() FROM PUBLIC;
GRANT USAGE ON SCHEMA authz TO claim_service;
GRANT EXECUTE ON FUNCTION authz.purge_expired_claims() TO claim_service;
