-- No foreign keys, so the record outlives the rows, principals and organizations it names.
CREATE TABLE audit_events (
  -- Database-generated identifier for the organization audit event.
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  -- Time at which the audited change occurred.
  at TIMESTAMPTZ NOT NULL,
  -- Namespace of the organization associated with the change.
  organization_namespace_id UUID NOT NULL,
  -- Identifier of the organization associated with the change.
  organization_id UUID NOT NULL,
  -- User identity associated with the change, when present.
  actor_id UUID,
  -- Namespace of the acting installation, when present.
  installation_namespace_id UUID,
  -- Identifier of the acting installation, when present.
  installation_id UUID,
  -- Namespace of the resource the change concerns, absent when it concerns none.
  resource_namespace_id UUID,
  -- Identifier of the resource the change concerns, absent when it concerns none.
  resource_id UUID,
  -- Category of the resource the change concerns, absent when it concerns none.
  resource_kind authz.resource_kind,
  -- Name of the changed table, limited to 63 characters.
  table_name TEXT NOT NULL CHECK (table_name <> '' AND length(table_name) <= 63),
  -- Recorded operation, one of `INSERT`, `UPDATE` or `DELETE`.
  operation authz.audit_operation NOT NULL,
  -- Row contents before the change, absent for an `INSERT`.
  old_row JSONB,
  -- Row contents after the change, absent for a `DELETE`.
  new_row JSONB,
  CHECK ((installation_namespace_id IS NULL) = (installation_id IS NULL)),
  CHECK ((resource_namespace_id IS NULL) = (resource_id IS NULL) AND (resource_id IS NULL) = (resource_kind IS NULL)),
  CHECK ((operation = 'INSERT'::authz.audit_operation) = (old_row IS NULL) AND (operation = 'DELETE'::authz.audit_operation) = (new_row IS NULL))
);
-- Supports chronological audit queries within an organization.
CREATE INDEX ON audit_events (organization_namespace_id, organization_id, at);
ALTER TABLE audit_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit_events FORCE ROW LEVEL SECURITY;

-- Changes to users, organizations and platform operators, which no organization can hold, since deleting an organization removes its admins.
CREATE TABLE platform_audit_events (
  -- Database-generated identifier for the platform audit event.
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  -- Time at which the audited platform change occurred.
  at TIMESTAMPTZ NOT NULL,
  -- User identity associated with the platform change, when present.
  actor_id UUID,
  -- Namespace of the installation acting on the platform, when present.
  installation_namespace_id UUID,
  -- Identifier of the installation acting on the platform, when present.
  installation_id UUID,
  -- Name of the changed platform table, limited to 63 characters.
  table_name TEXT NOT NULL CHECK (table_name <> '' AND length(table_name) <= 63),
  -- Recorded platform operation, one of `INSERT`, `UPDATE` or `DELETE`.
  operation authz.audit_operation NOT NULL,
  -- Platform row contents before the change, absent for an `INSERT`.
  old_row JSONB,
  -- Platform row contents after the change, absent for a `DELETE`.
  new_row JSONB,
  CHECK ((installation_namespace_id IS NULL) = (installation_id IS NULL)),
  CHECK ((operation = 'INSERT'::authz.audit_operation) = (old_row IS NULL) AND (operation = 'DELETE'::authz.audit_operation) = (new_row IS NULL))
);
-- Supports chronological platform audit queries.
CREATE INDEX ON platform_audit_events (at);
ALTER TABLE platform_audit_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE platform_audit_events FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE audit_events, platform_audit_events
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
REVOKE ALL ON SEQUENCE audit_events_id_seq, platform_audit_events_id_seq
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
