CREATE POLICY memberships_own_support ON memberships FOR SELECT TO delegated
  USING (user_id = (SELECT authz.user_id())
    OR (organization_namespace_id, organization_id) IN (SELECT * FROM authz.member_organizations())
    OR (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY team_members_own_support ON team_members FOR SELECT TO delegated
  USING (user_id = (SELECT authz.user_id())
    OR (organization_namespace_id, organization_id) IN (SELECT * FROM authz.member_organizations())
    OR (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
-- The organization arm comes last, so a refused row costs no more than an admitted one.
CREATE POLICY user_grants_own_support ON user_grants FOR SELECT TO delegated
  USING ((user_id = (SELECT authz.user_id())
      AND (resource_kind IN ('organization'::authz.resource_kind, 'folder'::authz.resource_kind, 'project'::authz.resource_kind,
          'ownable'::authz.resource_kind)
        OR EXISTS (SELECT 1 FROM authz.residual_reader_resources reached
          WHERE reached.namespace_id = user_grants.resource_namespace_id AND reached.id = user_grants.resource_id)))
    OR EXISTS (SELECT 1 FROM authz.residual_admin_resources reached
      WHERE reached.namespace_id = user_grants.resource_namespace_id AND reached.id = user_grants.resource_id)
    OR (resource_namespace_id, resource_id) IN (SELECT * FROM authz.writer_sharable_resources())
    OR (organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin')));
CREATE POLICY teams_own_support ON teams FOR SELECT TO delegated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.member_organizations())
    OR (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (namespace_id, id) IN (SELECT * FROM authz.caller_grantees())
    OR (namespace_id, id) IN (SELECT member.team_namespace_id, member.team_id FROM team_members member WHERE member.user_id = (SELECT authz.user_id())));
CREATE POLICY memberships_bot_blocked_select ON memberships AS RESTRICTIVE FOR SELECT TO bot_installation, delegated
  USING (user_id = (SELECT authz.user_id())
    OR NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY memberships_bot_blocked_insert ON memberships AS RESTRICTIVE FOR INSERT TO bot_installation, delegated
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY memberships_bot_blocked_update ON memberships AS RESTRICTIVE FOR UPDATE TO bot_installation, delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY memberships_bot_blocked_delete ON memberships AS RESTRICTIVE FOR DELETE TO bot_installation, delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));

CREATE POLICY user_grants_delegated_blocked_select ON user_grants AS RESTRICTIVE FOR SELECT TO delegated
  USING (user_id = (SELECT authz.user_id())
    OR NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY user_grants_delegated_blocked_insert ON user_grants AS RESTRICTIVE FOR INSERT TO delegated
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY user_grants_delegated_blocked_update ON user_grants AS RESTRICTIVE FOR UPDATE TO delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY user_grants_delegated_blocked_delete ON user_grants AS RESTRICTIVE FOR DELETE TO delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));

CREATE POLICY team_members_delegated_blocked_select ON team_members AS RESTRICTIVE FOR SELECT TO delegated
  USING (user_id = (SELECT authz.user_id())
    OR NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY team_members_delegated_blocked_insert ON team_members AS RESTRICTIVE FOR INSERT TO delegated
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY team_members_delegated_blocked_update ON team_members AS RESTRICTIVE FOR UPDATE TO delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY team_members_delegated_blocked_delete ON team_members AS RESTRICTIVE FOR DELETE TO delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));

CREATE POLICY teams_delegated_blocked_select ON teams AS RESTRICTIVE FOR SELECT TO delegated
  USING ((namespace_id, id) IN (SELECT member.team_namespace_id, member.team_id FROM team_members member WHERE member.user_id = (SELECT authz.user_id()))
    OR NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY teams_delegated_blocked_insert ON teams AS RESTRICTIVE FOR INSERT TO delegated
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY teams_delegated_blocked_update ON teams AS RESTRICTIVE FOR UPDATE TO delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY teams_delegated_blocked_delete ON teams AS RESTRICTIVE FOR DELETE TO delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
