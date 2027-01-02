-- Lifecycle of a stored chunk, `pending` until written, `stored` once durable, `deleting` once the sweep reclaims it.
CREATE TYPE connetto_chunk_state AS ENUM ('pending', 'stored', 'deleting');

CREATE TABLE connetto_file_manifests (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  file_id BYTEA NOT NULL CHECK (octet_length(file_id) = 32),
  total_len BIGINT NOT NULL,
  accepted_len BIGINT NOT NULL DEFAULT 0 CHECK (accepted_len >= 0),
  committed BOOLEAN NOT NULL DEFAULT false,
  lost BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  uploader_user_id UUID,
  uploader_share_link_namespace_id UUID,
  uploader_share_link_id UUID,
  uploader_installation_namespace_id UUID,
  uploader_installation_id UUID,
  uploader_key UUID,
  carried_by_user_id UUID,
  CHECK ((uploader_share_link_namespace_id IS NULL) = (uploader_share_link_id IS NULL)),
  CHECK ((uploader_installation_namespace_id IS NULL) = (uploader_installation_id IS NULL)),
  CHECK ((uploader_user_id IS NOT NULL AND uploader_share_link_id IS NULL AND uploader_installation_id IS NULL)
    OR (uploader_user_id IS NULL AND uploader_share_link_id IS NOT NULL AND uploader_installation_id IS NULL)
    OR (uploader_user_id IS NULL AND uploader_share_link_id IS NULL AND uploader_installation_id IS NOT NULL)),
  CHECK (accepted_len <= total_len)
);
COMMENT ON TABLE connetto_file_manifests IS 'One upload of a file by one uploader, a user, a share link or an installation.';
COMMENT ON COLUMN connetto_file_manifests.id IS 'Database-generated manifest number.';
COMMENT ON COLUMN connetto_file_manifests.file_id IS '32-byte content identity of the file.';
COMMENT ON COLUMN connetto_file_manifests.total_len IS 'Declared size of the file in bytes.';
COMMENT ON COLUMN connetto_file_manifests.accepted_len IS 'Bytes the server accepted for this upload so far.';
COMMENT ON COLUMN connetto_file_manifests.committed IS 'Whether the upload completed and its file is servable.';
COMMENT ON COLUMN connetto_file_manifests.lost IS 'Whether the store lost chunks this upload names, until a new upload restores them.';
COMMENT ON COLUMN connetto_file_manifests.created_at IS 'Declaration time, stamped by the database.';
COMMENT ON COLUMN connetto_file_manifests.uploader_user_id IS 'User who uploaded the file, exclusive with the share link and the installation.';
COMMENT ON COLUMN connetto_file_manifests.uploader_share_link_namespace_id IS 'Namespace of the share link the file was uploaded under.';
COMMENT ON COLUMN connetto_file_manifests.uploader_share_link_id IS 'Share link the file was uploaded under, within its namespace.';
COMMENT ON COLUMN connetto_file_manifests.uploader_installation_namespace_id IS 'Namespace of the installation that uploaded the file.';
COMMENT ON COLUMN connetto_file_manifests.uploader_installation_id IS 'Installation that uploaded the file, within its namespace.';
COMMENT ON COLUMN connetto_file_manifests.uploader_key IS 'Key of the share link or installation that uploaded the file, matching the key of its attachments.';
COMMENT ON COLUMN connetto_file_manifests.carried_by_user_id IS 'Another account whose device carried the upload for the uploader, `NULL` for the uploader''s own upload.';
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

CREATE TABLE connetto_file_manifest_chunks (
  manifest_id BIGINT NOT NULL REFERENCES connetto_file_manifests(id) ON DELETE CASCADE,
  position BIGINT NOT NULL CHECK (position >= 0),
  chunk_hash BYTEA NOT NULL CHECK (octet_length(chunk_hash) = 32),
  chunk_len BIGINT NOT NULL CHECK (chunk_len > 0),
  stored BOOLEAN NOT NULL DEFAULT false,
  PRIMARY KEY (manifest_id, position)
);
COMMENT ON TABLE connetto_file_manifest_chunks IS 'The ordered chunks of one upload.';
COMMENT ON COLUMN connetto_file_manifest_chunks.manifest_id IS 'Upload the chunk belongs to.';
COMMENT ON COLUMN connetto_file_manifest_chunks.position IS 'Zero-based position of the chunk in the file.';
COMMENT ON COLUMN connetto_file_manifest_chunks.chunk_hash IS '32-byte content hash of the chunk.';
COMMENT ON COLUMN connetto_file_manifest_chunks.chunk_len IS 'Size of the chunk in bytes.';
COMMENT ON COLUMN connetto_file_manifest_chunks.stored IS 'Whether this upload''s copy of the chunk reached the store.';
-- Supports the sweep's search for chunks no upload names.
CREATE INDEX connetto_file_manifest_chunks_chunk_hash ON connetto_file_manifest_chunks (chunk_hash);

CREATE TABLE connetto_file_chunks (
  id BYTEA PRIMARY KEY CHECK (octet_length(id) = 32),
  state connetto_chunk_state NOT NULL
);
COMMENT ON TABLE connetto_file_chunks IS 'Every chunk the store holds or is about to hold or reclaim, keyed by its content hash.';
COMMENT ON COLUMN connetto_file_chunks.id IS '32-byte content hash of the chunk.';
COMMENT ON COLUMN connetto_file_chunks.state IS 'Lifecycle of the chunk in the store.';
-- Supports resuming reclamations at startup.
CREATE INDEX connetto_file_chunks_deleting ON connetto_file_chunks (id) WHERE state = 'deleting'::connetto_chunk_state;

CREATE TABLE connetto_file_traffic_days (
  id DATE PRIMARY KEY,
  served_len BIGINT NOT NULL DEFAULT 0 CHECK (served_len >= 0),
  accepted_len BIGINT NOT NULL DEFAULT 0 CHECK (accepted_len >= 0)
);
COMMENT ON TABLE connetto_file_traffic_days IS 'Bytes the deployment served and accepted on each UTC day.';
COMMENT ON COLUMN connetto_file_traffic_days.id IS 'UTC day the totals cover.';
COMMENT ON COLUMN connetto_file_traffic_days.served_len IS 'Bytes served that day.';
COMMENT ON COLUMN connetto_file_traffic_days.accepted_len IS 'Bytes accepted that day.';

CREATE TABLE connetto_file_principal_keys (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  share_link_namespace_id UUID,
  share_link_id UUID,
  installation_namespace_id UUID,
  installation_id UUID,
  CHECK ((share_link_namespace_id IS NULL) = (share_link_id IS NULL)),
  CHECK ((installation_namespace_id IS NULL) = (installation_id IS NULL)),
  CHECK ((share_link_id IS NULL) <> (installation_id IS NULL)),
  UNIQUE NULLS NOT DISTINCT (share_link_namespace_id, share_link_id, installation_namespace_id, installation_id)
);
COMMENT ON TABLE connetto_file_principal_keys IS 'An opaque key standing for one share link or one installation in the attachments it makes, readable by its principal and the file service.';
COMMENT ON COLUMN connetto_file_principal_keys.id IS 'Key the server generates with the share link or installation.';
COMMENT ON COLUMN connetto_file_principal_keys.share_link_namespace_id IS 'Namespace of the share link the key stands for.';
COMMENT ON COLUMN connetto_file_principal_keys.share_link_id IS 'Share link the key stands for, within its namespace.';
COMMENT ON COLUMN connetto_file_principal_keys.installation_namespace_id IS 'Namespace of the installation the key stands for.';
COMMENT ON COLUMN connetto_file_principal_keys.installation_id IS 'Installation the key stands for, within its namespace.';

CREATE TABLE connetto_file_attachments (
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  resource_namespace_id UUID NOT NULL,
  resource_id UUID NOT NULL,
  resource_kind authz.resource_kind NOT NULL GENERATED ALWAYS AS ('ownable'::authz.resource_kind) STORED,
  file_id BYTEA NOT NULL CHECK (octet_length(file_id) = 32),
  attached_by_user_id UUID,
  attached_by_key UUID,
  PRIMARY KEY (resource_namespace_id, resource_id, file_id),
  FOREIGN KEY (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE
);
COMMENT ON TABLE connetto_file_attachments IS 'A file attached to an ownable resource, readable by whoever reads the resource.';
COMMENT ON COLUMN connetto_file_attachments.organization_namespace_id IS 'Namespace of the organization owning the resource.';
COMMENT ON COLUMN connetto_file_attachments.organization_id IS 'Organization owning the resource, within its namespace.';
COMMENT ON COLUMN connetto_file_attachments.resource_namespace_id IS 'Namespace of the resource the file is attached to.';
COMMENT ON COLUMN connetto_file_attachments.resource_id IS 'Resource the file is attached to, within its namespace.';
COMMENT ON COLUMN connetto_file_attachments.resource_kind IS 'Constant `ownable`, holding attachments to ownable resources.';
COMMENT ON COLUMN connetto_file_attachments.file_id IS '32-byte content identity of the attached file.';
COMMENT ON COLUMN connetto_file_attachments.attached_by_user_id IS 'User who attached the file, `NULL` when a share link or an installation attached it.';
COMMENT ON COLUMN connetto_file_attachments.attached_by_key IS 'Key of the share link or installation that attached the file.';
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
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
REVOKE ALL ON SEQUENCE connetto_file_manifests_id_seq
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, identity_writer, app_registrar,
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

-- The server gives every share link and installation its key. A share link or an installation reads its own key, and the file
-- service resolves every key. An installation reads its key only when its app list allows reading this table.
GRANT SELECT ON connetto_file_principal_keys TO anon, authenticated, bot_installation, delegated, connetto_file_service;
CREATE POLICY connetto_file_principal_keys_select ON connetto_file_principal_keys FOR SELECT TO anon, authenticated
  USING ((share_link_namespace_id, share_link_id) IN (SELECT * FROM authz.link_ids()));
CREATE POLICY connetto_file_principal_keys_select_acting ON connetto_file_principal_keys FOR SELECT TO bot_installation, delegated
  USING ((installation_namespace_id, installation_id) IN (SELECT authz.acting_installation_namespace_id(), authz.acting_installation_id()));
CREATE POLICY connetto_file_principal_keys_file_service ON connetto_file_principal_keys FOR SELECT TO connetto_file_service USING (true);
CREATE POLICY connetto_file_principal_keys_owner_select ON connetto_file_principal_keys FOR SELECT TO connetto_layer_owner USING (true);
CREATE POLICY connetto_file_principal_keys_owner_insert ON connetto_file_principal_keys FOR INSERT TO connetto_layer_owner WITH CHECK (true);

-- Creates the key of a share link. A link created again under the id of a deleted one keeps that key.
CREATE FUNCTION public.connetto_share_links_create_key() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  INSERT INTO public.connetto_file_principal_keys (share_link_namespace_id, share_link_id)
    SELECT NEW.namespace_id, NEW.id WHERE NOT EXISTS (SELECT FROM public.connetto_file_principal_keys AS held
      WHERE held.share_link_namespace_id = NEW.namespace_id AND held.share_link_id = NEW.id);
  RETURN NULL;
END
$$;
-- Creates the key of an installation. An installation created again under the id of a deleted one keeps that key.
CREATE FUNCTION public.connetto_app_installations_create_key() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  INSERT INTO public.connetto_file_principal_keys (installation_namespace_id, installation_id)
    SELECT NEW.namespace_id, NEW.id WHERE NOT EXISTS (SELECT FROM public.connetto_file_principal_keys AS held
      WHERE held.installation_namespace_id = NEW.namespace_id AND held.installation_id = NEW.id);
  RETURN NULL;
END
$$;
ALTER FUNCTION public.connetto_share_links_create_key() OWNER TO connetto_layer_owner;
ALTER FUNCTION public.connetto_app_installations_create_key() OWNER TO connetto_layer_owner;
REVOKE ALL ON FUNCTION public.connetto_share_links_create_key(), public.connetto_app_installations_create_key()
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
-- After a share link is created, gives it a key.
CREATE TRIGGER connetto_share_links_create_key AFTER INSERT ON share_links
  FOR EACH ROW EXECUTE FUNCTION public.connetto_share_links_create_key();
-- After a share link takes another id, gives it a key.
CREATE TRIGGER connetto_share_links_key_changed AFTER UPDATE ON share_links
  FOR EACH ROW WHEN (OLD.namespace_id IS DISTINCT FROM NEW.namespace_id OR OLD.id IS DISTINCT FROM NEW.id)
  EXECUTE FUNCTION public.connetto_share_links_create_key();
-- After an installation is created, gives it a key.
CREATE TRIGGER connetto_app_installations_create_key AFTER INSERT ON app_installations
  FOR EACH ROW EXECUTE FUNCTION public.connetto_app_installations_create_key();
-- After an installation takes another id, gives it a key.
CREATE TRIGGER connetto_app_installations_key_changed AFTER UPDATE ON app_installations
  FOR EACH ROW WHEN (OLD.namespace_id IS DISTINCT FROM NEW.namespace_id OR OLD.id IS DISTINCT FROM NEW.id)
  EXECUTE FUNCTION public.connetto_app_installations_create_key();
-- Share links and installations older than this layer take their keys here.
INSERT INTO connetto_file_principal_keys (share_link_namespace_id, share_link_id) SELECT namespace_id, id FROM share_links;
INSERT INTO connetto_file_principal_keys (installation_namespace_id, installation_id) SELECT namespace_id, id FROM app_installations;

-- Callers attach files under their own identity or key to ownable resources they write and read the attachments of resources they read.
GRANT SELECT, INSERT (organization_namespace_id, organization_id, resource_namespace_id, resource_id, file_id, attached_by_user_id,
    attached_by_key), DELETE
  ON connetto_file_attachments TO anon, authenticated, bot_installation, delegated;
CREATE POLICY connetto_file_attachments_select ON connetto_file_attachments FOR SELECT TO anon, authenticated, bot_installation, delegated
  USING ((resource_namespace_id, resource_id) IN (SELECT resource.namespace_id, resource.id FROM resources resource));
CREATE POLICY connetto_file_attachments_insert ON connetto_file_attachments FOR INSERT TO anon, authenticated, bot_installation, delegated
  WITH CHECK (((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = connetto_file_attachments.resource_namespace_id AND reached.id = connetto_file_attachments.resource_id))
    AND attached_by_user_id IS NOT DISTINCT FROM (SELECT authz.user_id())
    AND (attached_by_key IS NULL OR attached_by_key IN (SELECT principal_key.id FROM connetto_file_principal_keys principal_key)));
CREATE POLICY connetto_file_attachments_delete ON connetto_file_attachments FOR DELETE TO anon, authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
    OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
      WHERE reached.namespace_id = connetto_file_attachments.resource_namespace_id AND reached.id = connetto_file_attachments.resource_id));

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
  FROM PUBLIC, bot, authz_owner, authz_writer, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
GRANT EXECUTE ON FUNCTION public.connetto_file_owner(BYTEA) TO authenticated, delegated;
