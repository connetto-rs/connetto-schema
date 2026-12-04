CREATE TABLE apps (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  name TEXT NOT NULL CHECK (name <> '' AND length(name) <= 200),
  public_key BYTEA CHECK (octet_length(public_key) = 32),
  listed BOOLEAN NOT NULL DEFAULT FALSE,
  PRIMARY KEY (namespace_id, id),
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id),
  FOREIGN KEY (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id) ON DELETE CASCADE
);
ALTER TABLE apps ENABLE ROW LEVEL SECURITY;
ALTER TABLE apps FORCE ROW LEVEL SECURITY;

CREATE TABLE app_wake_endpoints (
  app_namespace_id UUID NOT NULL,
  app_id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  wake_url TEXT NOT NULL CHECK ((wake_url ~ '^https://[^[:space:]/?#]+') AND length(wake_url) <= 2048),
  PRIMARY KEY (app_namespace_id, app_id),
  FOREIGN KEY (organization_namespace_id, organization_id, app_namespace_id, app_id)
    REFERENCES apps (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
CREATE INDEX ON app_wake_endpoints (organization_namespace_id, organization_id, app_namespace_id, app_id);
ALTER TABLE app_wake_endpoints ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_wake_endpoints FORCE ROW LEVEL SECURITY;

CREATE TABLE app_registration_codes (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  app_namespace_id UUID NOT NULL,
  app_id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  code_hash BYTEA NOT NULL CHECK (octet_length(code_hash) = 32),
  created_by_id UUID NOT NULL,
  expires_at TIMESTAMPTZ NOT NULL,
  PRIMARY KEY (namespace_id, id),
  FOREIGN KEY (organization_namespace_id, organization_id, app_namespace_id, app_id)
    REFERENCES apps (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
CREATE INDEX ON app_registration_codes (organization_namespace_id, organization_id, app_namespace_id, app_id);
CREATE INDEX ON app_registration_codes (created_by_id);
ALTER TABLE app_registration_codes ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_registration_codes FORCE ROW LEVEL SECURITY;

CREATE TABLE app_list_versions (
  app_namespace_id UUID NOT NULL,
  app_id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  version BIGINT NOT NULL CHECK (version > 0),
  PRIMARY KEY (app_namespace_id, app_id, version),
  UNIQUE (organization_namespace_id, organization_id, app_namespace_id, app_id, version),
  FOREIGN KEY (organization_namespace_id, organization_id, app_namespace_id, app_id)
    REFERENCES apps (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
ALTER TABLE app_list_versions ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_list_versions FORCE ROW LEVEL SECURITY;

CREATE TABLE app_list_entries (
  app_namespace_id UUID NOT NULL,
  app_id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  version BIGINT NOT NULL,
  table_name TEXT NOT NULL CHECK ((table_name ~ '^[a-z_][a-z0-9_]*$') AND length(table_name) <= 63),
  verb authz.list_verb NOT NULL,
  optional BOOLEAN NOT NULL,
  PRIMARY KEY (app_namespace_id, app_id, version, table_name, verb),
  FOREIGN KEY (organization_namespace_id, organization_id, app_namespace_id, app_id, version)
    REFERENCES app_list_versions (organization_namespace_id, organization_id, app_namespace_id, app_id, version) ON DELETE CASCADE
);
CREATE INDEX ON app_list_entries (organization_namespace_id, organization_id, app_namespace_id, app_id, version);
ALTER TABLE app_list_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_list_entries FORCE ROW LEVEL SECURITY;

-- `owned_namespace_id` is the namespace the installation creates in when it acts alone.
CREATE TABLE app_installations (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  kind authz.grantee_kind GENERATED ALWAYS AS ('installation') STORED NOT NULL,
  app_namespace_id UUID NOT NULL,
  app_id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  owned_namespace_id UUID NOT NULL UNIQUE DEFAULT gen_random_uuid(),
  accepted_version BIGINT NOT NULL,
  PRIMARY KEY (namespace_id, id),
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id),
  FOREIGN KEY (app_namespace_id, app_id, accepted_version) REFERENCES app_list_versions (app_namespace_id, app_id, version) ON DELETE CASCADE,
  FOREIGN KEY (namespace_id, id, kind) REFERENCES grantees (namespace_id, id, kind) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id) ON DELETE CASCADE,
  FOREIGN KEY (owned_namespace_id) REFERENCES namespaces (id) DEFERRABLE INITIALLY DEFERRED
);
CREATE INDEX ON app_installations (app_namespace_id, app_id, accepted_version);
ALTER TABLE app_installations ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_installations FORCE ROW LEVEL SECURITY;

CREATE TABLE installation_permissions (
  installation_namespace_id UUID NOT NULL,
  installation_id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  kind authz.resource_kind NOT NULL,
  max_role authz.role NOT NULL,
  PRIMARY KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id, kind),
  FOREIGN KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
    REFERENCES app_installations (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
CREATE INDEX ON installation_permissions (installation_namespace_id, installation_id);
ALTER TABLE installation_permissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE installation_permissions FORCE ROW LEVEL SECURITY;

CREATE TABLE installation_blocks (
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  installation_namespace_id UUID NOT NULL,
  installation_id UUID NOT NULL,
  expires_at TIMESTAMPTZ,
  PRIMARY KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id),
  FOREIGN KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
    REFERENCES app_installations (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
CREATE INDEX ON installation_blocks (installation_namespace_id, installation_id);
ALTER TABLE installation_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE installation_blocks FORCE ROW LEVEL SECURITY;

CREATE TABLE installation_optional_tables (
  installation_namespace_id UUID NOT NULL,
  installation_id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  table_name TEXT NOT NULL CHECK ((table_name ~ '^[a-z_][a-z0-9_]*$') AND length(table_name) <= 63),
  PRIMARY KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id, table_name),
  FOREIGN KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
    REFERENCES app_installations (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
CREATE INDEX ON installation_optional_tables (installation_namespace_id, installation_id);
ALTER TABLE installation_optional_tables ENABLE ROW LEVEL SECURITY;
ALTER TABLE installation_optional_tables FORCE ROW LEVEL SECURITY;

CREATE TABLE agent_consents (
  user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  installation_namespace_id UUID NOT NULL,
  installation_id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  expires_at TIMESTAMPTZ,
  allowance_percent INTEGER CHECK (allowance_percent BETWEEN 0 AND 100),
  PRIMARY KEY (user_id, installation_namespace_id, installation_id),
  FOREIGN KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
    REFERENCES app_installations (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
CREATE INDEX ON agent_consents (organization_namespace_id, organization_id, installation_namespace_id, installation_id);
ALTER TABLE agent_consents ENABLE ROW LEVEL SECURITY;
ALTER TABLE agent_consents FORCE ROW LEVEL SECURITY;

CREATE TABLE app_blocks (
  app_namespace_id UUID NOT NULL,
  app_id UUID NOT NULL,
  expires_at TIMESTAMPTZ,
  PRIMARY KEY (app_namespace_id, app_id)
);
ALTER TABLE app_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_blocks FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE apps, app_wake_endpoints, app_registration_codes, app_list_versions, app_list_entries,
  app_installations, installation_permissions, installation_blocks, installation_optional_tables, agent_consents, app_blocks
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar;
