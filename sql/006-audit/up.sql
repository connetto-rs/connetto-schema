-- No foreign keys, so the record outlives the rows, principals and organizations it names.
CREATE TABLE audit_events (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  at TIMESTAMPTZ NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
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
CREATE INDEX ON audit_events (organization_namespace_id, organization_id, at);
ALTER TABLE audit_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit_events FORCE ROW LEVEL SECURITY;

-- Changes to users, organizations and platform operators, which no organization can hold, since deleting an organization removes its admins.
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
CREATE INDEX ON platform_audit_events (at);
ALTER TABLE platform_audit_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE platform_audit_events FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE audit_events, platform_audit_events
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar;
REVOKE ALL ON SEQUENCE audit_events_id_seq, platform_audit_events_id_seq
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar;
