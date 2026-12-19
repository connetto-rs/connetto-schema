GRANT SELECT ON grantees, grants, namespaces, organizations, resources, share_links, teams TO anon;
GRANT SELECT ON savepoints, proposals, revisions, submission_decisions TO anon, bot_installation, delegated;

CREATE POLICY grantees_select_anon ON grantees FOR SELECT TO anon
  USING ((namespace_id, id) IN (SELECT * FROM authz.caller_grantees())
    OR (kind = 'team'::authz.grantee_kind AND (namespace_id, id) IN (SELECT team.namespace_id, team.id FROM teams team))
    OR (kind = 'organization'::authz.grantee_kind
      AND (namespace_id, id) IN (SELECT organization.namespace_id, organization.id FROM organizations organization))
    OR (kind = 'link'::authz.grantee_kind AND (namespace_id, id) IN (SELECT link.namespace_id, link.id FROM share_links link)));

CREATE POLICY organizations_select_anon ON organizations FOR SELECT TO anon, bot_installation, delegated
  USING ((namespace_id, id) IN (SELECT * FROM authz.organizations_reaching('reader'))
    OR (namespace_id, id) IN (SELECT * FROM authz.member_organizations())
    OR ((namespace_id, id) IN (SELECT * FROM authz.founded_organizations())
      AND (SELECT authz.acting_installation_id()) IS NULL));

GRANT SELECT ON namespaces TO bot_installation;

GRANT SELECT ON grantees TO bot_installation;

GRANT SELECT ON users TO bot_installation;

GRANT SELECT, DELETE ON organizations TO bot_installation;

GRANT SELECT, UPDATE (state), DELETE ON memberships TO bot_installation;

GRANT SELECT, INSERT, UPDATE (parent_namespace_id, parent_id), DELETE ON teams TO bot_installation;

GRANT SELECT, INSERT, UPDATE (team_role), DELETE ON team_members TO bot_installation;

GRANT SELECT, INSERT (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind,
    created_by_installation_namespace_id, created_by_installation_id, archived_at, writers_can_share),
  UPDATE (archived_at, writers_can_share), DELETE
  ON resources TO bot_installation;

GRANT SELECT,
  INSERT (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id,
    grantee_kind, role, expires_at),
  UPDATE (role, expires_at), DELETE
  ON grants TO bot_installation;

GRANT SELECT,
  INSERT (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role,
    expires_at),
  UPDATE (role, expires_at), DELETE
  ON user_grants TO bot_installation;

GRANT SELECT, INSERT, UPDATE (expires_at), DELETE ON user_blocks TO bot_installation;

GRANT SELECT, INSERT, UPDATE (expires_at), DELETE ON installation_blocks TO bot_installation;

GRANT SELECT ON audit_events TO bot_installation;

GRANT SELECT, DELETE ON invitations TO bot_installation;
GRANT SELECT, UPDATE (revoked_at, expires_at), DELETE ON share_links TO bot_installation;

CREATE POLICY invitations_select_bot_installation ON invitations FOR SELECT TO bot_installation
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));

CREATE POLICY resources_insert_bot_installation ON resources FOR INSERT TO bot_installation
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
    AND ((kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind)
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_reaching('admin'))
      AND ((organization_namespace_id, organization_id, parent_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
        OR (parent_namespace_id, parent_id) IN (SELECT * FROM authz.residual_read_resources('admin', true)))
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.capped_kinds('admin'))))
    OR (kind = 'ownable'::authz.resource_kind
      AND archived_at IS NULL AND writers_can_share = FALSE
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_reaching('writer'))
      AND ((organization_namespace_id, organization_id, parent_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
        OR (parent_namespace_id, parent_id) IN (SELECT * FROM authz.residual_read_resources('writer', true)))
            AND created_by_id IS NULL
            AND created_by_installation_namespace_id = (SELECT authz.acting_installation_namespace_id())
            AND created_by_installation_id = (SELECT authz.acting_installation_id())
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.capped_kinds('writer'))))
    OR (kind = 'organization'::authz.resource_kind
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.founded_organizations())
      AND (SELECT authz.acting_installation_id()) IS NULL)));

GRANT SELECT ON namespaces TO delegated;

GRANT SELECT ON grantees TO delegated;

GRANT SELECT ON users TO delegated;

GRANT SELECT, DELETE ON organizations TO delegated;

GRANT SELECT, UPDATE (state), DELETE ON memberships TO delegated;

GRANT SELECT, INSERT, UPDATE (parent_namespace_id, parent_id), DELETE ON teams TO delegated;

GRANT SELECT, INSERT, UPDATE (team_role), DELETE ON team_members TO delegated;

GRANT SELECT, INSERT (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind,
    created_by_id, created_by_installation_namespace_id, created_by_installation_id, archived_at, writers_can_share),
  UPDATE (archived_at, writers_can_share), DELETE
  ON resources TO delegated;

GRANT SELECT,
  INSERT (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id,
    grantee_kind, role, expires_at),
  UPDATE (role, expires_at), DELETE
  ON grants TO delegated;

GRANT SELECT,
  INSERT (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role,
    expires_at),
  UPDATE (role, expires_at), DELETE
  ON user_grants TO delegated;

GRANT SELECT, INSERT, UPDATE (expires_at), DELETE ON user_blocks TO delegated;

GRANT SELECT, INSERT, UPDATE (expires_at), DELETE ON installation_blocks TO delegated;

GRANT SELECT ON audit_events TO delegated;

CREATE POLICY grantees_select_delegated ON grantees FOR SELECT TO delegated
  USING ((namespace_id, id) IN (SELECT * FROM authz.caller_grantees())
    OR (kind = 'team'::authz.grantee_kind AND (namespace_id, id) IN (SELECT team.namespace_id, team.id FROM teams team))
    OR (kind = 'organization'::authz.grantee_kind
      AND (namespace_id, id) IN (SELECT organization.namespace_id, organization.id FROM organizations organization)));

GRANT SELECT ON apps, app_installations TO bot, bot_installation;
CREATE POLICY apps_own_select ON apps FOR SELECT TO bot, bot_installation
  USING (namespace_id = (SELECT authz.acting_app_namespace_id())
    AND id = (SELECT authz.acting_app_id()));
CREATE POLICY app_installations_bot_select ON app_installations FOR SELECT TO bot
  USING (app_namespace_id = (SELECT authz.acting_app_namespace_id())
    AND app_id = (SELECT authz.acting_app_id()));
CREATE POLICY app_installations_own_select ON app_installations FOR SELECT TO bot_installation
  USING ((namespace_id = (SELECT authz.acting_installation_namespace_id()) AND id = (SELECT authz.acting_installation_id()))
    OR ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
      AND (namespace_id, id) IN (SELECT * FROM authz.visible_installations())));
GRANT SELECT ON app_installations TO delegated;
CREATE POLICY app_installations_blockable_select ON app_installations FOR SELECT TO delegated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    AND (namespace_id, id) IN (SELECT * FROM authz.visible_installations()));
GRANT SELECT ON installation_permissions TO anon, bot_installation, delegated;
CREATE POLICY installation_permissions_own_select ON installation_permissions FOR SELECT TO anon, bot_installation, delegated
  USING (installation_namespace_id = (SELECT authz.acting_installation_namespace_id())
    AND installation_id = (SELECT authz.acting_installation_id()));
CREATE POLICY share_links_presented_select ON share_links FOR SELECT TO anon
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (created_by_id = (SELECT authz.user_id())
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz.capped_kinds('reader'))))
    OR ((namespace_id, id) IN (SELECT * FROM authz.link_ids())
      AND revoked_at IS NULL AND (expires_at IS NULL OR expires_at > (SELECT now()))));
GRANT SELECT ON installation_blocks TO anon;
CREATE POLICY installation_blocks_in_use_select ON installation_blocks FOR SELECT TO anon
  USING (installation_namespace_id = (SELECT authz.acting_installation_namespace_id())
    AND installation_id = (SELECT authz.acting_installation_id()));

CREATE POLICY grants_delegated_insert_grantee ON grants AS RESTRICTIVE FOR INSERT TO delegated
  WITH CHECK (grantee_kind <> 'installation'::authz.grantee_kind);

CREATE POLICY grants_delegated_update_grantee ON grants AS RESTRICTIVE FOR UPDATE TO delegated
  USING (grantee_kind <> 'installation'::authz.grantee_kind)
  WITH CHECK (grantee_kind <> 'installation'::authz.grantee_kind);

CREATE POLICY grants_delegated_delete_grantee ON grants AS RESTRICTIVE FOR DELETE TO delegated
  USING (grantee_kind <> 'installation'::authz.grantee_kind);
