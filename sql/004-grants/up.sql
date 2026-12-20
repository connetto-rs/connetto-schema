CREATE TABLE grants (
  resource_namespace_id UUID NOT NULL,
  resource_id UUID NOT NULL,
  resource_kind authz.resource_kind NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  grantee_namespace_id UUID NOT NULL,
  grantee_id UUID NOT NULL,
  grantee_kind authz.grantee_kind NOT NULL,
  role authz.role NOT NULL,
  expires_at TIMESTAMPTZ,
  resource_archived BOOLEAN NOT NULL DEFAULT FALSE,
  PRIMARY KEY (resource_namespace_id, resource_id, grantee_namespace_id, grantee_id),
  CONSTRAINT grants_resource_fkey
    FOREIGN KEY (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE,
  CONSTRAINT grants_resource_archive_fkey
    FOREIGN KEY (resource_namespace_id, resource_id, resource_archived)
    REFERENCES resources (namespace_id, id, archived) ON UPDATE CASCADE DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (grantee_namespace_id, grantee_id, grantee_kind) REFERENCES grantees (namespace_id, id, kind) ON DELETE CASCADE,
  CHECK (grantee_kind NOT IN ('everyone'::authz.grantee_kind, 'signed_in'::authz.grantee_kind, 'link'::authz.grantee_kind) OR role < 'admin'::authz.role)
);
COMMENT ON TABLE grants IS 'Resource roles assigned to non-user grantees.';
COMMENT ON COLUMN grants.resource_namespace_id IS 'Namespace of the resource covered by the grant.';
COMMENT ON COLUMN grants.resource_id IS 'Identifier of the resource covered by the grant.';
COMMENT ON COLUMN grants.resource_kind IS 'Kind of the resource covered by the grant.';
COMMENT ON COLUMN grants.organization_namespace_id IS 'Namespace of the organization containing the granted resource.';
COMMENT ON COLUMN grants.organization_id IS 'Identifier of the organization containing the granted resource.';
COMMENT ON COLUMN grants.grantee_namespace_id IS 'Namespace of the principal receiving the grant.';
COMMENT ON COLUMN grants.grantee_id IS 'Identifier of the principal receiving the grant.';
COMMENT ON COLUMN grants.grantee_kind IS 'Grantee category used to restrict audience and link privileges.';
COMMENT ON COLUMN grants.role IS 'Granted access level, one of `reader`, `writer` or `admin`.';
COMMENT ON COLUMN grants.expires_at IS 'Grant expiration time, absent for an indefinite grant.';
COMMENT ON COLUMN grants.resource_archived IS 'Resource archive state maintained through cascading updates.';
-- Supports caller grantee access checks and cascading grantee deletion.
CREATE INDEX ON grants (grantee_namespace_id, grantee_id);
-- Supports the organization grants of a caller grantee.
CREATE INDEX ON grants (grantee_namespace_id, grantee_id) WHERE resource_kind = 'organization';
ALTER TABLE grants ENABLE ROW LEVEL SECURITY;
ALTER TABLE grants FORCE ROW LEVEL SECURITY;

CREATE TABLE user_grants (
  resource_namespace_id UUID NOT NULL,
  resource_id UUID NOT NULL,
  resource_kind authz.resource_kind NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  role authz.role NOT NULL,
  expires_at TIMESTAMPTZ,
  resource_archived BOOLEAN NOT NULL DEFAULT FALSE,
  PRIMARY KEY (resource_namespace_id, resource_id, user_id),
  CONSTRAINT user_grants_resource_fkey
    FOREIGN KEY (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE,
  CONSTRAINT user_grants_resource_archive_fkey
    FOREIGN KEY (resource_namespace_id, resource_id, resource_archived)
    REFERENCES resources (namespace_id, id, archived) ON UPDATE CASCADE DEFERRABLE INITIALLY DEFERRED
);
COMMENT ON TABLE user_grants IS 'Resource roles granted directly to individual users.';
COMMENT ON COLUMN user_grants.resource_namespace_id IS 'Namespace of the resource covered by the user grant.';
COMMENT ON COLUMN user_grants.resource_id IS 'Identifier of the resource covered by the user grant.';
COMMENT ON COLUMN user_grants.resource_kind IS 'Kind of the resource covered by the user grant.';
COMMENT ON COLUMN user_grants.organization_namespace_id IS 'Namespace of the organization containing the granted resource.';
COMMENT ON COLUMN user_grants.organization_id IS 'Identifier of the organization containing the granted resource.';
COMMENT ON COLUMN user_grants.user_id IS 'Identity of the user receiving access.';
COMMENT ON COLUMN user_grants.role IS 'User access level, one of `reader`, `writer` or `admin`.';
COMMENT ON COLUMN user_grants.expires_at IS 'User grant expiration time, absent for indefinite access.';
COMMENT ON COLUMN user_grants.resource_archived IS 'Resource archive state maintained through cascading updates.';
-- Supports direct user access checks and cascading user deletion.
CREATE INDEX ON user_grants (user_id);
-- Supports a user's organization grants.
CREATE INDEX ON user_grants (user_id) WHERE resource_kind = 'organization';
ALTER TABLE user_grants ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_grants FORCE ROW LEVEL SECURITY;

CREATE TABLE share_links (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  kind authz.grantee_kind GENERATED ALWAYS AS ('link') STORED NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  expires_at TIMESTAMPTZ,
  revoked_at TIMESTAMPTZ,
  created_by_id UUID NOT NULL,
  PRIMARY KEY (namespace_id, id),
  FOREIGN KEY (namespace_id, id, kind) REFERENCES grantees (namespace_id, id, kind) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id) ON DELETE CASCADE
);
COMMENT ON TABLE share_links IS 'Revocable share-link identities used as grant recipients.';
COMMENT ON COLUMN share_links.namespace_id IS 'Namespace containing the share-link grantee.';
COMMENT ON COLUMN share_links.id IS 'Share-link identifier within its namespace.';
COMMENT ON COLUMN share_links.kind IS 'Generated `link` discriminator for the grantee reference.';
COMMENT ON COLUMN share_links.organization_namespace_id IS 'Namespace of the organization containing the share link.';
COMMENT ON COLUMN share_links.organization_id IS 'Identifier of the organization containing the share link.';
COMMENT ON COLUMN share_links.expires_at IS 'Link expiration time, absent for a link without an expiration.';
COMMENT ON COLUMN share_links.revoked_at IS 'Time of link revocation, absent while unrevoked.';
COMMENT ON COLUMN share_links.created_by_id IS 'Identity of the user who created the share link.';
-- Supports organization-admin link access and cascading organization deletion.
CREATE INDEX ON share_links (organization_namespace_id, organization_id);
-- Supports creator visibility and revocation of share links.
CREATE INDEX ON share_links (created_by_id);
ALTER TABLE share_links ENABLE ROW LEVEL SECURITY;
ALTER TABLE share_links FORCE ROW LEVEL SECURITY;

CREATE TABLE user_blocks (
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  user_id UUID NOT NULL,
  expires_at TIMESTAMPTZ,
  PRIMARY KEY (organization_namespace_id, organization_id, user_id)
);
COMMENT ON TABLE user_blocks IS 'Organization-specific access blocks for user identities.';
COMMENT ON COLUMN user_blocks.organization_namespace_id IS 'Namespace of the organization applying the user block.';
COMMENT ON COLUMN user_blocks.organization_id IS 'Identifier of the organization applying the user block.';
COMMENT ON COLUMN user_blocks.user_id IS 'Identity of the blocked user.';
COMMENT ON COLUMN user_blocks.expires_at IS 'User block expiration time, absent for an indefinite block.';
-- Supports caller block lookups across organizations.
CREATE INDEX ON user_blocks (user_id);
ALTER TABLE user_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_blocks FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE grants, user_grants, share_links, user_blocks
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
