CREATE POLICY namespaces_platform_user_block ON namespaces AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY grantees_platform_user_block ON grantees AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY users_platform_user_block ON users AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY platform_operators_platform_user_block ON platform_operators AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY organizations_platform_user_block ON organizations AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY invitations_platform_user_block ON invitations AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY memberships_platform_user_block ON memberships AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY teams_platform_user_block ON teams AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY team_members_platform_user_block ON team_members AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY resources_platform_user_block ON resources AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY savepoints_platform_user_block ON savepoints AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY proposals_platform_user_block ON proposals AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY revisions_platform_user_block ON revisions AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY submission_decisions_platform_user_block ON submission_decisions AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY grants_platform_user_block ON grants AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY user_grants_platform_user_block ON user_grants AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY share_links_platform_user_block ON share_links AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY user_blocks_platform_user_block ON user_blocks AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY apps_platform_user_block ON apps AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY app_wake_endpoints_platform_user_block ON app_wake_endpoints AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY app_registration_codes_platform_user_block ON app_registration_codes AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY app_list_versions_platform_user_block ON app_list_versions AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY app_list_entries_platform_user_block ON app_list_entries AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY app_installations_platform_user_block ON app_installations AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY installation_permissions_platform_user_block ON installation_permissions AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY installation_blocks_platform_user_block ON installation_blocks AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY installation_optional_tables_platform_user_block ON installation_optional_tables AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY agent_consents_platform_user_block_select ON agent_consents AS RESTRICTIVE FOR SELECT TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()) OR user_id = (SELECT authz.caller_id()));

CREATE POLICY agent_consents_platform_user_block_insert ON agent_consents AS RESTRICTIVE FOR INSERT TO authenticated, delegated
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY agent_consents_platform_user_block_update ON agent_consents AS RESTRICTIVE FOR UPDATE TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY agent_consents_platform_user_block_delete ON agent_consents AS RESTRICTIVE FOR DELETE TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()) OR user_id = (SELECT authz.caller_id()));

CREATE POLICY app_blocks_platform_user_block ON app_blocks AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY audit_events_platform_user_block ON audit_events AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY platform_audit_events_platform_user_block ON platform_audit_events AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY platform_user_blocks_platform_user_block_select ON platform_user_blocks AS RESTRICTIVE FOR SELECT TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()) OR id = (SELECT authz.caller_id()));

CREATE POLICY platform_user_blocks_platform_user_block_insert ON platform_user_blocks AS RESTRICTIVE FOR INSERT TO authenticated, delegated
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY platform_user_blocks_platform_user_block_update ON platform_user_blocks AS RESTRICTIVE FOR UPDATE TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY platform_user_blocks_platform_user_block_delete ON platform_user_blocks AS RESTRICTIVE FOR DELETE TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()));

CREATE POLICY resources_mover_platform_user_block ON resources AS RESTRICTIVE FOR ALL TO authz_mover
  USING ((SELECT authz.caller_kind()) NOT IN ('authenticated','delegated') OR (SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.caller_kind()) NOT IN ('authenticated','delegated') OR (SELECT authz.user_unblocked()));
GRANT EXECUTE ON FUNCTION authz.user_unblocked() TO authz_mover;
