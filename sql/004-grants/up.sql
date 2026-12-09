-- Resource roles assigned to non-user grantees.
CREATE TABLE grants (
  -- Namespace of the resource covered by the grant.
  resource_namespace_id UUID NOT NULL,
  -- Identifier of the resource covered by the grant.
  resource_id UUID NOT NULL,
  -- Kind of the resource covered by the grant.
  resource_kind authz.resource_kind NOT NULL,
  -- Namespace of the organization containing the granted resource.
  organization_namespace_id UUID NOT NULL,
  -- Identifier of the organization containing the granted resource.
  organization_id UUID NOT NULL,
  -- Namespace of the principal receiving the grant.
  grantee_namespace_id UUID NOT NULL,
  -- Identifier of the principal receiving the grant.
  grantee_id UUID NOT NULL,
  -- Grantee category used to restrict audience and link privileges.
  grantee_kind authz.grantee_kind NOT NULL,
  -- Granted access level, one of `reader`, `writer` or `admin`.
  role authz.role NOT NULL,
  -- Grant expiration time, absent for an indefinite grant.
  expires_at TIMESTAMPTZ,
  -- Resource archive state maintained through cascading updates.
  resource_archived BOOLEAN NOT NULL DEFAULT FALSE,
  PRIMARY KEY (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id),
  CONSTRAINT grants_resource_fkey
    FOREIGN KEY (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE,
  CONSTRAINT grants_resource_archive_fkey
    FOREIGN KEY (resource_namespace_id, resource_id, resource_archived)
    REFERENCES resources (namespace_id, id, archived) ON UPDATE CASCADE DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (grantee_namespace_id, grantee_id, grantee_kind) REFERENCES grantees (namespace_id, id, kind) ON DELETE CASCADE,
  CHECK (grantee_kind NOT IN ('everyone'::authz.grantee_kind, 'signed_in'::authz.grantee_kind, 'link'::authz.grantee_kind) OR role < 'admin'::authz.role)
);
-- Supports caller grantee access checks and cascading grantee deletion.
CREATE INDEX ON grants (grantee_namespace_id, grantee_id);
-- Supports the organization grants of a caller grantee.
CREATE INDEX ON grants (grantee_namespace_id, grantee_id) WHERE resource_kind = 'organization';
ALTER TABLE grants ENABLE ROW LEVEL SECURITY;
ALTER TABLE grants FORCE ROW LEVEL SECURITY;

-- Resource roles granted directly to individual users.
CREATE TABLE user_grants (
  -- Namespace of the resource covered by the user grant.
  resource_namespace_id UUID NOT NULL,
  -- Identifier of the resource covered by the user grant.
  resource_id UUID NOT NULL,
  -- Kind of the resource covered by the user grant.
  resource_kind authz.resource_kind NOT NULL,
  -- Namespace of the organization containing the granted resource.
  organization_namespace_id UUID NOT NULL,
  -- Identifier of the organization containing the granted resource.
  organization_id UUID NOT NULL,
  -- Identity of the user receiving access.
  user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  -- User access level, one of `reader`, `writer` or `admin`.
  role authz.role NOT NULL,
  -- User grant expiration time, absent for indefinite access.
  expires_at TIMESTAMPTZ,
  -- Resource archive state maintained through cascading updates.
  resource_archived BOOLEAN NOT NULL DEFAULT FALSE,
  PRIMARY KEY (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id),
  CONSTRAINT user_grants_resource_fkey
    FOREIGN KEY (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE,
  CONSTRAINT user_grants_resource_archive_fkey
    FOREIGN KEY (resource_namespace_id, resource_id, resource_archived)
    REFERENCES resources (namespace_id, id, archived) ON UPDATE CASCADE DEFERRABLE INITIALLY DEFERRED
);
-- Supports direct user access checks and cascading user deletion.
CREATE INDEX ON user_grants (user_id);
-- Supports a user's organization grants.
CREATE INDEX ON user_grants (user_id) WHERE resource_kind = 'organization';
ALTER TABLE user_grants ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_grants FORCE ROW LEVEL SECURITY;

-- Revocable share-link identities used as grant recipients.
CREATE TABLE share_links (
  -- Namespace containing the share-link grantee.
  namespace_id UUID NOT NULL,
  -- Share-link identifier within its namespace.
  id UUID NOT NULL,
  -- Generated `link` discriminator for the grantee reference.
  kind authz.grantee_kind GENERATED ALWAYS AS ('link') STORED NOT NULL,
  -- Namespace of the organization containing the share link.
  organization_namespace_id UUID NOT NULL,
  -- Identifier of the organization containing the share link.
  organization_id UUID NOT NULL,
  -- Link expiration time, absent for a link without an expiration.
  expires_at TIMESTAMPTZ,
  -- Time of link revocation, absent while unrevoked.
  revoked_at TIMESTAMPTZ,
  -- Identity of the user who created the share link.
  created_by_id UUID NOT NULL,
  PRIMARY KEY (namespace_id, id),
  FOREIGN KEY (namespace_id, id, kind) REFERENCES grantees (namespace_id, id, kind) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id) ON DELETE CASCADE
);
-- Supports organization-admin link access and cascading organization deletion.
CREATE INDEX ON share_links (organization_namespace_id, organization_id);
-- Supports creator visibility and revocation of share links.
CREATE INDEX ON share_links (created_by_id);
ALTER TABLE share_links ENABLE ROW LEVEL SECURITY;
ALTER TABLE share_links FORCE ROW LEVEL SECURITY;

-- Organization-specific access blocks for user identities.
CREATE TABLE user_blocks (
  -- Namespace of the organization applying the user block.
  organization_namespace_id UUID NOT NULL,
  -- Identifier of the organization applying the user block.
  organization_id UUID NOT NULL,
  -- Identity of the blocked user.
  user_id UUID NOT NULL,
  -- User block expiration time, absent for an indefinite block.
  expires_at TIMESTAMPTZ,
  PRIMARY KEY (organization_namespace_id, organization_id, user_id)
);
-- Supports caller block lookups across organizations.
CREATE INDEX ON user_blocks (user_id);
ALTER TABLE user_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_blocks FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE grants, user_grants, share_links, user_blocks
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
