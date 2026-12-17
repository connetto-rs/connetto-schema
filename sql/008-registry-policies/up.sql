REVOKE INSERT ON apps FROM authenticated;
GRANT INSERT (namespace_id, id, organization_namespace_id, organization_id, name, listed), UPDATE (listed) ON apps TO authenticated;
GRANT SELECT ON apps TO anon;
GRANT INSERT (accepted_version), UPDATE (accepted_version) ON app_installations TO authenticated;
CREATE POLICY app_installations_accept_version ON app_installations FOR UPDATE TO authenticated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')))
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
GRANT UPDATE (agent_share_percent) ON users TO authenticated;
CREATE POLICY users_agent_share_update ON users FOR UPDATE TO authenticated
  USING (id = (SELECT authz.caller_id()))
  WITH CHECK (id = (SELECT authz.caller_id()));

GRANT SELECT, INSERT ON app_registration_codes TO authenticated;
CREATE POLICY app_registration_codes_select ON app_registration_codes FOR SELECT TO authenticated
  USING (created_by_id = (SELECT authz.caller_id()));
CREATE POLICY app_registration_codes_insert ON app_registration_codes FOR INSERT TO authenticated
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
    AND created_by_id = (SELECT authz.caller_id())
    AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    AND (organization_namespace_id, organization_id, app_namespace_id, app_id) IN (
      SELECT organization_namespace_id, organization_id, namespace_id, id FROM apps));

GRANT SELECT ON app_list_versions, app_list_entries TO authenticated, anon, bot, bot_installation;
CREATE POLICY app_list_versions_select ON app_list_versions FOR SELECT TO authenticated, anon
  USING ((app_namespace_id, app_id) IN (SELECT * FROM authz.visible_apps()));
CREATE POLICY app_list_entries_select ON app_list_entries FOR SELECT TO authenticated, anon
  USING ((app_namespace_id, app_id) IN (SELECT * FROM authz.visible_apps()));
CREATE POLICY app_list_versions_own_select ON app_list_versions FOR SELECT TO bot, bot_installation
  USING (app_namespace_id = (SELECT authz.acting_app_namespace_id())
    AND app_id = (SELECT authz.acting_app_id()));
CREATE POLICY app_list_entries_own_select ON app_list_entries FOR SELECT TO bot, bot_installation
  USING (app_namespace_id = (SELECT authz.acting_app_namespace_id())
    AND app_id = (SELECT authz.acting_app_id()));

GRANT SELECT, INSERT, DELETE ON installation_optional_tables TO authenticated;
GRANT SELECT ON installation_optional_tables TO bot, bot_installation;
CREATE POLICY installation_optional_tables_select ON installation_optional_tables FOR SELECT TO authenticated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (organization_namespace_id, organization_id) IN (SELECT * FROM authz.member_organizations()));
CREATE POLICY installation_optional_tables_insert ON installation_optional_tables FOR INSERT TO authenticated
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    AND (organization_namespace_id, organization_id, installation_namespace_id, installation_id) IN (
      SELECT installation.organization_namespace_id, installation.organization_id, installation.namespace_id, installation.id
      FROM app_installations installation));
CREATE POLICY installation_optional_tables_delete ON installation_optional_tables FOR DELETE TO authenticated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY installation_optional_tables_installation_select ON installation_optional_tables FOR SELECT TO bot_installation
  USING (installation_namespace_id = (SELECT authz.acting_installation_namespace_id())
    AND installation_id = (SELECT authz.acting_installation_id()));
CREATE POLICY installation_optional_tables_bot_select ON installation_optional_tables FOR SELECT TO bot
  USING ((organization_namespace_id, organization_id, installation_namespace_id, installation_id) IN (
    SELECT installation.organization_namespace_id, installation.organization_id, installation.namespace_id, installation.id FROM app_installations installation
    WHERE installation.app_namespace_id = (SELECT authz.acting_app_namespace_id())
      AND installation.app_id = (SELECT authz.acting_app_id())));

GRANT SELECT, INSERT, UPDATE (expires_at, allowance_percent), DELETE ON agent_consents TO authenticated;
GRANT SELECT ON agent_consents TO delegated;
CREATE POLICY agent_consents_select ON agent_consents FOR SELECT TO authenticated
  USING (user_id = (SELECT authz.caller_id()));
CREATE POLICY agent_consents_insert ON agent_consents FOR INSERT TO authenticated
  WITH CHECK (user_id = (SELECT authz.caller_id())
    AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.member_organizations()));
CREATE POLICY agent_consents_update ON agent_consents FOR UPDATE TO authenticated
  USING (user_id = (SELECT authz.caller_id()))
  WITH CHECK (user_id = (SELECT authz.caller_id()));
CREATE POLICY agent_consents_delete ON agent_consents FOR DELETE TO authenticated
  USING (user_id = (SELECT authz.caller_id()));
CREATE POLICY agent_consents_delegated_select ON agent_consents FOR SELECT TO delegated
  USING (user_id = (SELECT authz.caller_id())
    AND installation_namespace_id = (SELECT authz.acting_installation_namespace_id())
    AND installation_id = (SELECT authz.acting_installation_id()));

GRANT SELECT, INSERT, UPDATE (expires_at), DELETE ON app_blocks TO authenticated;
GRANT SELECT ON app_blocks TO bot, bot_installation, delegated;
CREATE POLICY app_blocks_operator_select ON app_blocks FOR SELECT TO authenticated
  USING ((SELECT authz.is_platform_operator()));
CREATE POLICY app_blocks_operator_insert ON app_blocks FOR INSERT TO authenticated
  WITH CHECK ((SELECT authz.is_platform_operator()));
CREATE POLICY app_blocks_operator_update ON app_blocks FOR UPDATE TO authenticated
  USING ((SELECT authz.is_platform_operator())) WITH CHECK ((SELECT authz.is_platform_operator()));
CREATE POLICY app_blocks_operator_delete ON app_blocks FOR DELETE TO authenticated
  USING ((SELECT authz.is_platform_operator()));
CREATE POLICY app_blocks_own_select ON app_blocks FOR SELECT TO bot, bot_installation, delegated
  USING (app_namespace_id = (SELECT authz.acting_app_namespace_id())
    AND app_id = (SELECT authz.acting_app_id()));

CREATE POLICY app_registration_codes_blocked ON app_registration_codes AS RESTRICTIVE FOR ALL TO authenticated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY app_list_versions_blocked ON app_list_versions AS RESTRICTIVE FOR ALL TO authenticated, bot_installation
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY app_list_entries_blocked ON app_list_entries AS RESTRICTIVE FOR ALL TO authenticated, bot_installation
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY installation_optional_tables_blocked ON installation_optional_tables AS RESTRICTIVE FOR ALL TO authenticated, bot_installation
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY agent_consents_blocked_insert ON agent_consents AS RESTRICTIVE FOR INSERT TO authenticated
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY agent_consents_blocked_update ON agent_consents AS RESTRICTIVE FOR UPDATE TO authenticated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));

GRANT SELECT, INSERT, UPDATE (wake_url), DELETE ON app_wake_endpoints TO authenticated;
CREATE POLICY app_wake_endpoints_select ON app_wake_endpoints FOR SELECT TO authenticated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY app_wake_endpoints_insert ON app_wake_endpoints FOR INSERT TO authenticated
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    AND (organization_namespace_id, organization_id, app_namespace_id, app_id) IN (
      SELECT organization_namespace_id, organization_id, namespace_id, id FROM apps));
CREATE POLICY app_wake_endpoints_update ON app_wake_endpoints FOR UPDATE TO authenticated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')))
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY app_wake_endpoints_delete ON app_wake_endpoints FOR DELETE TO authenticated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY app_wake_endpoints_blocked ON app_wake_endpoints AS RESTRICTIVE FOR ALL TO authenticated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
