CREATE TABLE resources (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  kind authz.resource_kind NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  parent_namespace_id UUID,
  parent_id UUID,
  parent_kind authz.resource_kind,
  created_by_id UUID,
  created_by_installation_namespace_id UUID,
  created_by_installation_id UUID,
  archived_at TIMESTAMPTZ,
  parent_archived BOOLEAN NOT NULL DEFAULT FALSE,
  inherits_archive BOOLEAN NOT NULL DEFAULT FALSE,
  archived BOOLEAN GENERATED ALWAYS AS (archived_at IS NOT NULL OR inherits_archive) STORED NOT NULL,
  writers_can_share BOOLEAN NOT NULL DEFAULT FALSE,
  PRIMARY KEY (namespace_id, id),
  -- Root keys of owned rows name their root's kind through this key.
  UNIQUE (namespace_id, id, kind),
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id),
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id, kind),
  UNIQUE (namespace_id, id, archived),
  -- Extension schemas carry a resource's organization and archive in one key through these.
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id, archived),
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id, kind, archived),
  -- Extension schemas pin their copy of a resource's parent through this key, so moving the resource rewrites the copy.
  UNIQUE (namespace_id, id, parent_namespace_id, parent_id),
  -- Extension schemas naming another resource with its parent use this key, so one of another organization fails like a missing one.
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id, parent_namespace_id, parent_id),
  CHECK ((parent_namespace_id IS NULL) = (parent_id IS NULL)),
  CHECK ((parent_namespace_id, parent_id) <> (namespace_id, id)),
  CHECK ((kind = 'organization'::authz.resource_kind) = ((namespace_id, id) = (organization_namespace_id, organization_id))),
  CHECK ((kind = 'organization'::authz.resource_kind) = (parent_id IS NULL)),
  CHECK ((kind = 'organization'::authz.resource_kind) = (parent_kind IS NULL)),
  CHECK (
    kind = 'organization'::authz.resource_kind
    OR (kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind) AND parent_kind IN ('organization'::authz.resource_kind, 'folder'::authz.resource_kind))
    OR (kind = 'ownable'::authz.resource_kind AND parent_kind = 'project'::authz.resource_kind)
    OR (kind IN ('fork'::authz.resource_kind, 'revision'::authz.resource_kind) AND parent_kind = 'ownable'::authz.resource_kind)
    OR (kind IN ('savepoint'::authz.resource_kind, 'submission'::authz.resource_kind) AND parent_kind = 'fork'::authz.resource_kind)
    OR (kind = 'proposal'::authz.resource_kind AND parent_kind = 'submission'::authz.resource_kind)
  ),
  CHECK ((created_by_installation_namespace_id IS NULL) = (created_by_installation_id IS NULL)),
  CHECK ((kind IN ('ownable'::authz.resource_kind, 'fork'::authz.resource_kind)) = (created_by_id IS NOT NULL OR created_by_installation_id IS NOT NULL)),
  CHECK (inherits_archive = parent_archived),
  CHECK (kind <> 'organization'::authz.resource_kind OR NOT parent_archived),
  FOREIGN KEY (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id) ON DELETE CASCADE,
  CONSTRAINT resources_parent_fkey
    FOREIGN KEY (organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE,
  -- Checked at commit, as an archive cascades to a descendant along more than one path. Deletion follows resources_parent_fkey.
  CONSTRAINT resources_parent_archive_fkey
    FOREIGN KEY (parent_namespace_id, parent_id, parent_archived)
    REFERENCES resources (namespace_id, id, archived) ON UPDATE CASCADE DEFERRABLE INITIALLY DEFERRED
);
COMMENT ON TABLE resources IS 'Hierarchical authorization resources with organization scope and inherited archive state.';
COMMENT ON COLUMN resources.namespace_id IS 'Namespace containing the resource.';
COMMENT ON COLUMN resources.id IS 'Resource identifier within its namespace.';
COMMENT ON COLUMN resources.kind IS 'Resource category, a live kind or a copy kind of an ownable.';
COMMENT ON COLUMN resources.organization_namespace_id IS 'Namespace of the organization containing the resource.';
COMMENT ON COLUMN resources.organization_id IS 'Identifier of the organization containing the resource.';
COMMENT ON COLUMN resources.parent_namespace_id IS 'Namespace of the parent resource, absent for organizations.';
COMMENT ON COLUMN resources.parent_id IS 'Identifier of the parent resource within the same organization.';
COMMENT ON COLUMN resources.parent_kind IS 'Parent category used to constrain the resource hierarchy.';
COMMENT ON COLUMN resources.created_by_id IS 'Identity of the user who created an ownable or a fork, absent when an installation created it alone.';
COMMENT ON COLUMN resources.created_by_installation_namespace_id IS 'Namespace of the installation that created an ownable or a fork, alone or acting for the user.';
COMMENT ON COLUMN resources.created_by_installation_id IS 'Identifier of the installation that created an ownable or a fork, alone or acting for the user.';
COMMENT ON COLUMN resources.archived_at IS 'Time of direct archival, absent when the resource is not directly archived.';
COMMENT ON COLUMN resources.parent_archived IS 'Parent archive state maintained through cascading updates.';
COMMENT ON COLUMN resources.inherits_archive IS 'Whether archival is inherited, constrained to match the parent archive state.';
COMMENT ON COLUMN resources.archived IS 'Generated effective archive state combining direct and inherited archival.';
COMMENT ON COLUMN resources.writers_can_share IS 'Whether writers may share this resource.';
-- Supports descendant access traversal by kind and cascading parent archival and deletion.
CREATE INDEX ON resources (parent_namespace_id, parent_id, kind);
-- Supports the sharable children of the containers a writer reaches.
CREATE INDEX ON resources (parent_namespace_id, parent_id) WHERE writers_can_share;
-- Supports ownable lookups by the creating user.
CREATE INDEX ON resources (created_by_id);
-- Supports ownable lookups by the creating installation.
CREATE INDEX ON resources (created_by_installation_namespace_id, created_by_installation_id);
-- Supports finding the copies under a live root, a fork or a submission.
CREATE INDEX ON resources (kind, parent_namespace_id, parent_id)
  WHERE kind IN ('fork'::authz.resource_kind, 'savepoint'::authz.resource_kind, 'submission'::authz.resource_kind,
    'proposal'::authz.resource_kind, 'revision'::authz.resource_kind);
-- Supports finding the revisions in an organization.
CREATE INDEX ON resources (organization_namespace_id, organization_id) INCLUDE (namespace_id, id)
  WHERE kind = 'revision'::authz.resource_kind;
-- Supports resource lookups for writer-authorized sharing.
CREATE INDEX ON resources (namespace_id, id) WHERE writers_can_share;
-- Supports the sharable resources of a writer's organizations.
CREATE INDEX ON resources (organization_namespace_id, organization_id) WHERE writers_can_share;
ALTER TABLE resources ENABLE ROW LEVEL SECURITY;
ALTER TABLE resources FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE resources
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
