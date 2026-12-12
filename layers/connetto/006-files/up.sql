-- Lifecycle of a stored chunk, `pending` until written, `stored` once durable, `deleting` once the sweep reclaims it.
CREATE TYPE connetto_chunk_state AS ENUM ('pending', 'stored', 'deleting');

-- One upload of a file by one uploader, a user, a share link or an installation.
CREATE TABLE connetto_file_manifests (
  -- Database-generated manifest number.
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  -- 32-byte content identity of the file.
  file_id BYTEA NOT NULL CHECK (octet_length(file_id) = 32),
  -- Declared size of the file in bytes.
  total_len BIGINT NOT NULL,
  -- Bytes the server accepted for this upload so far.
  accepted_len BIGINT NOT NULL DEFAULT 0 CHECK (accepted_len >= 0),
  -- Whether the upload completed and its file is servable.
  committed BOOLEAN NOT NULL DEFAULT false,
  -- Whether the store lost chunks this upload names, until a new upload restores them.
  lost BOOLEAN NOT NULL DEFAULT false,
  -- Declaration time, stamped by the database.
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- User who uploaded the file, exclusive with the share link and the installation.
  uploader_user_id UUID,
  -- Namespace of the share link the file was uploaded under.
  uploader_share_link_namespace_id UUID,
  -- Share link the file was uploaded under, within its namespace.
  uploader_share_link_id UUID,
  -- Namespace of the installation that uploaded the file.
  uploader_installation_namespace_id UUID,
  -- Installation that uploaded the file, within its namespace.
  uploader_installation_id UUID,
  -- Key of the share link or installation that uploaded the file, matching the key of its attachments.
  uploader_key UUID,
  -- Another account whose device carried the upload for the uploader, `NULL` for the uploader's own upload.
  carried_by_user_id UUID,
  CHECK ((uploader_share_link_namespace_id IS NULL) = (uploader_share_link_id IS NULL)),
  CHECK ((uploader_installation_namespace_id IS NULL) = (uploader_installation_id IS NULL)),
  CHECK ((uploader_user_id IS NOT NULL AND uploader_share_link_id IS NULL AND uploader_installation_id IS NULL)
    OR (uploader_user_id IS NULL AND uploader_share_link_id IS NOT NULL AND uploader_installation_id IS NULL)
    OR (uploader_user_id IS NULL AND uploader_share_link_id IS NULL AND uploader_installation_id IS NOT NULL)),
  CHECK (accepted_len <= total_len)
);
-- One upload of a file per uploader.
CREATE UNIQUE INDEX connetto_file_manifests_uploader_key ON connetto_file_manifests (file_id, uploader_user_id,
  uploader_share_link_namespace_id, uploader_share_link_id, uploader_installation_namespace_id, uploader_installation_id) NULLS NOT DISTINCT;
-- Supports the sweep's scan of stale incomplete uploads.
CREATE INDEX connetto_file_manifests_incomplete_created_at ON connetto_file_manifests (created_at) WHERE NOT committed;
-- Supports a user's storage quota and reads of its own uploads.
CREATE INDEX connetto_file_manifests_uploader_user ON connetto_file_manifests (uploader_user_id);
-- Supports a share link's storage quota and reads of its own uploads.
CREATE INDEX connetto_file_manifests_uploader_share_link ON connetto_file_manifests (uploader_share_link_namespace_id, uploader_share_link_id);
-- Supports an installation's storage quota and reads of its own uploads.
CREATE INDEX connetto_file_manifests_uploader_installation ON connetto_file_manifests (uploader_installation_namespace_id, uploader_installation_id);

-- The ordered chunks of one upload.
CREATE TABLE connetto_file_manifest_chunks (
  -- Upload the chunk belongs to.
  manifest_id BIGINT NOT NULL REFERENCES connetto_file_manifests(id) ON DELETE CASCADE,
  -- Zero-based position of the chunk in the file.
  position BIGINT NOT NULL CHECK (position >= 0),
  -- 32-byte content hash of the chunk.
  chunk_hash BYTEA NOT NULL CHECK (octet_length(chunk_hash) = 32),
  -- Size of the chunk in bytes.
  chunk_len BIGINT NOT NULL CHECK (chunk_len > 0),
  -- Whether this upload's copy of the chunk reached the store.
  stored BOOLEAN NOT NULL DEFAULT false,
  PRIMARY KEY (manifest_id, position)
);
-- Supports the sweep's search for chunks no upload names.
CREATE INDEX connetto_file_manifest_chunks_chunk_hash ON connetto_file_manifest_chunks (chunk_hash);

-- Every chunk the store holds or is about to hold or reclaim, keyed by its content hash.
CREATE TABLE connetto_file_chunks (
  -- 32-byte content hash of the chunk.
  id BYTEA PRIMARY KEY CHECK (octet_length(id) = 32),
  -- Lifecycle of the chunk in the store.
  state connetto_chunk_state NOT NULL
);
-- Supports resuming reclamations at startup.
CREATE INDEX connetto_file_chunks_deleting ON connetto_file_chunks (id) WHERE state = 'deleting'::connetto_chunk_state;

-- Bytes the deployment served and accepted on each UTC day.
CREATE TABLE connetto_file_traffic_days (
  -- UTC day the totals cover.
  id DATE PRIMARY KEY,
  -- Bytes served that day.
  served_len BIGINT NOT NULL DEFAULT 0 CHECK (served_len >= 0),
  -- Bytes accepted that day.
  accepted_len BIGINT NOT NULL DEFAULT 0 CHECK (accepted_len >= 0)
);

-- An opaque key standing for one share link or one installation in the attachments it makes, readable by its principal and the file service.
CREATE TABLE connetto_file_principal_keys (
  -- Database-generated key.
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  -- Namespace of the share link the key stands for.
  share_link_namespace_id UUID,
  -- Share link the key stands for, within its namespace.
  share_link_id UUID,
  -- Namespace of the installation the key stands for.
  installation_namespace_id UUID,
  -- Installation the key stands for, within its namespace.
  installation_id UUID,
  CHECK ((share_link_namespace_id IS NULL) = (share_link_id IS NULL)),
  CHECK ((installation_namespace_id IS NULL) = (installation_id IS NULL)),
  CHECK ((share_link_id IS NULL) <> (installation_id IS NULL)),
  UNIQUE NULLS NOT DISTINCT (share_link_namespace_id, share_link_id, installation_namespace_id, installation_id)
);

-- A file attached to an ownable resource, readable by whoever reads the resource.
CREATE TABLE connetto_file_attachments (
  -- Namespace of the organization owning the resource.
  organization_namespace_id UUID NOT NULL,
  -- Organization owning the resource, within its namespace.
  organization_id UUID NOT NULL,
  -- Namespace of the resource the file is attached to.
  resource_namespace_id UUID NOT NULL,
  -- Resource the file is attached to, within its namespace.
  resource_id UUID NOT NULL,
  -- Constant `ownable`, holding attachments to ownable resources.
  resource_kind authz.resource_kind NOT NULL GENERATED ALWAYS AS ('ownable'::authz.resource_kind) STORED,
  -- 32-byte content identity of the attached file.
  file_id BYTEA NOT NULL CHECK (octet_length(file_id) = 32),
  -- User who attached the file, `NULL` when a share link or an installation attached it.
  attached_by_user_id UUID,
  -- Key of the share link or installation that attached the file.
  attached_by_key UUID,
  PRIMARY KEY (resource_namespace_id, resource_id, file_id),
  FOREIGN KEY (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE
);
-- Supports finding the resources a file is attached to.
CREATE INDEX connetto_file_attachments_file_id ON connetto_file_attachments (file_id);

ALTER TABLE connetto_file_manifests OWNER TO connetto_layer_owner;
ALTER TABLE connetto_file_manifest_chunks OWNER TO connetto_layer_owner;
ALTER TABLE connetto_file_chunks OWNER TO connetto_layer_owner;
ALTER TABLE connetto_file_traffic_days OWNER TO connetto_layer_owner;
ALTER TABLE connetto_file_principal_keys OWNER TO connetto_layer_owner;
ALTER TABLE connetto_file_attachments OWNER TO connetto_layer_owner;
ALTER TABLE connetto_file_manifests ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_manifests FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_manifest_chunks ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_manifest_chunks FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_chunks ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_chunks FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_traffic_days ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_traffic_days FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_principal_keys ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_principal_keys FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_attachments ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_attachments FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE connetto_file_manifests, connetto_file_manifest_chunks, connetto_file_chunks, connetto_file_traffic_days,
  connetto_file_principal_keys, connetto_file_attachments
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
REVOKE ALL ON SEQUENCE connetto_file_manifests_id_seq
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;

-- The file service declares, commits, reconciles and reclaims uploads and meters traffic.
GRANT SELECT, INSERT (file_id, total_len, accepted_len, uploader_user_id, uploader_share_link_namespace_id, uploader_share_link_id,
    uploader_installation_namespace_id, uploader_installation_id, uploader_key),
  UPDATE (accepted_len, committed, lost, carried_by_user_id), DELETE
  ON connetto_file_manifests TO connetto_file_service;
GRANT SELECT, INSERT (manifest_id, position, chunk_hash, chunk_len), UPDATE (stored), DELETE
  ON connetto_file_manifest_chunks TO connetto_file_service;
GRANT SELECT, INSERT (id, state), UPDATE (state), DELETE ON connetto_file_chunks TO connetto_file_service;
GRANT SELECT, INSERT (id, served_len, accepted_len), UPDATE (served_len, accepted_len) ON connetto_file_traffic_days TO connetto_file_service;
CREATE POLICY connetto_file_manifests_file_service ON connetto_file_manifests TO connetto_file_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_file_manifest_chunks_file_service ON connetto_file_manifest_chunks TO connetto_file_service
  USING (true) WITH CHECK (true);
CREATE POLICY connetto_file_chunks_file_service ON connetto_file_chunks TO connetto_file_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_file_traffic_days_file_service ON connetto_file_traffic_days TO connetto_file_service USING (true) WITH CHECK (true);

-- A share link or an installation takes and reads its own key, and the file service resolves every key.
-- An installation reaches its key only when its app list allows reading and inserting this table.
GRANT SELECT ON connetto_file_principal_keys TO anon, authenticated, bot_installation, delegated, connetto_file_service;
GRANT INSERT (share_link_namespace_id, share_link_id) ON connetto_file_principal_keys TO anon, authenticated;
GRANT INSERT (installation_namespace_id, installation_id) ON connetto_file_principal_keys TO bot_installation, delegated;
CREATE POLICY connetto_file_principal_keys_select ON connetto_file_principal_keys FOR SELECT TO anon, authenticated
  USING ((share_link_namespace_id, share_link_id) IN (SELECT * FROM authz.link_ids()));
CREATE POLICY connetto_file_principal_keys_insert ON connetto_file_principal_keys FOR INSERT TO anon, authenticated
  WITH CHECK ((share_link_namespace_id, share_link_id) IN (SELECT * FROM authz.link_ids()));
CREATE POLICY connetto_file_principal_keys_select_acting ON connetto_file_principal_keys FOR SELECT TO bot_installation, delegated
  USING ((installation_namespace_id, installation_id) IN (SELECT authz.acting_installation_namespace_id(), authz.acting_installation_id()));
CREATE POLICY connetto_file_principal_keys_insert_acting ON connetto_file_principal_keys FOR INSERT TO bot_installation, delegated
  WITH CHECK ((installation_namespace_id, installation_id)
    IN (SELECT authz.acting_installation_namespace_id(), authz.acting_installation_id()));
CREATE POLICY connetto_file_principal_keys_file_service ON connetto_file_principal_keys FOR SELECT TO connetto_file_service USING (true);

-- Callers attach files under their own identity or key to ownable resources they write and read the attachments of resources they read.
GRANT SELECT, INSERT (organization_namespace_id, organization_id, resource_namespace_id, resource_id, file_id, attached_by_user_id,
    attached_by_key), DELETE
  ON connetto_file_attachments TO anon, authenticated, bot_installation, delegated;
CREATE POLICY connetto_file_attachments_select ON connetto_file_attachments FOR SELECT TO anon, authenticated, bot_installation, delegated
  USING ((resource_namespace_id, resource_id) IN (SELECT resource.namespace_id, resource.id FROM resources resource));
CREATE POLICY connetto_file_attachments_insert ON connetto_file_attachments FOR INSERT TO anon, authenticated, bot_installation, delegated
  WITH CHECK (((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR (resource_namespace_id, resource_id) IN (SELECT * FROM authz.residual_read_resources('writer', true)))
    AND attached_by_user_id IS NOT DISTINCT FROM (SELECT authz.user_id())
    AND (attached_by_key IS NULL OR attached_by_key IN (SELECT principal_key.id FROM connetto_file_principal_keys principal_key)));
CREATE POLICY connetto_file_attachments_delete ON connetto_file_attachments FOR DELETE TO anon, authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
    OR (resource_namespace_id, resource_id) IN (SELECT * FROM authz.residual_read_resources('writer', true)));

-- Callers read the state of their own uploads and of each upload whose uploader attached the file to a resource they read.
GRANT SELECT (id, file_id, total_len, committed, lost, created_at) ON connetto_file_manifests
  TO anon, authenticated, bot_installation, delegated;
CREATE POLICY connetto_file_manifests_select ON connetto_file_manifests FOR SELECT TO anon, authenticated
  USING ((file_id, uploader_user_id) IN (SELECT attachment.file_id, attachment.attached_by_user_id FROM connetto_file_attachments attachment)
    OR (file_id, uploader_key) IN (SELECT attachment.file_id, attachment.attached_by_key FROM connetto_file_attachments attachment)
    OR uploader_user_id = (SELECT authz.user_id())
    OR (uploader_share_link_namespace_id, uploader_share_link_id) IN (SELECT * FROM authz.link_ids()));
CREATE POLICY connetto_file_manifests_select_acting ON connetto_file_manifests FOR SELECT TO bot_installation, delegated
  USING ((file_id, uploader_user_id) IN (SELECT attachment.file_id, attachment.attached_by_user_id FROM connetto_file_attachments attachment)
    OR (file_id, uploader_key) IN (SELECT attachment.file_id, attachment.attached_by_key FROM connetto_file_attachments attachment)
    OR uploader_user_id = (SELECT authz.user_id())
    OR (uploader_installation_namespace_id, uploader_installation_id)
      IN (SELECT authz.acting_installation_namespace_id(), authz.acting_installation_id()));

-- Answers the one user who attached `target` to the resources the caller reads, `NULL` when none or several did.
CREATE FUNCTION public.connetto_file_owner(target BYTEA) RETURNS UUID
LANGUAGE sql STABLE SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$
  SELECT DISTINCT attachment.attached_by_user_id
  FROM public.connetto_file_attachments attachment
  WHERE attachment.file_id = target AND attachment.attached_by_user_id IS NOT NULL
    AND (SELECT count(DISTINCT other.attached_by_user_id) FROM public.connetto_file_attachments other WHERE other.file_id = target) = 1
$$;
ALTER FUNCTION public.connetto_file_owner(BYTEA) OWNER TO connetto_layer_owner;
REVOKE ALL ON FUNCTION public.connetto_file_owner(BYTEA)
  FROM PUBLIC, bot, authz_owner, authz_writer, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
GRANT EXECUTE ON FUNCTION public.connetto_file_owner(BYTEA) TO authenticated, delegated;
