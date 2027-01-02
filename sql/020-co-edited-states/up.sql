-- The stored editing history of co-edited texts. A client writes a state and then its text in one
-- transaction, the order in which an acceptance or a refresh locks them.
CREATE TABLE co_edited_states (
  resource_namespace_id UUID NOT NULL,
  resource_id UUID NOT NULL,
  row_namespace_id UUID NOT NULL,
  row_id UUID NOT NULL,
  table_schema TEXT NOT NULL CHECK (table_schema <> '' AND length(table_schema) <= 63),
  table_name TEXT NOT NULL CHECK (table_name <> '' AND length(table_name) <= 63),
  column_name TEXT NOT NULL CHECK (column_name <> '' AND length(column_name) <= 63),
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  resource_kind authz.resource_kind NOT NULL
    CHECK (resource_kind IN ('ownable'::authz.resource_kind, 'fork'::authz.resource_kind, 'proposal'::authz.resource_kind)),
  state BYTEA NOT NULL CHECK (octet_length(state) BETWEEN 1 AND 1048576),
  live_updated_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (resource_namespace_id, resource_id, row_namespace_id, row_id, table_schema, table_name, column_name),
  CONSTRAINT co_edited_states_live_check CHECK (live_updated_at IS NULL OR resource_kind <> 'ownable'::authz.resource_kind),
  CONSTRAINT co_edited_states_column_fkey
    FOREIGN KEY (table_schema, table_name, column_name)
    REFERENCES co_edited_columns (table_schema, table_name, column_name) ON DELETE CASCADE,
  CONSTRAINT co_edited_states_resource_fkey
    FOREIGN KEY (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE
);
COMMENT ON TABLE co_edited_states IS 'The merged `loro` state of each co-edited field of an ownable, a fork or a proposal. It holds deleted text, so only writers of the resource read it. The text column counts when the two differ. Clients write the state before the text, in one transaction.';
COMMENT ON COLUMN co_edited_states.resource_namespace_id IS 'Namespace of the resource holding the field.';
COMMENT ON COLUMN co_edited_states.resource_id IS 'Identifier of the resource holding the field.';
COMMENT ON COLUMN co_edited_states.row_namespace_id IS 'Namespace of the row holding the field.';
COMMENT ON COLUMN co_edited_states.row_id IS 'Identifier of the row holding the field.';
COMMENT ON COLUMN co_edited_states.table_schema IS 'Schema of the table holding the field.';
COMMENT ON COLUMN co_edited_states.table_name IS 'Name of the table holding the field.';
COMMENT ON COLUMN co_edited_states.column_name IS 'Co-edited column of the field.';
COMMENT ON COLUMN co_edited_states.organization_namespace_id IS 'Namespace of the organization containing the resource.';
COMMENT ON COLUMN co_edited_states.organization_id IS 'Identifier of the organization containing the resource.';
COMMENT ON COLUMN co_edited_states.resource_kind IS 'Kind of the resource, `ownable`, `fork` or `proposal`.';
COMMENT ON COLUMN co_edited_states.state IS 'The `loro` state as clients wrote it. The database does not read it, so its authors are what clients claim.';
COMMENT ON COLUMN co_edited_states.live_updated_at IS 'The `updated_at` of the live state a fork or a proposal contains, absent when it contains none.';
COMMENT ON COLUMN co_edited_states.updated_at IS 'Version of the state, set by the database on every write.';
-- Supports cascading deletion of a co-edited column.
CREATE INDEX ON co_edited_states (table_schema, table_name, column_name);
ALTER TABLE co_edited_states ENABLE ROW LEVEL SECURITY;
ALTER TABLE co_edited_states FORCE ROW LEVEL SECURITY;

-- Refuses a state written on an archived resource. It reads with the writer's rights, and the check of the resource
-- refuses a hidden one.
CREATE FUNCTION authz_write.check_co_edited_state_archive() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.resources resource
    WHERE resource.namespace_id = NEW.resource_namespace_id AND resource.id = NEW.resource_id AND resource.archived) THEN
    RAISE EXCEPTION 'the texts of an archived resource cannot be edited' USING ERRCODE = 'object_not_in_prerequisite_state';
  END IF;
  RETURN NEW;
END
$$;

-- Stamps the version of a written state.
CREATE FUNCTION authz_write.stamp_co_edited_state() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END
$$;

REVOKE EXECUTE ON FUNCTION authz_write.check_co_edited_state_archive(), authz_write.stamp_co_edited_state() FROM PUBLIC, authenticated;

-- Before a state is written, checks its resource is not archived.
CREATE TRIGGER co_edited_states_check_archive BEFORE INSERT OR UPDATE ON co_edited_states
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_co_edited_state_archive();
-- Before state insertion, checks the resource belongs to the state's organization and kind.
CREATE TRIGGER co_edited_states_check_resource BEFORE INSERT ON co_edited_states
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_grant_resource();
-- Before a state is written, stamps its version.
CREATE TRIGGER co_edited_states_stamp BEFORE INSERT OR UPDATE ON co_edited_states
  FOR EACH ROW EXECUTE FUNCTION authz_write.stamp_co_edited_state();

REVOKE ALL ON TABLE co_edited_states
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
GRANT SELECT,
  INSERT (resource_namespace_id, resource_id, row_namespace_id, row_id, table_schema, table_name, column_name,
    organization_namespace_id, organization_id, resource_kind, state, live_updated_at, updated_at),
  UPDATE (state, live_updated_at, updated_at)
  ON co_edited_states TO authenticated, bot_installation, delegated;
CREATE POLICY co_edited_states_select ON co_edited_states FOR SELECT TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = co_edited_states.resource_namespace_id AND reached.id = co_edited_states.resource_id));
CREATE POLICY co_edited_states_insert ON co_edited_states FOR INSERT TO authenticated, bot_installation, delegated
  WITH CHECK (resource_kind IN ('ownable'::authz.resource_kind, 'fork'::authz.resource_kind)
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = co_edited_states.resource_namespace_id AND reached.id = co_edited_states.resource_id)));
CREATE POLICY co_edited_states_update ON co_edited_states FOR UPDATE TO authenticated, bot_installation, delegated
  USING (resource_kind IN ('ownable'::authz.resource_kind, 'fork'::authz.resource_kind)
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = co_edited_states.resource_namespace_id AND reached.id = co_edited_states.resource_id)))
  WITH CHECK (resource_kind IN ('ownable'::authz.resource_kind, 'fork'::authz.resource_kind)
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = co_edited_states.resource_namespace_id AND reached.id = co_edited_states.resource_id)));

CREATE POLICY co_edited_states_blocked ON co_edited_states AS RESTRICTIVE FOR ALL TO authenticated, bot_installation, delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));

CREATE POLICY co_edited_states_bot_block ON co_edited_states AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY co_edited_states_delegated_consent ON co_edited_states AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY co_edited_states_bot_read ON co_edited_states AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('co_edited_states', 'read'::authz.list_verb)));

CREATE POLICY co_edited_states_bot_insert ON co_edited_states AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('co_edited_states', 'insert'::authz.list_verb)));

CREATE POLICY co_edited_states_bot_update ON co_edited_states AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('co_edited_states', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('co_edited_states', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('co_edited_states', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('co_edited_states', 'read'::authz.list_verb)));

CREATE POLICY co_edited_states_platform_user_block ON co_edited_states AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));
