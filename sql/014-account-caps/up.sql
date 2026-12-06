CREATE POLICY login_sessions_platform_user_block ON login_sessions AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY login_sessions_bot_read ON login_sessions AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('login_sessions', 'read'::authz.list_verb)));

CREATE POLICY login_sessions_bot_insert ON login_sessions AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('login_sessions', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('login_sessions', 'read'::authz.list_verb)));

CREATE POLICY login_sessions_bot_update ON login_sessions AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('login_sessions', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('login_sessions', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('login_sessions', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('login_sessions', 'read'::authz.list_verb)));

CREATE POLICY login_sessions_bot_delete ON login_sessions AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('login_sessions', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('login_sessions', 'read'::authz.list_verb)));

CREATE POLICY login_sessions_bot_block ON login_sessions AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY login_sessions_delegated_consent ON login_sessions AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY login_provider_tokens_platform_user_block ON login_provider_tokens AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY login_provider_tokens_bot_read ON login_provider_tokens AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('login_provider_tokens', 'read'::authz.list_verb)));

CREATE POLICY login_provider_tokens_bot_insert ON login_provider_tokens AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('login_provider_tokens', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('login_provider_tokens', 'read'::authz.list_verb)));

CREATE POLICY login_provider_tokens_bot_update ON login_provider_tokens AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('login_provider_tokens', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('login_provider_tokens', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('login_provider_tokens', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('login_provider_tokens', 'read'::authz.list_verb)));

CREATE POLICY login_provider_tokens_bot_delete ON login_provider_tokens AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('login_provider_tokens', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('login_provider_tokens', 'read'::authz.list_verb)));

CREATE POLICY login_provider_tokens_bot_block ON login_provider_tokens AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY login_provider_tokens_delegated_consent ON login_provider_tokens AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY device_enrolments_platform_user_block ON device_enrolments AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY device_enrolments_bot_read ON device_enrolments AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_enrolments', 'read'::authz.list_verb)));

CREATE POLICY device_enrolments_bot_insert ON device_enrolments AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('device_enrolments', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('device_enrolments', 'read'::authz.list_verb)));

CREATE POLICY device_enrolments_bot_update ON device_enrolments AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_enrolments', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('device_enrolments', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('device_enrolments', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('device_enrolments', 'read'::authz.list_verb)));

CREATE POLICY device_enrolments_bot_delete ON device_enrolments AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_enrolments', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('device_enrolments', 'read'::authz.list_verb)));

CREATE POLICY device_enrolments_bot_block ON device_enrolments AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY device_enrolments_delegated_consent ON device_enrolments AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY device_certificates_platform_user_block ON device_certificates AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY device_certificates_bot_read ON device_certificates AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_certificates', 'read'::authz.list_verb)));

CREATE POLICY device_certificates_bot_insert ON device_certificates AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('device_certificates', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('device_certificates', 'read'::authz.list_verb)));

CREATE POLICY device_certificates_bot_update ON device_certificates AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_certificates', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('device_certificates', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('device_certificates', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('device_certificates', 'read'::authz.list_verb)));

CREATE POLICY device_certificates_bot_delete ON device_certificates AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_certificates', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('device_certificates', 'read'::authz.list_verb)));

CREATE POLICY device_certificates_bot_block ON device_certificates AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY device_certificates_delegated_consent ON device_certificates AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY device_certificate_numbers_platform_user_block ON device_certificate_numbers AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY device_certificate_numbers_bot_read ON device_certificate_numbers AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_certificate_numbers', 'read'::authz.list_verb)));

CREATE POLICY device_certificate_numbers_bot_insert ON device_certificate_numbers AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('device_certificate_numbers', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('device_certificate_numbers', 'read'::authz.list_verb)));

CREATE POLICY device_certificate_numbers_bot_update ON device_certificate_numbers AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_certificate_numbers', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('device_certificate_numbers', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('device_certificate_numbers', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('device_certificate_numbers', 'read'::authz.list_verb)));

CREATE POLICY device_certificate_numbers_bot_delete ON device_certificate_numbers AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_certificate_numbers', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('device_certificate_numbers', 'read'::authz.list_verb)));

CREATE POLICY device_certificate_numbers_bot_block ON device_certificate_numbers AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY device_certificate_numbers_delegated_consent ON device_certificate_numbers AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY revoked_device_certificates_platform_user_block ON revoked_device_certificates AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY revoked_device_certificates_bot_read ON revoked_device_certificates AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('revoked_device_certificates', 'read'::authz.list_verb)));

CREATE POLICY revoked_device_certificates_bot_insert ON revoked_device_certificates AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('revoked_device_certificates', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('revoked_device_certificates', 'read'::authz.list_verb)));

CREATE POLICY revoked_device_certificates_bot_update ON revoked_device_certificates AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('revoked_device_certificates', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('revoked_device_certificates', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('revoked_device_certificates', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('revoked_device_certificates', 'read'::authz.list_verb)));

CREATE POLICY revoked_device_certificates_bot_delete ON revoked_device_certificates AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('revoked_device_certificates', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('revoked_device_certificates', 'read'::authz.list_verb)));

CREATE POLICY revoked_device_certificates_bot_block ON revoked_device_certificates AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY revoked_device_certificates_delegated_consent ON revoked_device_certificates AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY account_events_platform_user_block ON account_events AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY account_events_bot_read ON account_events AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('account_events', 'read'::authz.list_verb)));

CREATE POLICY account_events_bot_insert ON account_events AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('account_events', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('account_events', 'read'::authz.list_verb)));

CREATE POLICY account_events_bot_update ON account_events AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('account_events', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('account_events', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('account_events', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('account_events', 'read'::authz.list_verb)));

CREATE POLICY account_events_bot_delete ON account_events AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('account_events', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('account_events', 'read'::authz.list_verb)));

CREATE POLICY account_events_bot_block ON account_events AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY account_events_delegated_consent ON account_events AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY platform_user_blocks_bot_read ON platform_user_blocks AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('platform_user_blocks', 'read'::authz.list_verb)) OR id = (SELECT authz.caller_id()));

CREATE POLICY platform_user_blocks_bot_insert ON platform_user_blocks AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('platform_user_blocks', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('platform_user_blocks', 'read'::authz.list_verb)));

CREATE POLICY platform_user_blocks_bot_update ON platform_user_blocks AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('platform_user_blocks', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('platform_user_blocks', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('platform_user_blocks', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('platform_user_blocks', 'read'::authz.list_verb)));

CREATE POLICY platform_user_blocks_bot_delete ON platform_user_blocks AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('platform_user_blocks', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('platform_user_blocks', 'read'::authz.list_verb)));

CREATE POLICY platform_user_blocks_bot_block_insert ON platform_user_blocks AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY platform_user_blocks_delegated_consent_insert ON platform_user_blocks AS RESTRICTIVE FOR INSERT TO delegated
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY platform_user_blocks_bot_block_update ON platform_user_blocks AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY platform_user_blocks_delegated_consent_update ON platform_user_blocks AS RESTRICTIVE FOR UPDATE TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY platform_user_blocks_bot_block_delete ON platform_user_blocks AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()));

CREATE POLICY platform_user_blocks_delegated_consent_delete ON platform_user_blocks AS RESTRICTIVE FOR DELETE TO delegated
  USING ((SELECT authz.has_live_consent()));

CREATE POLICY device_enrolment_scopes_platform_user_block ON device_enrolment_scopes AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));
CREATE POLICY device_enrolment_scopes_bot_read ON device_enrolment_scopes AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_enrolment_scopes','read'::authz.list_verb)));
CREATE POLICY device_enrolment_scopes_bot_insert ON device_enrolment_scopes AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('device_enrolment_scopes','insert'::authz.list_verb)) AND (SELECT authz.list_allows('device_enrolment_scopes','read'::authz.list_verb)));
CREATE POLICY device_enrolment_scopes_bot_update ON device_enrolment_scopes AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_enrolment_scopes','update'::authz.list_verb)) AND (SELECT authz.list_allows('device_enrolment_scopes','read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('device_enrolment_scopes','update'::authz.list_verb)) AND (SELECT authz.list_allows('device_enrolment_scopes','read'::authz.list_verb)));
CREATE POLICY device_enrolment_scopes_bot_delete ON device_enrolment_scopes AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_enrolment_scopes','delete'::authz.list_verb)) AND (SELECT authz.list_allows('device_enrolment_scopes','read'::authz.list_verb)));
CREATE POLICY device_enrolment_scopes_bot_block ON device_enrolment_scopes AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));
CREATE POLICY device_enrolment_scopes_delegated_consent ON device_enrolment_scopes AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));
