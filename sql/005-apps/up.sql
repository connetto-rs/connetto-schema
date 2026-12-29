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
COMMENT ON TABLE apps IS 'Registered applications owned by organizations.';
COMMENT ON COLUMN apps.namespace_id IS 'Namespace containing the application.';
COMMENT ON COLUMN apps.id IS 'Application identifier within its namespace.';
COMMENT ON COLUMN apps.organization_namespace_id IS 'Namespace of the organization owning the application.';
COMMENT ON COLUMN apps.organization_id IS 'Identifier of the organization owning the application.';
COMMENT ON COLUMN apps.name IS 'Nonempty application name, limited to 200 characters.';
COMMENT ON COLUMN apps.public_key IS 'Optional 32-byte application public key.';
COMMENT ON COLUMN apps.listed IS 'Whether the application is visible to signed-in and anonymous callers.';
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
COMMENT ON TABLE app_wake_endpoints IS 'Application wake endpoints associated with their owning organizations.';
COMMENT ON COLUMN app_wake_endpoints.app_namespace_id IS 'Namespace of the application to wake.';
COMMENT ON COLUMN app_wake_endpoints.app_id IS 'Identifier of the application to wake.';
COMMENT ON COLUMN app_wake_endpoints.organization_namespace_id IS 'Namespace of the organization owning the endpoint''s application.';
COMMENT ON COLUMN app_wake_endpoints.organization_id IS 'Identifier of the organization owning the endpoint''s application.';
COMMENT ON COLUMN app_wake_endpoints.wake_url IS 'HTTPS wake endpoint address, limited to 2048 characters.';
-- Supports endpoint lookups by owning organization and cascading application deletion.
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
  code_hash BYTEA NOT NULL UNIQUE CHECK (octet_length(code_hash) = 32),
  created_by_id UUID NOT NULL,
  expires_at TIMESTAMPTZ NOT NULL,
  PRIMARY KEY (namespace_id, id),
  FOREIGN KEY (organization_namespace_id, organization_id, app_namespace_id, app_id)
    REFERENCES apps (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
COMMENT ON TABLE app_registration_codes IS 'Expiring hashed codes for application registration.';
COMMENT ON COLUMN app_registration_codes.namespace_id IS 'Namespace containing the registration code.';
COMMENT ON COLUMN app_registration_codes.id IS 'Registration code identifier within its namespace.';
COMMENT ON COLUMN app_registration_codes.app_namespace_id IS 'Namespace of the application being registered.';
COMMENT ON COLUMN app_registration_codes.app_id IS 'Identifier of the application being registered.';
COMMENT ON COLUMN app_registration_codes.organization_namespace_id IS 'Namespace of the organization owning the registering application.';
COMMENT ON COLUMN app_registration_codes.organization_id IS 'Identifier of the organization owning the registering application.';
COMMENT ON COLUMN app_registration_codes.code_hash IS 'SHA-256 hash of the registration code, which alone names the row at redemption.';
COMMENT ON COLUMN app_registration_codes.created_by_id IS 'Identity of the user who issued the registration code.';
COMMENT ON COLUMN app_registration_codes.expires_at IS 'Code expiration time by the issuing client''s clock, required to fall within one hour of validation with five minutes of leeway for clock skew.';
-- Supports registration-code cleanup when the owning application is deleted.
CREATE INDEX ON app_registration_codes (organization_namespace_id, organization_id, app_namespace_id, app_id);
-- Supports registration-code visibility for the issuing user.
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
COMMENT ON TABLE app_list_versions IS 'Published versions of an application''s table access list.';
COMMENT ON COLUMN app_list_versions.app_namespace_id IS 'Namespace of the application publishing the list.';
COMMENT ON COLUMN app_list_versions.app_id IS 'Identifier of the application publishing the list.';
COMMENT ON COLUMN app_list_versions.organization_namespace_id IS 'Namespace of the organization owning the publishing application.';
COMMENT ON COLUMN app_list_versions.organization_id IS 'Identifier of the organization owning the publishing application.';
COMMENT ON COLUMN app_list_versions.version IS 'Positive version number identifying this application''s access list.';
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
COMMENT ON TABLE app_list_entries IS 'Requested table operations within a published application access list.';
COMMENT ON COLUMN app_list_entries.app_namespace_id IS 'Namespace of the application requesting table access.';
COMMENT ON COLUMN app_list_entries.app_id IS 'Identifier of the application requesting table access.';
COMMENT ON COLUMN app_list_entries.organization_namespace_id IS 'Namespace of the organization owning the requesting application.';
COMMENT ON COLUMN app_list_entries.organization_id IS 'Identifier of the organization owning the requesting application.';
COMMENT ON COLUMN app_list_entries.version IS 'Published access-list version containing this entry.';
COMMENT ON COLUMN app_list_entries.table_name IS 'Lowercase table identifier covered by the entry, limited to 63 characters.';
COMMENT ON COLUMN app_list_entries.verb IS 'Requested operation, one of `read`, `insert`, `update` or `delete`.';
COMMENT ON COLUMN app_list_entries.optional IS 'Whether table access requires optional acceptance by the installation.';
-- Supports access-list entry cleanup when a published version is deleted.
CREATE INDEX ON app_list_entries (organization_namespace_id, organization_id, app_namespace_id, app_id, version);
ALTER TABLE app_list_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_list_entries FORCE ROW LEVEL SECURITY;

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
COMMENT ON TABLE app_installations IS '`owned_namespace_id` is the namespace the installation creates in when it acts alone.';
COMMENT ON COLUMN app_installations.namespace_id IS 'Namespace containing the installation grantee.';
COMMENT ON COLUMN app_installations.id IS 'Installation identifier within its namespace.';
COMMENT ON COLUMN app_installations.kind IS 'Generated `installation` discriminator for the grantee reference.';
COMMENT ON COLUMN app_installations.app_namespace_id IS 'Namespace of the installed application.';
COMMENT ON COLUMN app_installations.app_id IS 'Identifier of the installed application.';
COMMENT ON COLUMN app_installations.organization_namespace_id IS 'Namespace of the organization hosting the installation.';
COMMENT ON COLUMN app_installations.organization_id IS 'Identifier of the organization hosting the installation.';
COMMENT ON COLUMN app_installations.owned_namespace_id IS 'Exclusive namespace in which the installation creates objects when acting alone.';
COMMENT ON COLUMN app_installations.accepted_version IS 'Published application access-list version accepted by the installation.';
-- Supports installation lookups by application and cascading access-list version deletion.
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
  PRIMARY KEY (installation_namespace_id, installation_id, kind),
  CHECK (kind IN ('organization'::authz.resource_kind, 'folder'::authz.resource_kind, 'project'::authz.resource_kind, 'ownable'::authz.resource_kind)),
  FOREIGN KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
    REFERENCES app_installations (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
COMMENT ON TABLE installation_permissions IS 'Per-resource-category ceilings on installation access roles.';
COMMENT ON COLUMN installation_permissions.installation_namespace_id IS 'Namespace of the installation whose access is capped.';
COMMENT ON COLUMN installation_permissions.installation_id IS 'Identifier of the installation whose access is capped.';
COMMENT ON COLUMN installation_permissions.organization_namespace_id IS 'Namespace of the organization hosting the capped installation.';
COMMENT ON COLUMN installation_permissions.organization_id IS 'Identifier of the organization hosting the capped installation.';
COMMENT ON COLUMN installation_permissions.kind IS 'Live resource category to which the role ceiling applies, which an ownable''s copies share.';
COMMENT ON COLUMN installation_permissions.max_role IS 'Highest permitted access level, one of `reader`, `writer` or `admin`.';
ALTER TABLE installation_permissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE installation_permissions FORCE ROW LEVEL SECURITY;

CREATE TABLE installation_blocks (
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  installation_namespace_id UUID NOT NULL,
  installation_id UUID NOT NULL,
  expires_at TIMESTAMPTZ,
  PRIMARY KEY (installation_namespace_id, installation_id),
  FOREIGN KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
    REFERENCES app_installations (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
COMMENT ON TABLE installation_blocks IS 'Organization access blocks for installed applications.';
COMMENT ON COLUMN installation_blocks.organization_namespace_id IS 'Namespace of the organization blocking the installation.';
COMMENT ON COLUMN installation_blocks.organization_id IS 'Identifier of the organization blocking the installation.';
COMMENT ON COLUMN installation_blocks.installation_namespace_id IS 'Namespace of the blocked installation.';
COMMENT ON COLUMN installation_blocks.installation_id IS 'Identifier of the blocked installation.';
COMMENT ON COLUMN installation_blocks.expires_at IS 'Installation block expiration time, absent for an indefinite block.';
ALTER TABLE installation_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE installation_blocks FORCE ROW LEVEL SECURITY;

CREATE TABLE installation_optional_tables (
  installation_namespace_id UUID NOT NULL,
  installation_id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  table_name TEXT NOT NULL CHECK ((table_name ~ '^[a-z_][a-z0-9_]*$') AND length(table_name) <= 63),
  PRIMARY KEY (installation_namespace_id, installation_id, table_name),
  FOREIGN KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
    REFERENCES app_installations (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
COMMENT ON TABLE installation_optional_tables IS 'Optional application tables explicitly accepted by an installation.';
COMMENT ON COLUMN installation_optional_tables.installation_namespace_id IS 'Namespace of the installation accepting optional access.';
COMMENT ON COLUMN installation_optional_tables.installation_id IS 'Identifier of the installation accepting optional access.';
COMMENT ON COLUMN installation_optional_tables.organization_namespace_id IS 'Namespace of the organization hosting the accepting installation.';
COMMENT ON COLUMN installation_optional_tables.organization_id IS 'Identifier of the organization hosting the accepting installation.';
COMMENT ON COLUMN installation_optional_tables.table_name IS 'Accepted optional table identifier from the installation''s access-list version.';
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
COMMENT ON TABLE agent_consents IS 'User consent for installations to act as delegated agents.';
COMMENT ON COLUMN agent_consents.user_id IS 'Identity of the user granting consent.';
COMMENT ON COLUMN agent_consents.installation_namespace_id IS 'Namespace of the installation receiving consent.';
COMMENT ON COLUMN agent_consents.installation_id IS 'Identifier of the installation receiving consent.';
COMMENT ON COLUMN agent_consents.organization_namespace_id IS 'Namespace of the organization hosting the consented installation.';
COMMENT ON COLUMN agent_consents.organization_id IS 'Identifier of the organization hosting the consented installation.';
COMMENT ON COLUMN agent_consents.expires_at IS 'Consent expiration time, absent for indefinite consent.';
COMMENT ON COLUMN agent_consents.allowance_percent IS 'Optional percentage of the user''s agent allowance allocated to this installation.';
-- Supports consent cleanup when the receiving installation is deleted.
CREATE INDEX ON agent_consents (organization_namespace_id, organization_id, installation_namespace_id, installation_id);
ALTER TABLE agent_consents ENABLE ROW LEVEL SECURITY;
ALTER TABLE agent_consents FORCE ROW LEVEL SECURITY;

CREATE TABLE app_blocks (
  app_namespace_id UUID NOT NULL,
  app_id UUID NOT NULL,
  expires_at TIMESTAMPTZ,
  PRIMARY KEY (app_namespace_id, app_id)
);
COMMENT ON TABLE app_blocks IS 'Platform access blocks for registered application identities.';
COMMENT ON COLUMN app_blocks.app_namespace_id IS 'Namespace of the blocked application.';
COMMENT ON COLUMN app_blocks.app_id IS 'Identifier of the blocked application.';
COMMENT ON COLUMN app_blocks.expires_at IS 'Application block expiration time, absent for an indefinite block.';
ALTER TABLE app_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_blocks FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE apps, app_wake_endpoints, app_registration_codes, app_list_versions, app_list_entries,
  app_installations, installation_permissions, installation_blocks, installation_optional_tables, agent_consents, app_blocks
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
