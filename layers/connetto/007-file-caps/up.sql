CREATE POLICY connetto_file_manifests_platform_user_block ON connetto_file_manifests AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_file_manifests_bot_read ON connetto_file_manifests AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_manifests', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_manifests_bot_insert ON connetto_file_manifests AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_file_manifests', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_manifests', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_manifests_bot_update ON connetto_file_manifests AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_manifests', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_manifests', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_file_manifests', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_manifests', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_manifests_bot_delete ON connetto_file_manifests AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_manifests', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_manifests', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_manifests_bot_block ON connetto_file_manifests AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_file_manifests_delegated_consent ON connetto_file_manifests AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_file_manifest_chunks_platform_user_block ON connetto_file_manifest_chunks AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_file_manifest_chunks_bot_read ON connetto_file_manifest_chunks AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_manifest_chunks', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_manifest_chunks_bot_insert ON connetto_file_manifest_chunks AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_file_manifest_chunks', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_manifest_chunks', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_manifest_chunks_bot_update ON connetto_file_manifest_chunks AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_manifest_chunks', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_manifest_chunks', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_file_manifest_chunks', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_manifest_chunks', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_manifest_chunks_bot_delete ON connetto_file_manifest_chunks AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_manifest_chunks', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_manifest_chunks', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_manifest_chunks_bot_block ON connetto_file_manifest_chunks AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_file_manifest_chunks_delegated_consent ON connetto_file_manifest_chunks AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_file_chunks_platform_user_block ON connetto_file_chunks AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_file_chunks_bot_read ON connetto_file_chunks AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_chunks', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_chunks_bot_insert ON connetto_file_chunks AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_file_chunks', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_chunks', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_chunks_bot_update ON connetto_file_chunks AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_chunks', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_chunks', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_file_chunks', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_chunks', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_chunks_bot_delete ON connetto_file_chunks AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_chunks', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_chunks', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_chunks_bot_block ON connetto_file_chunks AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_file_chunks_delegated_consent ON connetto_file_chunks AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_file_traffic_days_platform_user_block ON connetto_file_traffic_days AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_file_traffic_days_bot_read ON connetto_file_traffic_days AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_traffic_days', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_traffic_days_bot_insert ON connetto_file_traffic_days AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_file_traffic_days', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_traffic_days', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_traffic_days_bot_update ON connetto_file_traffic_days AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_traffic_days', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_traffic_days', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_file_traffic_days', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_traffic_days', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_traffic_days_bot_delete ON connetto_file_traffic_days AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_traffic_days', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_traffic_days', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_traffic_days_bot_block ON connetto_file_traffic_days AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_file_traffic_days_delegated_consent ON connetto_file_traffic_days AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_file_principal_keys_platform_user_block ON connetto_file_principal_keys AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_file_principal_keys_bot_read ON connetto_file_principal_keys AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_principal_keys', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_principal_keys_bot_insert ON connetto_file_principal_keys AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_file_principal_keys', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_principal_keys', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_principal_keys_bot_update ON connetto_file_principal_keys AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_principal_keys', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_principal_keys', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_file_principal_keys', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_principal_keys', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_principal_keys_bot_delete ON connetto_file_principal_keys AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_principal_keys', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_principal_keys', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_principal_keys_bot_block ON connetto_file_principal_keys AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_file_principal_keys_delegated_consent ON connetto_file_principal_keys AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_file_attachments_platform_user_block ON connetto_file_attachments AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_file_attachments_bot_read ON connetto_file_attachments AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_attachments', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_attachments_bot_insert ON connetto_file_attachments AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_file_attachments', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_attachments', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_attachments_bot_update ON connetto_file_attachments AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_attachments', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_attachments', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_file_attachments', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_attachments', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_attachments_bot_delete ON connetto_file_attachments AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_attachments', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_attachments', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_attachments_bot_block ON connetto_file_attachments AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_file_attachments_delegated_consent ON connetto_file_attachments AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));
