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
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id),
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id, kind),
  UNIQUE (namespace_id, id, archived),
  -- Extension schemas carry a resource's organization and archive in one key through these.
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id, archived),
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id, kind, archived),
  -- Extension schemas pin their copy of a resource's parent through this key, so moving the resource rewrites the copy.
  UNIQUE (namespace_id, id, parent_namespace_id, parent_id),
  CHECK ((parent_namespace_id IS NULL) = (parent_id IS NULL)),
  CHECK ((parent_namespace_id, parent_id) <> (namespace_id, id)),
  CHECK ((kind = 'organization'::authz.resource_kind) = ((namespace_id, id) = (organization_namespace_id, organization_id))),
  CHECK ((kind = 'organization'::authz.resource_kind) = (parent_id IS NULL)),
  CHECK ((kind = 'organization'::authz.resource_kind) = (parent_kind IS NULL)),
  CHECK (
    kind = 'organization'::authz.resource_kind
    OR (kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind) AND parent_kind IN ('organization'::authz.resource_kind, 'folder'::authz.resource_kind))
    OR (kind = 'ownable'::authz.resource_kind AND parent_kind = 'project'::authz.resource_kind)
  ),
  CHECK ((created_by_installation_namespace_id IS NULL) = (created_by_installation_id IS NULL)),
  CHECK (created_by_id IS NULL OR created_by_installation_id IS NULL),
  CHECK ((kind = 'ownable'::authz.resource_kind) = (created_by_id IS NOT NULL OR created_by_installation_id IS NOT NULL)),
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
CREATE INDEX ON resources (parent_namespace_id, parent_id);
CREATE INDEX ON resources (created_by_id);
CREATE INDEX ON resources (created_by_installation_namespace_id, created_by_installation_id);
CREATE INDEX ON resources (namespace_id, id) WHERE writers_can_share;
ALTER TABLE resources ENABLE ROW LEVEL SECURITY;
ALTER TABLE resources FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE resources
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar;
