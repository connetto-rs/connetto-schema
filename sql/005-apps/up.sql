-- Registered applications owned by organizations.
CREATE TABLE apps (
  -- Namespace containing the application.
  namespace_id UUID NOT NULL,
  -- Application identifier within its namespace.
  id UUID NOT NULL,
  -- Namespace of the organization owning the application.
  organization_namespace_id UUID NOT NULL,
  -- Identifier of the organization owning the application.
  organization_id UUID NOT NULL,
  -- Nonempty application name, limited to 200 characters.
  name TEXT NOT NULL CHECK (name <> '' AND length(name) <= 200),
  -- Optional 32-byte application public key.
  public_key BYTEA CHECK (octet_length(public_key) = 32),
  -- Whether the application is visible to signed-in and anonymous callers.
  listed BOOLEAN NOT NULL DEFAULT FALSE,
  PRIMARY KEY (namespace_id, id),
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id),
  FOREIGN KEY (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id) ON DELETE CASCADE
);
ALTER TABLE apps ENABLE ROW LEVEL SECURITY;
ALTER TABLE apps FORCE ROW LEVEL SECURITY;

-- Application wake endpoints associated with their owning organizations.
CREATE TABLE app_wake_endpoints (
  -- Namespace of the application to wake.
  app_namespace_id UUID NOT NULL,
  -- Identifier of the application to wake.
  app_id UUID NOT NULL,
  -- Namespace of the organization owning the endpoint's application.
  organization_namespace_id UUID NOT NULL,
  -- Identifier of the organization owning the endpoint's application.
  organization_id UUID NOT NULL,
  -- HTTPS wake endpoint address, limited to 2048 characters.
  wake_url TEXT NOT NULL CHECK ((wake_url ~ '^https://[^[:space:]/?#]+') AND length(wake_url) <= 2048),
  PRIMARY KEY (app_namespace_id, app_id),
  FOREIGN KEY (organization_namespace_id, organization_id, app_namespace_id, app_id)
    REFERENCES apps (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
-- Supports endpoint lookups by owning organization and cascading application deletion.
CREATE INDEX ON app_wake_endpoints (organization_namespace_id, organization_id, app_namespace_id, app_id);
ALTER TABLE app_wake_endpoints ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_wake_endpoints FORCE ROW LEVEL SECURITY;

-- Expiring hashed codes for application registration.
CREATE TABLE app_registration_codes (
  -- Namespace containing the registration code.
  namespace_id UUID NOT NULL,
  -- Registration code identifier within its namespace.
  id UUID NOT NULL,
  -- Namespace of the application being registered.
  app_namespace_id UUID NOT NULL,
  -- Identifier of the application being registered.
  app_id UUID NOT NULL,
  -- Namespace of the organization owning the registering application.
  organization_namespace_id UUID NOT NULL,
  -- Identifier of the organization owning the registering application.
  organization_id UUID NOT NULL,
  -- 32-byte hash of the registration code.
  code_hash BYTEA NOT NULL CHECK (octet_length(code_hash) = 32),
  -- Identity of the user who issued the registration code.
  created_by_id UUID NOT NULL,
  -- Code expiration time, required to fall within one hour of validation.
  expires_at TIMESTAMPTZ NOT NULL,
  PRIMARY KEY (namespace_id, id),
  FOREIGN KEY (organization_namespace_id, organization_id, app_namespace_id, app_id)
    REFERENCES apps (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
-- Supports registration-code cleanup when the owning application is deleted.
CREATE INDEX ON app_registration_codes (organization_namespace_id, organization_id, app_namespace_id, app_id);
-- Supports registration-code visibility for the issuing user.
CREATE INDEX ON app_registration_codes (created_by_id);
ALTER TABLE app_registration_codes ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_registration_codes FORCE ROW LEVEL SECURITY;

-- Published versions of an application's table access list.
CREATE TABLE app_list_versions (
  -- Namespace of the application publishing the list.
  app_namespace_id UUID NOT NULL,
  -- Identifier of the application publishing the list.
  app_id UUID NOT NULL,
  -- Namespace of the organization owning the publishing application.
  organization_namespace_id UUID NOT NULL,
  -- Identifier of the organization owning the publishing application.
  organization_id UUID NOT NULL,
  -- Positive version number identifying this application's access list.
  version BIGINT NOT NULL CHECK (version > 0),
  PRIMARY KEY (app_namespace_id, app_id, version),
  UNIQUE (organization_namespace_id, organization_id, app_namespace_id, app_id, version),
  FOREIGN KEY (organization_namespace_id, organization_id, app_namespace_id, app_id)
    REFERENCES apps (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
ALTER TABLE app_list_versions ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_list_versions FORCE ROW LEVEL SECURITY;

-- Requested table operations within a published application access list.
CREATE TABLE app_list_entries (
  -- Namespace of the application requesting table access.
  app_namespace_id UUID NOT NULL,
  -- Identifier of the application requesting table access.
  app_id UUID NOT NULL,
  -- Namespace of the organization owning the requesting application.
  organization_namespace_id UUID NOT NULL,
  -- Identifier of the organization owning the requesting application.
  organization_id UUID NOT NULL,
  -- Published access-list version containing this entry.
  version BIGINT NOT NULL,
  -- Lowercase table identifier covered by the entry, limited to 63 characters.
  table_name TEXT NOT NULL CHECK ((table_name ~ '^[a-z_][a-z0-9_]*$') AND length(table_name) <= 63),
  -- Requested operation, one of `read`, `insert`, `update` or `delete`.
  verb authz.list_verb NOT NULL,
  -- Whether table access requires optional acceptance by the installation.
  optional BOOLEAN NOT NULL,
  PRIMARY KEY (app_namespace_id, app_id, version, table_name, verb),
  FOREIGN KEY (organization_namespace_id, organization_id, app_namespace_id, app_id, version)
    REFERENCES app_list_versions (organization_namespace_id, organization_id, app_namespace_id, app_id, version) ON DELETE CASCADE
);
-- Supports access-list entry cleanup when a published version is deleted.
CREATE INDEX ON app_list_entries (organization_namespace_id, organization_id, app_namespace_id, app_id, version);
ALTER TABLE app_list_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_list_entries FORCE ROW LEVEL SECURITY;

-- `owned_namespace_id` is the namespace the installation creates in when it acts alone.
CREATE TABLE app_installations (
  -- Namespace containing the installation grantee.
  namespace_id UUID NOT NULL,
  -- Installation identifier within its namespace.
  id UUID NOT NULL,
  -- Generated `installation` discriminator for the grantee reference.
  kind authz.grantee_kind GENERATED ALWAYS AS ('installation') STORED NOT NULL,
  -- Namespace of the installed application.
  app_namespace_id UUID NOT NULL,
  -- Identifier of the installed application.
  app_id UUID NOT NULL,
  -- Namespace of the organization hosting the installation.
  organization_namespace_id UUID NOT NULL,
  -- Identifier of the organization hosting the installation.
  organization_id UUID NOT NULL,
  -- Exclusive namespace in which the installation creates objects when acting alone.
  owned_namespace_id UUID NOT NULL UNIQUE DEFAULT gen_random_uuid(),
  -- Published application access-list version accepted by the installation.
  accepted_version BIGINT NOT NULL,
  PRIMARY KEY (namespace_id, id),
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id),
  FOREIGN KEY (app_namespace_id, app_id, accepted_version) REFERENCES app_list_versions (app_namespace_id, app_id, version) ON DELETE CASCADE,
  FOREIGN KEY (namespace_id, id, kind) REFERENCES grantees (namespace_id, id, kind) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id) ON DELETE CASCADE,
  FOREIGN KEY (owned_namespace_id) REFERENCES namespaces (id) DEFERRABLE INITIALLY DEFERRED
);
-- Supports installation lookups by application and cascading access-list version deletion.
CREATE INDEX ON app_installations (app_namespace_id, app_id, accepted_version);
ALTER TABLE app_installations ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_installations FORCE ROW LEVEL SECURITY;

-- Per-resource-category ceilings on installation access roles.
CREATE TABLE installation_permissions (
  -- Namespace of the installation whose access is capped.
  installation_namespace_id UUID NOT NULL,
  -- Identifier of the installation whose access is capped.
  installation_id UUID NOT NULL,
  -- Namespace of the organization hosting the capped installation.
  organization_namespace_id UUID NOT NULL,
  -- Identifier of the organization hosting the capped installation.
  organization_id UUID NOT NULL,
  -- Resource category to which the role ceiling applies.
  kind authz.resource_kind NOT NULL,
  -- Highest permitted access level, one of `reader`, `writer` or `admin`.
  max_role authz.role NOT NULL,
  PRIMARY KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id, kind),
  FOREIGN KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
    REFERENCES app_installations (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
-- Supports role-ceiling checks and permission visibility for the acting installation.
CREATE INDEX ON installation_permissions (installation_namespace_id, installation_id);
ALTER TABLE installation_permissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE installation_permissions FORCE ROW LEVEL SECURITY;

-- Organization access blocks for installed applications.
CREATE TABLE installation_blocks (
  -- Namespace of the organization blocking the installation.
  organization_namespace_id UUID NOT NULL,
  -- Identifier of the organization blocking the installation.
  organization_id UUID NOT NULL,
  -- Namespace of the blocked installation.
  installation_namespace_id UUID NOT NULL,
  -- Identifier of the blocked installation.
  installation_id UUID NOT NULL,
  -- Installation block expiration time, absent for an indefinite block.
  expires_at TIMESTAMPTZ,
  PRIMARY KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id),
  FOREIGN KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
    REFERENCES app_installations (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
-- Supports block checks and block visibility for the acting installation.
CREATE INDEX ON installation_blocks (installation_namespace_id, installation_id);
ALTER TABLE installation_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE installation_blocks FORCE ROW LEVEL SECURITY;

-- Optional application tables explicitly accepted by an installation.
CREATE TABLE installation_optional_tables (
  -- Namespace of the installation accepting optional access.
  installation_namespace_id UUID NOT NULL,
  -- Identifier of the installation accepting optional access.
  installation_id UUID NOT NULL,
  -- Namespace of the organization hosting the accepting installation.
  organization_namespace_id UUID NOT NULL,
  -- Identifier of the organization hosting the accepting installation.
  organization_id UUID NOT NULL,
  -- Accepted optional table identifier from the installation's access-list version.
  table_name TEXT NOT NULL CHECK ((table_name ~ '^[a-z_][a-z0-9_]*$') AND length(table_name) <= 63),
  PRIMARY KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id, table_name),
  FOREIGN KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
    REFERENCES app_installations (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
-- Supports optional-table visibility and acceptance lookups for the acting installation.
CREATE INDEX ON installation_optional_tables (installation_namespace_id, installation_id);
ALTER TABLE installation_optional_tables ENABLE ROW LEVEL SECURITY;
ALTER TABLE installation_optional_tables FORCE ROW LEVEL SECURITY;

-- User consent for installations to act as delegated agents.
CREATE TABLE agent_consents (
  -- Identity of the user granting consent.
  user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  -- Namespace of the installation receiving consent.
  installation_namespace_id UUID NOT NULL,
  -- Identifier of the installation receiving consent.
  installation_id UUID NOT NULL,
  -- Namespace of the organization hosting the consented installation.
  organization_namespace_id UUID NOT NULL,
  -- Identifier of the organization hosting the consented installation.
  organization_id UUID NOT NULL,
  -- Consent expiration time, absent for indefinite consent.
  expires_at TIMESTAMPTZ,
  -- Optional percentage of the user's agent allowance allocated to this installation.
  allowance_percent INTEGER CHECK (allowance_percent BETWEEN 0 AND 100),
  PRIMARY KEY (user_id, installation_namespace_id, installation_id),
  FOREIGN KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
    REFERENCES app_installations (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
-- Supports consent cleanup when the receiving installation is deleted.
CREATE INDEX ON agent_consents (organization_namespace_id, organization_id, installation_namespace_id, installation_id);
ALTER TABLE agent_consents ENABLE ROW LEVEL SECURITY;
ALTER TABLE agent_consents FORCE ROW LEVEL SECURITY;

-- Platform access blocks for registered application identities.
CREATE TABLE app_blocks (
  -- Namespace of the blocked application.
  app_namespace_id UUID NOT NULL,
  -- Identifier of the blocked application.
  app_id UUID NOT NULL,
  -- Application block expiration time, absent for an indefinite block.
  expires_at TIMESTAMPTZ,
  PRIMARY KEY (app_namespace_id, app_id)
);
ALTER TABLE app_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_blocks FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE apps, app_wake_endpoints, app_registration_codes, app_list_versions, app_list_entries,
  app_installations, installation_permissions, installation_blocks, installation_optional_tables, agent_consents, app_blocks
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
