CREATE TABLE audit_events (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  at TIMESTAMPTZ NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  actor_id UUID,
  installation_namespace_id UUID,
  installation_id UUID,
  resource_namespace_id UUID,
  resource_id UUID,
  resource_kind authz.resource_kind,
  table_name TEXT NOT NULL CHECK (table_name <> '' AND length(table_name) <= 63),
  operation authz.audit_operation NOT NULL,
  old_row JSONB,
  new_row JSONB,
  CHECK ((installation_namespace_id IS NULL) = (installation_id IS NULL)),
  CHECK ((resource_namespace_id IS NULL) = (resource_id IS NULL) AND (resource_id IS NULL) = (resource_kind IS NULL)),
  CHECK ((operation = 'INSERT'::authz.audit_operation) = (old_row IS NULL) AND (operation = 'DELETE'::authz.audit_operation) = (new_row IS NULL))
);
COMMENT ON TABLE audit_events IS 'No foreign keys, so the record outlives the rows, principals and organizations it names.';
COMMENT ON COLUMN audit_events.id IS 'Database-generated identifier for the organization audit event.';
COMMENT ON COLUMN audit_events.at IS 'Time at which the audited change occurred.';
COMMENT ON COLUMN audit_events.organization_namespace_id IS 'Namespace of the organization associated with the change.';
COMMENT ON COLUMN audit_events.organization_id IS 'Identifier of the organization associated with the change.';
COMMENT ON COLUMN audit_events.actor_id IS 'User identity associated with the change, when present.';
COMMENT ON COLUMN audit_events.installation_namespace_id IS 'Namespace of the acting installation, when present.';
COMMENT ON COLUMN audit_events.installation_id IS 'Identifier of the acting installation, when present.';
COMMENT ON COLUMN audit_events.resource_namespace_id IS 'Namespace of the resource the change concerns, absent when it concerns none.';
COMMENT ON COLUMN audit_events.resource_id IS 'Identifier of the resource the change concerns, absent when it concerns none.';
COMMENT ON COLUMN audit_events.resource_kind IS 'Category of the resource the change concerns, absent when it concerns none.';
COMMENT ON COLUMN audit_events.table_name IS 'Name of the changed table, limited to 63 characters.';
COMMENT ON COLUMN audit_events.operation IS 'Recorded operation, one of `INSERT`, `UPDATE` or `DELETE`.';
COMMENT ON COLUMN audit_events.old_row IS 'Row contents before the change, absent for an `INSERT`.';
COMMENT ON COLUMN audit_events.new_row IS 'Row contents after the change, absent for a `DELETE`.';
-- Supports chronological audit queries within an organization.
CREATE INDEX ON audit_events (organization_namespace_id, organization_id, at);
ALTER TABLE audit_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit_events FORCE ROW LEVEL SECURITY;

CREATE TABLE platform_audit_events (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  at TIMESTAMPTZ NOT NULL,
  actor_id UUID,
  installation_namespace_id UUID,
  installation_id UUID,
  table_name TEXT NOT NULL CHECK (table_name <> '' AND length(table_name) <= 63),
  operation authz.audit_operation NOT NULL,
  old_row JSONB,
  new_row JSONB,
  CHECK ((installation_namespace_id IS NULL) = (installation_id IS NULL)),
  CHECK ((operation = 'INSERT'::authz.audit_operation) = (old_row IS NULL) AND (operation = 'DELETE'::authz.audit_operation) = (new_row IS NULL))
);
COMMENT ON TABLE platform_audit_events IS 'Changes to users, organizations and platform operators, which no organization can hold, since deleting an organization removes its admins.';
COMMENT ON COLUMN platform_audit_events.id IS 'Database-generated identifier for the platform audit event.';
COMMENT ON COLUMN platform_audit_events.at IS 'Time at which the audited platform change occurred.';
COMMENT ON COLUMN platform_audit_events.actor_id IS 'User identity associated with the platform change, when present.';
COMMENT ON COLUMN platform_audit_events.installation_namespace_id IS 'Namespace of the installation acting on the platform, when present.';
COMMENT ON COLUMN platform_audit_events.installation_id IS 'Identifier of the installation acting on the platform, when present.';
COMMENT ON COLUMN platform_audit_events.table_name IS 'Name of the changed platform table, limited to 63 characters.';
COMMENT ON COLUMN platform_audit_events.operation IS 'Recorded platform operation, one of `INSERT`, `UPDATE` or `DELETE`.';
COMMENT ON COLUMN platform_audit_events.old_row IS 'Platform row contents before the change, absent for an `INSERT`.';
COMMENT ON COLUMN platform_audit_events.new_row IS 'Platform row contents after the change, absent for a `DELETE`.';
-- Supports chronological platform audit queries.
CREATE INDEX ON platform_audit_events (at);
ALTER TABLE platform_audit_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE platform_audit_events FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE audit_events, platform_audit_events
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
REVOKE ALL ON SEQUENCE audit_events_id_seq, platform_audit_events_id_seq
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
