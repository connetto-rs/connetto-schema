CREATE POLICY namespaces_bot_block ON namespaces AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY namespaces_delegated_consent ON namespaces AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY namespaces_bot_read ON namespaces AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('namespaces', 'read'::authz.list_verb)) OR id = (SELECT authz.caller_namespace()) OR reserved);

CREATE POLICY namespaces_bot_insert ON namespaces AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('namespaces', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('namespaces', 'read'::authz.list_verb)));

CREATE POLICY namespaces_bot_update ON namespaces AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('namespaces', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('namespaces', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('namespaces', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('namespaces', 'read'::authz.list_verb)));

CREATE POLICY namespaces_bot_delete ON namespaces AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('namespaces', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('namespaces', 'read'::authz.list_verb)));

CREATE POLICY grantees_bot_block ON grantees AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY grantees_delegated_consent ON grantees AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY grantees_bot_read ON grantees AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('grantees', 'read'::authz.list_verb)) OR (namespace_id, id) IN (SELECT * FROM authz.caller_grantees()));

CREATE POLICY grantees_bot_insert ON grantees AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('grantees', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('grantees', 'read'::authz.list_verb)));

CREATE POLICY grantees_bot_update ON grantees AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('grantees', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('grantees', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('grantees', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('grantees', 'read'::authz.list_verb)));

CREATE POLICY grantees_bot_delete ON grantees AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('grantees', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('grantees', 'read'::authz.list_verb)));

CREATE POLICY users_bot_block ON users AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY users_delegated_consent ON users AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY users_bot_read ON users AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('users', 'read'::authz.list_verb)) OR id = (SELECT authz.user_id()));

CREATE POLICY users_bot_insert ON users AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('users', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('users', 'read'::authz.list_verb)));

CREATE POLICY users_bot_update ON users AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('users', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('users', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('users', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('users', 'read'::authz.list_verb)));

CREATE POLICY users_bot_delete ON users AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('users', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('users', 'read'::authz.list_verb)));

CREATE POLICY platform_operators_bot_block ON platform_operators AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY platform_operators_delegated_consent ON platform_operators AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY platform_operators_bot_read ON platform_operators AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('platform_operators', 'read'::authz.list_verb)));

CREATE POLICY platform_operators_bot_insert ON platform_operators AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('platform_operators', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('platform_operators', 'read'::authz.list_verb)));

CREATE POLICY platform_operators_bot_update ON platform_operators AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('platform_operators', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('platform_operators', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('platform_operators', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('platform_operators', 'read'::authz.list_verb)));

CREATE POLICY platform_operators_bot_delete ON platform_operators AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('platform_operators', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('platform_operators', 'read'::authz.list_verb)));

CREATE POLICY organizations_bot_block ON organizations AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY organizations_delegated_consent ON organizations AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY organizations_bot_read ON organizations AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('organizations', 'read'::authz.list_verb)));

CREATE POLICY organizations_bot_insert ON organizations AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('organizations', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('organizations', 'read'::authz.list_verb)));

CREATE POLICY organizations_bot_update ON organizations AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('organizations', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('organizations', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('organizations', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('organizations', 'read'::authz.list_verb)));

CREATE POLICY organizations_bot_delete ON organizations AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('organizations', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('organizations', 'read'::authz.list_verb)));

CREATE POLICY invitations_bot_block ON invitations AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY invitations_delegated_consent ON invitations AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY invitations_bot_read ON invitations AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('invitations', 'read'::authz.list_verb)));

CREATE POLICY invitations_bot_insert ON invitations AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('invitations', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('invitations', 'read'::authz.list_verb)));

CREATE POLICY invitations_bot_update ON invitations AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('invitations', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('invitations', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('invitations', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('invitations', 'read'::authz.list_verb)));

CREATE POLICY invitations_bot_delete ON invitations AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('invitations', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('invitations', 'read'::authz.list_verb)));

CREATE POLICY memberships_bot_block ON memberships AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY memberships_delegated_consent ON memberships AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY memberships_bot_read ON memberships AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('memberships', 'read'::authz.list_verb)) OR user_id = (SELECT authz.user_id()));

CREATE POLICY memberships_bot_insert ON memberships AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('memberships', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('memberships', 'read'::authz.list_verb)));

CREATE POLICY memberships_bot_update ON memberships AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('memberships', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('memberships', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('memberships', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('memberships', 'read'::authz.list_verb)));

CREATE POLICY memberships_bot_delete ON memberships AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('memberships', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('memberships', 'read'::authz.list_verb)));

CREATE POLICY teams_bot_block ON teams AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY teams_delegated_consent ON teams AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY teams_bot_read ON teams AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('teams', 'read'::authz.list_verb))
    OR (namespace_id, id) IN (SELECT * FROM authz.caller_grantees())
    OR (namespace_id, id) IN (SELECT member.team_namespace_id, member.team_id FROM team_members member WHERE member.user_id = (SELECT authz.user_id())));

CREATE POLICY teams_bot_insert ON teams AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('teams', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('teams', 'read'::authz.list_verb)));

CREATE POLICY teams_bot_update ON teams AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('teams', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('teams', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('teams', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('teams', 'read'::authz.list_verb)));

CREATE POLICY teams_bot_delete ON teams AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('teams', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('teams', 'read'::authz.list_verb)));

CREATE POLICY team_members_bot_block ON team_members AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY team_members_delegated_consent ON team_members AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY team_members_bot_read ON team_members AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('team_members', 'read'::authz.list_verb)) OR user_id = (SELECT authz.user_id()));

CREATE POLICY team_members_bot_insert ON team_members AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('team_members', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('team_members', 'read'::authz.list_verb)));

CREATE POLICY team_members_bot_update ON team_members AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('team_members', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('team_members', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('team_members', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('team_members', 'read'::authz.list_verb)));

CREATE POLICY team_members_bot_delete ON team_members AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('team_members', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('team_members', 'read'::authz.list_verb)));

CREATE POLICY resources_bot_block ON resources AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY resources_delegated_consent ON resources AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY resources_bot_read ON resources AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('resources', 'read'::authz.list_verb)));

CREATE POLICY resources_bot_insert ON resources AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('resources', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('resources', 'read'::authz.list_verb)));

CREATE POLICY resources_bot_update ON resources AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('resources', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('resources', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('resources', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('resources', 'read'::authz.list_verb)));

CREATE POLICY resources_bot_delete ON resources AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('resources', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('resources', 'read'::authz.list_verb)));

CREATE POLICY savepoints_bot_block ON savepoints AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY savepoints_delegated_consent ON savepoints AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY savepoints_bot_read ON savepoints AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('savepoints', 'read'::authz.list_verb)));

CREATE POLICY proposals_bot_block ON proposals AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY proposals_delegated_consent ON proposals AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY proposals_bot_read ON proposals AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('proposals', 'read'::authz.list_verb)));

CREATE POLICY revisions_bot_block ON revisions AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY revisions_delegated_consent ON revisions AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY revisions_bot_read ON revisions AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('revisions', 'read'::authz.list_verb)));

CREATE POLICY submission_decisions_bot_block ON submission_decisions AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY submission_decisions_delegated_consent ON submission_decisions AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY submission_decisions_bot_read ON submission_decisions AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('submission_decisions', 'read'::authz.list_verb)));

CREATE POLICY grants_bot_block ON grants AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY grants_delegated_consent ON grants AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY grants_bot_read ON grants AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('grants', 'read'::authz.list_verb)) OR (grantee_namespace_id, grantee_id) IN (SELECT * FROM authz.caller_grantees()));

CREATE POLICY grants_bot_insert ON grants AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('grants', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('grants', 'read'::authz.list_verb)));

CREATE POLICY grants_bot_update ON grants AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('grants', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('grants', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('grants', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('grants', 'read'::authz.list_verb)));

CREATE POLICY grants_bot_delete ON grants AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('grants', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('grants', 'read'::authz.list_verb)));

CREATE POLICY user_grants_bot_block ON user_grants AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY user_grants_delegated_consent ON user_grants AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY user_grants_bot_read ON user_grants AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('user_grants', 'read'::authz.list_verb)) OR user_id = (SELECT authz.user_id()));

CREATE POLICY user_grants_bot_insert ON user_grants AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('user_grants', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('user_grants', 'read'::authz.list_verb)));

CREATE POLICY user_grants_bot_update ON user_grants AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('user_grants', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('user_grants', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('user_grants', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('user_grants', 'read'::authz.list_verb)));

CREATE POLICY user_grants_bot_delete ON user_grants AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('user_grants', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('user_grants', 'read'::authz.list_verb)));

CREATE POLICY share_links_bot_block ON share_links AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY share_links_delegated_consent ON share_links AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY share_links_bot_read ON share_links AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('share_links', 'read'::authz.list_verb)));

CREATE POLICY share_links_bot_insert ON share_links AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('share_links', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('share_links', 'read'::authz.list_verb)));

CREATE POLICY share_links_bot_update ON share_links AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('share_links', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('share_links', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('share_links', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('share_links', 'read'::authz.list_verb)));

CREATE POLICY share_links_bot_delete ON share_links AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('share_links', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('share_links', 'read'::authz.list_verb)));

CREATE POLICY user_blocks_bot_block ON user_blocks AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY user_blocks_delegated_consent ON user_blocks AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY user_blocks_bot_read ON user_blocks AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('user_blocks', 'read'::authz.list_verb)) OR user_id = (SELECT authz.user_id()));

CREATE POLICY user_blocks_bot_insert ON user_blocks AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('user_blocks', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('user_blocks', 'read'::authz.list_verb)));

CREATE POLICY user_blocks_bot_update ON user_blocks AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('user_blocks', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('user_blocks', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('user_blocks', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('user_blocks', 'read'::authz.list_verb)));

CREATE POLICY user_blocks_bot_delete ON user_blocks AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('user_blocks', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('user_blocks', 'read'::authz.list_verb)));

CREATE POLICY apps_bot_block ON apps AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY apps_delegated_consent ON apps AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY apps_bot_read ON apps AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('apps', 'read'::authz.list_verb)));

CREATE POLICY apps_bot_insert ON apps AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('apps', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('apps', 'read'::authz.list_verb)));

CREATE POLICY apps_bot_update ON apps AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('apps', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('apps', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('apps', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('apps', 'read'::authz.list_verb)));

CREATE POLICY apps_bot_delete ON apps AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('apps', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('apps', 'read'::authz.list_verb)));

CREATE POLICY app_registration_codes_bot_block ON app_registration_codes AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY app_registration_codes_delegated_consent ON app_registration_codes AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY app_registration_codes_bot_read ON app_registration_codes AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('app_registration_codes', 'read'::authz.list_verb)));

CREATE POLICY app_registration_codes_bot_insert ON app_registration_codes AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('app_registration_codes', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('app_registration_codes', 'read'::authz.list_verb)));

CREATE POLICY app_registration_codes_bot_update ON app_registration_codes AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('app_registration_codes', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('app_registration_codes', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('app_registration_codes', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('app_registration_codes', 'read'::authz.list_verb)));

CREATE POLICY app_registration_codes_bot_delete ON app_registration_codes AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('app_registration_codes', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('app_registration_codes', 'read'::authz.list_verb)));

CREATE POLICY app_list_versions_bot_block ON app_list_versions AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY app_list_versions_delegated_consent ON app_list_versions AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY app_list_versions_bot_read ON app_list_versions AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('app_list_versions', 'read'::authz.list_verb)));

CREATE POLICY app_list_versions_bot_insert ON app_list_versions AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('app_list_versions', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('app_list_versions', 'read'::authz.list_verb)));

CREATE POLICY app_list_versions_bot_update ON app_list_versions AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('app_list_versions', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('app_list_versions', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('app_list_versions', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('app_list_versions', 'read'::authz.list_verb)));

CREATE POLICY app_list_versions_bot_delete ON app_list_versions AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('app_list_versions', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('app_list_versions', 'read'::authz.list_verb)));

CREATE POLICY app_list_entries_bot_block ON app_list_entries AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY app_list_entries_delegated_consent ON app_list_entries AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY app_list_entries_bot_read ON app_list_entries AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('app_list_entries', 'read'::authz.list_verb)));

CREATE POLICY app_list_entries_bot_insert ON app_list_entries AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('app_list_entries', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('app_list_entries', 'read'::authz.list_verb)));

CREATE POLICY app_list_entries_bot_update ON app_list_entries AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('app_list_entries', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('app_list_entries', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('app_list_entries', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('app_list_entries', 'read'::authz.list_verb)));

CREATE POLICY app_list_entries_bot_delete ON app_list_entries AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('app_list_entries', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('app_list_entries', 'read'::authz.list_verb)));

CREATE POLICY app_installations_bot_block ON app_installations AS RESTRICTIVE FOR ALL TO bot, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY app_installations_delegated_consent ON app_installations AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY app_installations_bot_read ON app_installations AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('app_installations', 'read'::authz.list_verb))
    OR ((SELECT authz.caller_kind()) = 'bot_installation'
      AND namespace_id = (SELECT NULLIF(current_setting('app.installation_namespace_id', true), '')::UUID)
      AND id = (SELECT NULLIF(current_setting('app.installation_id', true), '')::UUID)));

CREATE POLICY app_installations_bot_insert ON app_installations AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('app_installations', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('app_installations', 'read'::authz.list_verb)));

CREATE POLICY app_installations_bot_update ON app_installations AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('app_installations', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('app_installations', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('app_installations', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('app_installations', 'read'::authz.list_verb)));

CREATE POLICY app_installations_bot_delete ON app_installations AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('app_installations', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('app_installations', 'read'::authz.list_verb)));

CREATE POLICY installation_blocks_bot_block ON installation_blocks AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY installation_blocks_delegated_consent ON installation_blocks AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY installation_blocks_bot_read ON installation_blocks AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('installation_blocks', 'read'::authz.list_verb))
    OR (installation_namespace_id = (SELECT authz.acting_installation_namespace_id())
      AND installation_id = (SELECT authz.acting_installation_id())));

CREATE POLICY installation_blocks_bot_insert ON installation_blocks AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('installation_blocks', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('installation_blocks', 'read'::authz.list_verb)));

CREATE POLICY installation_blocks_bot_update ON installation_blocks AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('installation_blocks', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('installation_blocks', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('installation_blocks', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('installation_blocks', 'read'::authz.list_verb)));

CREATE POLICY installation_blocks_bot_delete ON installation_blocks AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('installation_blocks', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('installation_blocks', 'read'::authz.list_verb)));

CREATE POLICY installation_optional_tables_bot_block ON installation_optional_tables AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY installation_optional_tables_delegated_consent ON installation_optional_tables AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY installation_optional_tables_bot_read ON installation_optional_tables AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('installation_optional_tables', 'read'::authz.list_verb)));

CREATE POLICY installation_optional_tables_bot_insert ON installation_optional_tables AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('installation_optional_tables', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('installation_optional_tables', 'read'::authz.list_verb)));

CREATE POLICY installation_optional_tables_bot_update ON installation_optional_tables AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('installation_optional_tables', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('installation_optional_tables', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('installation_optional_tables', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('installation_optional_tables', 'read'::authz.list_verb)));

CREATE POLICY installation_optional_tables_bot_delete ON installation_optional_tables AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('installation_optional_tables', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('installation_optional_tables', 'read'::authz.list_verb)));

CREATE POLICY audit_events_bot_block ON audit_events AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY audit_events_delegated_consent ON audit_events AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY audit_events_bot_read ON audit_events AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('audit_events', 'read'::authz.list_verb)));

CREATE POLICY audit_events_bot_insert ON audit_events AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('audit_events', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('audit_events', 'read'::authz.list_verb)));

CREATE POLICY audit_events_bot_update ON audit_events AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('audit_events', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('audit_events', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('audit_events', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('audit_events', 'read'::authz.list_verb)));

CREATE POLICY audit_events_bot_delete ON audit_events AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('audit_events', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('audit_events', 'read'::authz.list_verb)));

CREATE POLICY platform_audit_events_bot_block ON platform_audit_events AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY platform_audit_events_delegated_consent ON platform_audit_events AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY platform_audit_events_bot_read ON platform_audit_events AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('platform_audit_events', 'read'::authz.list_verb)));

CREATE POLICY platform_audit_events_bot_insert ON platform_audit_events AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('platform_audit_events', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('platform_audit_events', 'read'::authz.list_verb)));

CREATE POLICY platform_audit_events_bot_update ON platform_audit_events AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('platform_audit_events', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('platform_audit_events', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('platform_audit_events', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('platform_audit_events', 'read'::authz.list_verb)));

CREATE POLICY platform_audit_events_bot_delete ON platform_audit_events AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('platform_audit_events', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('platform_audit_events', 'read'::authz.list_verb)));

CREATE POLICY app_wake_endpoints_bot_block ON app_wake_endpoints AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY app_wake_endpoints_delegated_consent ON app_wake_endpoints AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY app_wake_endpoints_bot_read ON app_wake_endpoints AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('app_wake_endpoints', 'read'::authz.list_verb)));

CREATE POLICY app_wake_endpoints_bot_insert ON app_wake_endpoints AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('app_wake_endpoints', 'insert'::authz.list_verb))
    AND (SELECT authz.list_allows('app_wake_endpoints', 'read'::authz.list_verb)));

CREATE POLICY app_wake_endpoints_bot_update ON app_wake_endpoints AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('app_wake_endpoints', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('app_wake_endpoints', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('app_wake_endpoints', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('app_wake_endpoints', 'read'::authz.list_verb)));

CREATE POLICY app_wake_endpoints_bot_delete ON app_wake_endpoints AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('app_wake_endpoints', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('app_wake_endpoints', 'read'::authz.list_verb)));
