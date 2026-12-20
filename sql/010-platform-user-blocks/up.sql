CREATE TABLE platform_user_blocks (
  id UUID PRIMARY KEY,
  expires_at TIMESTAMPTZ,
  reason TEXT NOT NULL CHECK (reason <> '' AND length(reason) <= 255),
  session_id UUID
);
COMMENT ON TABLE platform_user_blocks IS 'Platform-wide user blocks imposed by operators or the abuse service.';
COMMENT ON COLUMN platform_user_blocks.id IS 'Identifier of the blocked user.';
COMMENT ON COLUMN platform_user_blocks.expires_at IS 'Time the block ends, or `NULL` for an indefinite block.';
COMMENT ON COLUMN platform_user_blocks.reason IS 'Why the block was imposed, a nonempty label of at most 255 characters.';
COMMENT ON COLUMN platform_user_blocks.session_id IS 'Login session the blocked behaviour happened on, or `NULL` when none.';
ALTER TABLE platform_user_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE platform_user_blocks FORCE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE platform_user_blocks
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
GRANT SELECT, INSERT, UPDATE (expires_at), DELETE ON platform_user_blocks TO authenticated;
GRANT SELECT ON platform_user_blocks TO delegated, authz_owner;
CREATE POLICY platform_user_blocks_operator_select ON platform_user_blocks FOR SELECT TO authenticated
  USING (id = (SELECT authz.caller_id()) OR (SELECT authz.is_platform_operator()));
CREATE POLICY platform_user_blocks_operator_insert ON platform_user_blocks FOR INSERT TO authenticated
  WITH CHECK ((SELECT authz.is_platform_operator()));
CREATE POLICY platform_user_blocks_operator_update ON platform_user_blocks FOR UPDATE TO authenticated
  USING ((SELECT authz.is_platform_operator())) WITH CHECK ((SELECT authz.is_platform_operator()));
CREATE POLICY platform_user_blocks_operator_delete ON platform_user_blocks FOR DELETE TO authenticated
  USING ((SELECT authz.is_platform_operator()));
CREATE POLICY platform_user_blocks_own_select ON platform_user_blocks FOR SELECT TO delegated
  USING (id = (SELECT authz.caller_id()));

-- Reports whether the acting user has no active platform block for restrictive access policies.
CREATE FUNCTION authz.user_unblocked() RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT NOT EXISTS (
    SELECT 1 FROM public.platform_user_blocks block
    WHERE block.id = (SELECT authz.user_id())
      AND (block.expires_at IS NULL OR block.expires_at > now())
  )
$$;
ALTER FUNCTION authz.user_unblocked() OWNER TO authz_owner;
REVOKE ALL ON FUNCTION authz.user_unblocked()
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
GRANT EXECUTE ON FUNCTION authz.user_unblocked() TO authenticated, bot_installation, delegated;

-- Inserting or deleting a platform user block records its row image in the platform audit log.
CREATE TRIGGER platform_user_blocks_audit AFTER INSERT OR DELETE ON platform_user_blocks
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_platform_audit_event();
-- Changing a platform user block records both row images in the platform audit log.
CREATE TRIGGER platform_user_blocks_update_audit AFTER UPDATE ON platform_user_blocks
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_platform_audit_event();
