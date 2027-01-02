CREATE POLICY connetto_epoch_platform_user_block ON connetto_epoch AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_epoch_bot_read ON connetto_epoch AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_epoch', 'read'::authz.list_verb)));

CREATE POLICY connetto_epoch_bot_insert ON connetto_epoch AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_epoch', 'insert'::authz.list_verb)));

CREATE POLICY connetto_epoch_bot_update ON connetto_epoch AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_epoch', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_epoch', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_epoch', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_epoch', 'read'::authz.list_verb)));

CREATE POLICY connetto_epoch_bot_delete ON connetto_epoch AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_epoch', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_epoch', 'read'::authz.list_verb)));

CREATE POLICY connetto_epoch_bot_block ON connetto_epoch AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_epoch_delegated_consent ON connetto_epoch AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_policy_changes_platform_user_block ON connetto_policy_changes AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_policy_changes_bot_read ON connetto_policy_changes AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_policy_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_policy_changes_bot_insert ON connetto_policy_changes AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_policy_changes', 'insert'::authz.list_verb)));

CREATE POLICY connetto_policy_changes_bot_update ON connetto_policy_changes AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_policy_changes', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_policy_changes', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_policy_changes', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_policy_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_policy_changes_bot_delete ON connetto_policy_changes AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_policy_changes', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_policy_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_policy_changes_bot_block ON connetto_policy_changes AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_policy_changes_delegated_consent ON connetto_policy_changes AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_writers_platform_user_block ON connetto_writers AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_writers_bot_read ON connetto_writers AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_writers', 'read'::authz.list_verb)));

CREATE POLICY connetto_writers_bot_insert ON connetto_writers AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_writers', 'insert'::authz.list_verb)));

CREATE POLICY connetto_writers_bot_update ON connetto_writers AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_writers', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_writers', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_writers', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_writers', 'read'::authz.list_verb)));

CREATE POLICY connetto_writers_bot_delete ON connetto_writers AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_writers', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_writers', 'read'::authz.list_verb)));

CREATE POLICY connetto_writers_bot_block ON connetto_writers AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_writers_delegated_consent ON connetto_writers AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_settlements_platform_user_block ON connetto_settlements AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_settlements_bot_read ON connetto_settlements AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_settlements', 'read'::authz.list_verb)));

CREATE POLICY connetto_settlements_bot_insert ON connetto_settlements AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_settlements', 'insert'::authz.list_verb)));

CREATE POLICY connetto_settlements_bot_update ON connetto_settlements AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_settlements', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_settlements', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_settlements', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_settlements', 'read'::authz.list_verb)));

CREATE POLICY connetto_settlements_bot_delete ON connetto_settlements AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_settlements', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_settlements', 'read'::authz.list_verb)));

CREATE POLICY connetto_settlements_bot_block ON connetto_settlements AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_settlements_delegated_consent ON connetto_settlements AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_session_writers_platform_user_block ON connetto_session_writers AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_session_writers_bot_read ON connetto_session_writers AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_session_writers', 'read'::authz.list_verb)));

CREATE POLICY connetto_session_writers_bot_insert ON connetto_session_writers AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_session_writers', 'insert'::authz.list_verb)));

CREATE POLICY connetto_session_writers_bot_update ON connetto_session_writers AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_session_writers', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_session_writers', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_session_writers', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_session_writers', 'read'::authz.list_verb)));

CREATE POLICY connetto_session_writers_bot_delete ON connetto_session_writers AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_session_writers', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_session_writers', 'read'::authz.list_verb)));

CREATE POLICY connetto_session_writers_bot_block ON connetto_session_writers AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_session_writers_delegated_consent ON connetto_session_writers AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_courier_notices_platform_user_block ON connetto_courier_notices AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_courier_notices_bot_read ON connetto_courier_notices AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_courier_notices', 'read'::authz.list_verb)));

CREATE POLICY connetto_courier_notices_bot_insert ON connetto_courier_notices AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_courier_notices', 'insert'::authz.list_verb)));

CREATE POLICY connetto_courier_notices_bot_update ON connetto_courier_notices AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_courier_notices', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_courier_notices', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_courier_notices', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_courier_notices', 'read'::authz.list_verb)));

CREATE POLICY connetto_courier_notices_bot_delete ON connetto_courier_notices AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_courier_notices', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_courier_notices', 'read'::authz.list_verb)));

CREATE POLICY connetto_courier_notices_bot_block ON connetto_courier_notices AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_courier_notices_delegated_consent ON connetto_courier_notices AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_sync_events_platform_user_block ON connetto_sync_events AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_sync_events_bot_read ON connetto_sync_events AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_sync_events', 'read'::authz.list_verb)));

CREATE POLICY connetto_sync_events_bot_insert ON connetto_sync_events AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_sync_events', 'insert'::authz.list_verb)));

CREATE POLICY connetto_sync_events_bot_update ON connetto_sync_events AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_sync_events', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_events', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_sync_events', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_events', 'read'::authz.list_verb)));

CREATE POLICY connetto_sync_events_bot_delete ON connetto_sync_events AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_sync_events', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_events', 'read'::authz.list_verb)));

CREATE POLICY connetto_sync_events_bot_block ON connetto_sync_events AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_sync_events_delegated_consent ON connetto_sync_events AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_sync_event_writes_platform_user_block ON connetto_sync_event_writes AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_sync_event_writes_bot_read ON connetto_sync_event_writes AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_sync_event_writes', 'read'::authz.list_verb)));

CREATE POLICY connetto_sync_event_writes_bot_insert ON connetto_sync_event_writes AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_sync_event_writes', 'insert'::authz.list_verb)));

CREATE POLICY connetto_sync_event_writes_bot_update ON connetto_sync_event_writes AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_sync_event_writes', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_event_writes', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_sync_event_writes', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_event_writes', 'read'::authz.list_verb)));

CREATE POLICY connetto_sync_event_writes_bot_delete ON connetto_sync_event_writes AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_sync_event_writes', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_event_writes', 'read'::authz.list_verb)));

CREATE POLICY connetto_sync_event_writes_bot_block ON connetto_sync_event_writes AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_sync_event_writes_delegated_consent ON connetto_sync_event_writes AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_sync_event_downloads_platform_user_block ON connetto_sync_event_downloads AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_sync_event_downloads_bot_read ON connetto_sync_event_downloads AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_sync_event_downloads', 'read'::authz.list_verb)));

CREATE POLICY connetto_sync_event_downloads_bot_insert ON connetto_sync_event_downloads AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_sync_event_downloads', 'insert'::authz.list_verb)));

CREATE POLICY connetto_sync_event_downloads_bot_update ON connetto_sync_event_downloads AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_sync_event_downloads', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_event_downloads', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_sync_event_downloads', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_event_downloads', 'read'::authz.list_verb)));

CREATE POLICY connetto_sync_event_downloads_bot_delete ON connetto_sync_event_downloads AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_sync_event_downloads', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_event_downloads', 'read'::authz.list_verb)));

CREATE POLICY connetto_sync_event_downloads_bot_block ON connetto_sync_event_downloads AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_sync_event_downloads_delegated_consent ON connetto_sync_event_downloads AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_durable_retirements_platform_user_block ON connetto_durable_retirements AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_durable_retirements_bot_read ON connetto_durable_retirements AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_retirements', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_retirements_bot_insert ON connetto_durable_retirements AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_retirements', 'insert'::authz.list_verb)));

CREATE POLICY connetto_durable_retirements_bot_update ON connetto_durable_retirements AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_retirements', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_retirements', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_retirements', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_retirements', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_retirements_bot_delete ON connetto_durable_retirements AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_retirements', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_retirements', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_retirements_bot_block ON connetto_durable_retirements AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_durable_retirements_delegated_consent ON connetto_durable_retirements AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_oplog_entries_platform_user_block ON connetto_oplog_entries AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_oplog_entries_bot_read ON connetto_oplog_entries AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_entries', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_entries_bot_insert ON connetto_oplog_entries AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_entries', 'insert'::authz.list_verb)));

CREATE POLICY connetto_oplog_entries_bot_update ON connetto_oplog_entries AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_entries', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_entries', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_entries', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_entries', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_entries_bot_delete ON connetto_oplog_entries AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_entries', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_entries', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_entries_bot_block ON connetto_oplog_entries AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_oplog_entries_delegated_consent ON connetto_oplog_entries AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_oplog_commits_platform_user_block ON connetto_oplog_commits AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_oplog_commits_bot_read ON connetto_oplog_commits AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_commits', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_commits_bot_insert ON connetto_oplog_commits AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_commits', 'insert'::authz.list_verb)));

CREATE POLICY connetto_oplog_commits_bot_update ON connetto_oplog_commits AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_commits', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_commits', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_commits', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_commits', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_commits_bot_delete ON connetto_oplog_commits AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_commits', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_commits', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_commits_bot_block ON connetto_oplog_commits AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_oplog_commits_delegated_consent ON connetto_oplog_commits AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_oplog_xids_platform_user_block ON connetto_oplog_xids AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_oplog_xids_bot_read ON connetto_oplog_xids AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_xids', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_xids_bot_insert ON connetto_oplog_xids AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_xids', 'insert'::authz.list_verb)));

CREATE POLICY connetto_oplog_xids_bot_update ON connetto_oplog_xids AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_xids', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_xids', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_xids', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_xids', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_xids_bot_delete ON connetto_oplog_xids AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_xids', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_xids', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_xids_bot_block ON connetto_oplog_xids AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_oplog_xids_delegated_consent ON connetto_oplog_xids AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_oplog_refusals_platform_user_block ON connetto_oplog_refusals AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_oplog_refusals_bot_read ON connetto_oplog_refusals AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_refusals', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_refusals_bot_insert ON connetto_oplog_refusals AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_refusals', 'insert'::authz.list_verb)));

CREATE POLICY connetto_oplog_refusals_bot_update ON connetto_oplog_refusals AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_refusals', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_refusals', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_refusals', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_refusals', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_refusals_bot_delete ON connetto_oplog_refusals AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_refusals', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_refusals', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_refusals_bot_block ON connetto_oplog_refusals AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_oplog_refusals_delegated_consent ON connetto_oplog_refusals AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_oplog_rules_platform_user_block ON connetto_oplog_rules AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_oplog_rules_bot_read ON connetto_oplog_rules AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_rules', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_rules_bot_insert ON connetto_oplog_rules AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_rules', 'insert'::authz.list_verb)));

CREATE POLICY connetto_oplog_rules_bot_update ON connetto_oplog_rules AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_rules', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_rules', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_rules', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_rules', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_rules_bot_delete ON connetto_oplog_rules AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_rules', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_rules', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_rules_bot_block ON connetto_oplog_rules AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_oplog_rules_delegated_consent ON connetto_oplog_rules AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_durable_receipts_platform_user_block ON connetto_durable_receipts AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_durable_receipts_bot_read ON connetto_durable_receipts AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_receipts', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_receipts_bot_insert ON connetto_durable_receipts AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_receipts', 'insert'::authz.list_verb)));

CREATE POLICY connetto_durable_receipts_bot_update ON connetto_durable_receipts AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_receipts', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_receipts', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_receipts', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_receipts', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_receipts_bot_delete ON connetto_durable_receipts AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_receipts', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_receipts', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_receipts_bot_block ON connetto_durable_receipts AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_durable_receipts_delegated_consent ON connetto_durable_receipts AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_durable_instances_platform_user_block ON connetto_durable_instances AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_durable_instances_bot_read ON connetto_durable_instances AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_instances', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_instances_bot_insert ON connetto_durable_instances AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_instances', 'insert'::authz.list_verb)));

CREATE POLICY connetto_durable_instances_bot_update ON connetto_durable_instances AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_instances', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_instances', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_instances', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_instances', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_instances_bot_delete ON connetto_durable_instances AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_instances', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_instances', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_instances_bot_block ON connetto_durable_instances AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_durable_instances_delegated_consent ON connetto_durable_instances AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_durable_unread_changes_platform_user_block ON connetto_durable_unread_changes AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_durable_unread_changes_bot_read ON connetto_durable_unread_changes AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_unread_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_unread_changes_bot_insert ON connetto_durable_unread_changes AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_unread_changes', 'insert'::authz.list_verb)));

CREATE POLICY connetto_durable_unread_changes_bot_update ON connetto_durable_unread_changes AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_unread_changes', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_unread_changes', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_unread_changes', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_unread_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_unread_changes_bot_delete ON connetto_durable_unread_changes AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_unread_changes', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_unread_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_unread_changes_bot_block ON connetto_durable_unread_changes AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_durable_unread_changes_delegated_consent ON connetto_durable_unread_changes AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_durable_notified_changes_platform_user_block ON connetto_durable_notified_changes AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_durable_notified_changes_bot_read ON connetto_durable_notified_changes AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_notified_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_notified_changes_bot_insert ON connetto_durable_notified_changes AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_notified_changes', 'insert'::authz.list_verb)));

CREATE POLICY connetto_durable_notified_changes_bot_update ON connetto_durable_notified_changes AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_notified_changes', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_notified_changes', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_notified_changes', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_notified_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_notified_changes_bot_delete ON connetto_durable_notified_changes AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_notified_changes', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_notified_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_notified_changes_bot_block ON connetto_durable_notified_changes AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_durable_notified_changes_delegated_consent ON connetto_durable_notified_changes AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_durable_failures_platform_user_block ON connetto_durable_failures AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_durable_failures_bot_read ON connetto_durable_failures AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_failures', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_failures_bot_insert ON connetto_durable_failures AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_failures', 'insert'::authz.list_verb)));

CREATE POLICY connetto_durable_failures_bot_update ON connetto_durable_failures AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_failures', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_failures', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_failures', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_failures', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_failures_bot_delete ON connetto_durable_failures AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_failures', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_failures', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_failures_bot_block ON connetto_durable_failures AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_durable_failures_delegated_consent ON connetto_durable_failures AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));
