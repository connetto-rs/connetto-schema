REVOKE ALL ON grantees, users, platform_operators, organizations, memberships, invitations, teams, team_members, resources, grants, user_grants, share_links, user_blocks, installation_blocks, apps, app_installations, installation_permissions, audit_events, platform_audit_events FROM PUBLIC, app, identity_writer;
REVOKE ALL ON namespaces FROM PUBLIC, app, identity_writer;

GRANT SELECT ON namespaces TO app;
CREATE POLICY namespaces_select ON namespaces FOR SELECT TO app
  USING (id = (SELECT authz.caller_namespace()) OR reserved);

-- The replica runs authz.caller_grantees() itself, so the caller's own grantee rows reach it.
-- Every other grantee is readable with the team, organization, link or installation it stands for.
GRANT SELECT ON grantees TO app;
CREATE POLICY grantees_select ON grantees FOR SELECT TO app
  USING ((namespace_id, id) IN (SELECT * FROM authz.caller_grantees())
    OR (kind = 'team'::authz.grantee_kind AND (namespace_id, id) IN (SELECT team.namespace_id, team.id FROM teams team))
    OR (kind = 'organization'::authz.grantee_kind
      AND (namespace_id, id) IN (SELECT organization.namespace_id, organization.id FROM organizations organization))
    OR (kind = 'link'::authz.grantee_kind AND (namespace_id, id) IN (SELECT link.namespace_id, link.id FROM share_links link))
    OR (kind = 'installation'::authz.grantee_kind
      AND (namespace_id, id) IN (SELECT installation.namespace_id, installation.id FROM app_installations installation)));

GRANT SELECT ON users TO app;
GRANT SELECT, INSERT (id) ON users TO identity_writer;
CREATE POLICY users_select ON users FOR SELECT TO app
  USING ((id = (SELECT authz.caller_id()))
    OR id IN (SELECT * FROM authz.co_member_users()));
CREATE POLICY users_identity_select ON users FOR SELECT TO identity_writer
  USING (id = (SELECT authz.caller_id()));
-- The identity service provisions only the subject it authenticated for the session.
CREATE POLICY users_insert ON users FOR INSERT TO identity_writer
  WITH CHECK (id = (SELECT authz.caller_id()));

GRANT SELECT, DELETE ON organizations TO app;
GRANT INSERT (namespace_id, id, created_by_id) ON organizations TO app;
CREATE POLICY organizations_select ON organizations FOR SELECT TO app
  USING ((namespace_id, id) IN (SELECT * FROM authz.organizations_reaching('reader'))
    OR (namespace_id, id) IN (SELECT * FROM authz.member_organizations())
    OR ((namespace_id, id) IN (SELECT * FROM authz.founded_organizations())
      AND (SELECT authz.acting_installation_id()) IS NULL)
    OR (namespace_id, id) IN (SELECT invitation.organization_namespace_id, invitation.organization_id
      FROM invitations invitation WHERE invitation.accepted_by_id IS NULL AND invitation.expires_at > now()));
CREATE POLICY organizations_delete ON organizations FOR DELETE TO app
  USING ((namespace_id, id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY organizations_insert ON organizations FOR INSERT TO app
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
        AND created_by_id = (SELECT authz.caller_id()) AND (SELECT authz.acting_installation_id()) IS NULL);

GRANT SELECT, INSERT, UPDATE (state), DELETE ON memberships TO app;
CREATE POLICY memberships_select ON memberships FOR SELECT TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.member_organizations())
    OR (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (user_id = (SELECT authz.caller_id())
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz.capped_kinds('reader')))));
-- Members join only by founding or by accepting an invitation.
CREATE POLICY memberships_insert ON memberships FOR INSERT TO app
  WITH CHECK (((organization_namespace_id, organization_id) IN (SELECT * FROM authz.founded_organizations())
      AND user_id = (SELECT authz.caller_id())
      AND state = 'active'::authz.membership_state AND invitation_id IS NULL
      AND (SELECT authz.acting_installation_id()) IS NULL)
    OR ((organization_namespace_id, organization_id, invitation_namespace_id, invitation_id) IN (SELECT * FROM authz.pending_invitations())
      AND user_id = (SELECT authz.caller_id())
      AND state = 'active'::authz.membership_state
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz.capped_kinds('writer')))));
CREATE POLICY memberships_update ON memberships FOR UPDATE TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')))
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY memberships_delete ON memberships FOR DELETE TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (user_id = (SELECT authz.caller_id())
      AND state = 'active'::authz.membership_state
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz.capped_kinds('writer')))));

GRANT SELECT, DELETE ON invitations TO app;
GRANT INSERT (namespace_id, id, organization_namespace_id, organization_id, email, expires_at, invited_by_id)
  ON invitations TO app;
CREATE POLICY invitations_select ON invitations FOR SELECT TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (email = (SELECT authz.verified_email())
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz.capped_kinds('reader')))));
CREATE POLICY invitations_insert ON invitations FOR INSERT TO app
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
    AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
        AND invited_by_id = (SELECT authz.caller_id()));
CREATE POLICY invitations_delete ON invitations FOR DELETE TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));

GRANT SELECT, INSERT, UPDATE (parent_namespace_id, parent_id), DELETE ON teams TO app;
CREATE POLICY teams_select ON teams FOR SELECT TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.member_organizations())
    OR (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY teams_insert ON teams FOR INSERT TO app
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
    AND ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
      OR ((parent_namespace_id, parent_id) IN (SELECT * FROM authz.administered_teams())
        AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.team_admin_organizations()))));
CREATE POLICY teams_delete ON teams FOR DELETE TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY teams_update ON teams FOR UPDATE TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')))
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));

GRANT SELECT, INSERT, UPDATE (team_role), DELETE ON team_members TO app;
CREATE POLICY team_members_select ON team_members FOR SELECT TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.member_organizations())
    OR (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY team_members_insert ON team_members FOR INSERT TO app
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR ((team_namespace_id, team_id) IN (SELECT * FROM authz.administered_teams())
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.team_admin_organizations())));
CREATE POLICY team_members_update ON team_members FOR UPDATE TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (team_namespace_id, team_id) IN (SELECT * FROM authz.administered_teams()))
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (team_namespace_id, team_id) IN (SELECT * FROM authz.administered_teams()));
CREATE POLICY team_members_delete ON team_members FOR DELETE TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (team_namespace_id, team_id) IN (SELECT * FROM authz.administered_teams()));

GRANT SELECT, INSERT (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind,
    created_by_id, archived_at, writers_can_share),
  UPDATE (archived_at, writers_can_share), DELETE
  ON resources TO app;
CREATE POLICY resources_select ON resources FOR SELECT TO app
  USING ((kind = 'ownable'::authz.resource_kind
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organization_resources_with('ownable', 'reader')))
    OR (kind IN ('organization'::authz.resource_kind, 'folder'::authz.resource_kind, 'project'::authz.resource_kind)
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('reader'))
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.capped_kinds('reader'))))
    OR (namespace_id, id) IN (SELECT * FROM authz.residual_read_resources('reader', true))
    OR ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.founded_organizations())
      AND (SELECT authz.acting_installation_id()) IS NULL));
CREATE POLICY resources_insert ON resources FOR INSERT TO app
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
    AND ((kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind)
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_reaching('admin'))
      AND (parent_namespace_id, parent_id) IN (SELECT * FROM authz.resources_with('admin'::authz.role))
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.capped_kinds('admin'))))
    OR (kind = 'ownable'::authz.resource_kind
      AND archived_at IS NULL AND writers_can_share = FALSE
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_reaching('writer'))
      AND (parent_namespace_id, parent_id) IN (SELECT * FROM authz.resources_with('writer'::authz.role))
            AND created_by_id = (SELECT authz.caller_id())
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.capped_kinds('writer'))))
    OR (kind = 'organization'::authz.resource_kind
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.founded_organizations())
      AND (SELECT authz.acting_installation_id()) IS NULL)));
CREATE POLICY resources_update ON resources FOR UPDATE TO app
  USING ((namespace_id, id) IN (SELECT * FROM authz.resources_with('admin'::authz.role)))
  WITH CHECK ((namespace_id, id) IN (SELECT * FROM authz.resources_with('admin'::authz.role)));
CREATE POLICY resources_delete ON resources FOR DELETE TO app
  USING ((namespace_id, id) IN (SELECT * FROM authz.resources_with('admin'::authz.role))
    AND (kind IN ('organization'::authz.resource_kind, 'ownable'::authz.resource_kind)
      OR (kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind)
        AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')))));

CREATE VIEW resource_moves WITH (check_option = cascaded, security_barrier = true) AS
SELECT namespace_id, id, kind, parent_namespace_id, parent_id, parent_kind
FROM resources
WHERE (namespace_id, id) IN (SELECT * FROM authz.resources_with('reader'::authz.role))
  AND NOT archived AND NOT parent_archived
  AND (
    (kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind)
      AND (parent_namespace_id, parent_id) IN (SELECT * FROM authz.resources_with('admin'::authz.role)))
    OR (kind = 'ownable'::authz.resource_kind
      AND (namespace_id, id) IN (SELECT * FROM authz.resources_with('admin'::authz.role))
      AND (parent_namespace_id, parent_id) IN (SELECT * FROM authz.resources_with('writer'::authz.role)))
  );
ALTER VIEW resource_moves OWNER TO authz_writer;
GRANT UPDATE (parent_namespace_id, parent_id) ON resources TO authz_writer;
GRANT SELECT, UPDATE (parent_namespace_id, parent_id) ON resource_moves TO app;

GRANT SELECT,
  INSERT (resource_namespace_id, resource_id, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id, grantee_kind, role,
    expires_at),
  UPDATE (role, expires_at), DELETE
  ON grants TO app;
CREATE POLICY grants_select ON grants FOR SELECT TO app
  USING ((resource_namespace_id, resource_id) IN (SELECT * FROM authz.sharable_resources())
    OR ((grantee_namespace_id, grantee_id) IN (SELECT * FROM authz.caller_grantees())
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz.capped_kinds('reader')))));
CREATE POLICY grants_insert ON grants FOR INSERT TO app
  WITH CHECK ((grantee_namespace_id, grantee_id) IN (SELECT grantee.namespace_id, grantee.id FROM grantees grantee)
    AND (resource_namespace_id, resource_id, role) IN (SELECT * FROM authz.sharable_grants()));
CREATE POLICY grants_update ON grants FOR UPDATE TO app
  USING ((resource_namespace_id, resource_id, role) IN (SELECT * FROM authz.sharable_grants()))
  WITH CHECK ((resource_namespace_id, resource_id, role) IN (SELECT * FROM authz.sharable_grants()));
CREATE POLICY grants_delete ON grants FOR DELETE TO app
  USING ((resource_namespace_id, resource_id, role) IN (SELECT * FROM authz.sharable_grants()));

GRANT SELECT,
  INSERT (resource_namespace_id, resource_id, organization_namespace_id, organization_id, user_id, role,
    expires_at),
  UPDATE (role, expires_at), DELETE
  ON user_grants TO app;
CREATE POLICY user_grants_select ON user_grants FOR SELECT TO app
  USING ((resource_namespace_id, resource_id) IN (SELECT * FROM authz.sharable_resources())
    OR (user_id = (SELECT authz.caller_id())
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz.capped_kinds('reader')))));
-- A sharer grants others, never itself, so access held through a team or an audience ends with it.
CREATE POLICY user_grants_insert ON user_grants FOR INSERT TO app
  WITH CHECK (user_id IN (SELECT person.id FROM users person)
    AND user_id IS DISTINCT FROM (SELECT authz.caller_id())
    AND (resource_namespace_id, resource_id, role) IN (SELECT * FROM authz.sharable_grants()));
CREATE POLICY user_grants_update ON user_grants FOR UPDATE TO app
  USING (user_id IS DISTINCT FROM (SELECT authz.caller_id())
    AND (resource_namespace_id, resource_id, role) IN (SELECT * FROM authz.sharable_grants()))
  WITH CHECK (user_id IS DISTINCT FROM (SELECT authz.caller_id())
    AND (resource_namespace_id, resource_id, role) IN (SELECT * FROM authz.sharable_grants()));
CREATE POLICY user_grants_delete ON user_grants FOR DELETE TO app
  USING ((resource_namespace_id, resource_id, role) IN (SELECT * FROM authz.sharable_grants()));

GRANT SELECT, INSERT, UPDATE (revoked_at, expires_at), DELETE ON share_links TO app;
CREATE POLICY share_links_select ON share_links FOR SELECT TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (created_by_id = (SELECT authz.caller_id())
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz.capped_kinds('reader')))));
CREATE POLICY share_links_insert ON share_links FOR INSERT TO app
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
    AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.member_organizations())
    AND created_by_id = (SELECT authz.caller_id())
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
        IN (SELECT * FROM authz.capped_kinds('writer'))));
CREATE POLICY share_links_update ON share_links FOR UPDATE TO app
  USING (revoked_at IS NULL
    AND ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
      OR (created_by_id = (SELECT authz.caller_id())
        AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.member_organizations())
        AND ((SELECT authz.acting_installation_id()) IS NULL
          OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
            IN (SELECT * FROM authz.capped_kinds('writer'))))))
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (created_by_id = (SELECT authz.caller_id())
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.member_organizations())
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz.capped_kinds('writer')))));
CREATE POLICY share_links_delete ON share_links FOR DELETE TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));

GRANT SELECT, INSERT, UPDATE (expires_at), DELETE ON user_blocks TO app;
CREATE POLICY user_blocks_select ON user_blocks FOR SELECT TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (user_id = (SELECT authz.caller_id())));
CREATE POLICY user_blocks_insert ON user_blocks FOR INSERT TO app
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    AND user_id IN (SELECT person.id FROM users person));
CREATE POLICY user_blocks_update ON user_blocks FOR UPDATE TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')))
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY user_blocks_delete ON user_blocks FOR DELETE TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));

GRANT SELECT, INSERT, UPDATE (expires_at), DELETE ON installation_blocks TO app;
CREATE POLICY installation_blocks_select ON installation_blocks FOR SELECT TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (installation_namespace_id = (SELECT authz.acting_installation_namespace_id())
      AND installation_id = (SELECT authz.acting_installation_id())));
CREATE POLICY installation_blocks_insert ON installation_blocks FOR INSERT TO app
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    AND (installation_namespace_id, installation_id) IN (SELECT installation.namespace_id, installation.id FROM app_installations installation));
CREATE POLICY installation_blocks_update ON installation_blocks FOR UPDATE TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')))
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY installation_blocks_delete ON installation_blocks FOR DELETE TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));

GRANT SELECT, INSERT, UPDATE (name), DELETE ON apps TO app;
CREATE POLICY apps_select ON apps FOR SELECT TO app
  USING (TRUE);
CREATE POLICY apps_insert ON apps FOR INSERT TO app
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
    AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY apps_update ON apps FOR UPDATE TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')))
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY apps_delete ON apps FOR DELETE TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
GRANT SELECT, DELETE ON app_installations TO app;
GRANT INSERT (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id) ON app_installations TO app;
CREATE POLICY app_installations_select ON app_installations FOR SELECT TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (namespace_id = (SELECT authz.acting_installation_namespace_id()) AND id = (SELECT authz.acting_installation_id())));
CREATE POLICY app_installations_insert ON app_installations FOR INSERT TO app
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
    AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    AND (app_namespace_id, app_id) IN (SELECT app.namespace_id, app.id FROM apps app));
CREATE POLICY app_installations_delete ON app_installations FOR DELETE TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
GRANT SELECT, INSERT, DELETE ON installation_permissions TO app;
CREATE POLICY installation_permissions_select ON installation_permissions FOR SELECT TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (installation_namespace_id = (SELECT authz.acting_installation_namespace_id())
      AND installation_id = (SELECT authz.acting_installation_id())));
CREATE POLICY installation_permissions_insert ON installation_permissions FOR INSERT TO app
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    AND (SELECT authz.acting_installation_id()) IS NULL);
CREATE POLICY installation_permissions_delete ON installation_permissions FOR DELETE TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));

GRANT SELECT ON audit_events TO app;
CREATE POLICY audit_events_select ON audit_events FOR SELECT TO app
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));

GRANT SELECT ON platform_operators TO app;
CREATE POLICY platform_operators_select ON platform_operators FOR SELECT TO app
  USING (id = (SELECT authz.caller_id())
    AND (SELECT authz.acting_installation_id()) IS NULL);
GRANT SELECT ON platform_audit_events TO app;
CREATE POLICY platform_audit_events_select ON platform_audit_events FOR SELECT TO app
  USING ((SELECT authz.is_platform_operator()));

CREATE POLICY resources_archived_update ON resources AS RESTRICTIVE FOR UPDATE TO app
  USING (NOT inherits_archive);
CREATE POLICY resources_archived_delete ON resources AS RESTRICTIVE FOR DELETE TO app
  USING (NOT inherits_archive);
CREATE POLICY resources_archived_insert ON resources AS RESTRICTIVE FOR INSERT TO app
  WITH CHECK (NOT parent_archived);
CREATE POLICY grants_archived_insert ON grants AS RESTRICTIVE FOR INSERT TO app
  WITH CHECK (NOT resource_archived);
CREATE POLICY grants_archived_update ON grants AS RESTRICTIVE FOR UPDATE TO app
  USING (NOT resource_archived)
  WITH CHECK (NOT resource_archived);
CREATE POLICY grants_archived_delete ON grants AS RESTRICTIVE FOR DELETE TO app
  USING (NOT resource_archived);

CREATE POLICY grants_blocked ON grants AS RESTRICTIVE FOR ALL TO app
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY user_grants_archived_insert ON user_grants AS RESTRICTIVE FOR INSERT TO app
  WITH CHECK (NOT resource_archived);
CREATE POLICY user_grants_archived_update ON user_grants AS RESTRICTIVE FOR UPDATE TO app
  USING (NOT resource_archived)
  WITH CHECK (NOT resource_archived);
CREATE POLICY user_grants_archived_delete ON user_grants AS RESTRICTIVE FOR DELETE TO app
  USING (NOT resource_archived);

CREATE POLICY user_grants_blocked ON user_grants AS RESTRICTIVE FOR ALL TO app
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY organizations_blocked ON organizations AS RESTRICTIVE FOR ALL TO app
  USING (NOT ((namespace_id, id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((namespace_id, id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY memberships_blocked ON memberships AS RESTRICTIVE FOR ALL TO app
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY invitations_blocked ON invitations AS RESTRICTIVE FOR ALL TO app
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY teams_blocked ON teams AS RESTRICTIVE FOR ALL TO app
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY team_members_blocked ON team_members AS RESTRICTIVE FOR ALL TO app
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY share_links_blocked ON share_links AS RESTRICTIVE FOR ALL TO app
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
-- A blocked principal still reads its own blocks, and only an unblocked admin writes them.
CREATE POLICY user_blocks_blocked_select ON user_blocks AS RESTRICTIVE FOR SELECT TO app
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations()))
    OR (user_id = (SELECT authz.caller_id())));
CREATE POLICY user_blocks_blocked_insert ON user_blocks AS RESTRICTIVE FOR INSERT TO app
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY user_blocks_blocked_update ON user_blocks AS RESTRICTIVE FOR UPDATE TO app
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY user_blocks_blocked_delete ON user_blocks AS RESTRICTIVE FOR DELETE TO app
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY installation_blocks_blocked_select ON installation_blocks AS RESTRICTIVE FOR SELECT TO app
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations()))
    OR (installation_namespace_id = (SELECT authz.acting_installation_namespace_id())
      AND installation_id = (SELECT authz.acting_installation_id())));
CREATE POLICY installation_blocks_blocked_insert ON installation_blocks AS RESTRICTIVE FOR INSERT TO app
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY installation_blocks_blocked_update ON installation_blocks AS RESTRICTIVE FOR UPDATE TO app
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY installation_blocks_blocked_delete ON installation_blocks AS RESTRICTIVE FOR DELETE TO app
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY apps_blocked ON apps AS RESTRICTIVE FOR ALL TO app
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY app_installations_blocked ON app_installations AS RESTRICTIVE FOR ALL TO app
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY audit_events_blocked ON audit_events AS RESTRICTIVE FOR ALL TO app
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY installation_permissions_blocked ON installation_permissions AS RESTRICTIVE FOR ALL TO app
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
