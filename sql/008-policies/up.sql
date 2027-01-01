REVOKE ALL ON grantees, users, platform_operators, organizations, memberships, invitations, teams, team_members, resources, grants, user_grants, share_links, user_blocks, installation_blocks, apps, app_installations, installation_permissions, audit_events, platform_audit_events FROM PUBLIC, authenticated, identity_writer;
REVOKE ALL ON namespaces FROM PUBLIC, authenticated, identity_writer;

GRANT SELECT ON namespaces TO authenticated;
CREATE POLICY namespaces_select ON namespaces FOR SELECT TO authenticated, anon, bot_installation, delegated
  USING (id = (SELECT authz.caller_namespace()) OR reserved);

-- The replica runs authz.caller_grantees() itself, so the caller's own grantee rows reach it.
-- Every other grantee is readable with the team, organization, link or installation it stands for.
GRANT SELECT ON grantees TO authenticated;
CREATE POLICY grantees_select ON grantees FOR SELECT TO authenticated, bot_installation
  USING ((namespace_id, id) IN (SELECT * FROM authz.caller_grantees())
    OR (kind = 'team'::authz.grantee_kind AND (namespace_id, id) IN (SELECT team.namespace_id, team.id FROM teams team))
    OR (kind = 'organization'::authz.grantee_kind
      AND (namespace_id, id) IN (SELECT organization.namespace_id, organization.id FROM organizations organization))
    OR (kind = 'link'::authz.grantee_kind AND (namespace_id, id) IN (SELECT link.namespace_id, link.id FROM share_links link))
    OR (kind = 'installation'::authz.grantee_kind
      AND (namespace_id, id) IN (SELECT installation.namespace_id, installation.id FROM app_installations installation)));

GRANT SELECT ON users TO authenticated;
GRANT SELECT, INSERT (id) ON users TO identity_writer;
CREATE POLICY users_select ON users FOR SELECT TO authenticated, bot_installation, delegated
  USING ((id = (SELECT authz.user_id()))
    OR id IN (SELECT * FROM authz.co_member_users()));
CREATE POLICY users_identity_select ON users FOR SELECT TO identity_writer
  USING (id = (SELECT authz.caller_id()));
-- The identity service provisions only the subject it authenticated for the session.
CREATE POLICY users_insert ON users FOR INSERT TO identity_writer
  WITH CHECK (id = (SELECT authz.caller_id()));

GRANT SELECT, DELETE ON organizations TO authenticated;
GRANT INSERT (namespace_id, id, created_by_id) ON organizations TO authenticated;
CREATE POLICY organizations_select ON organizations FOR SELECT TO authenticated
  USING ((namespace_id, id) IN (SELECT * FROM authz.organizations_reaching('reader'))
    OR (namespace_id, id) IN (SELECT * FROM authz.member_organizations())
    OR ((namespace_id, id) IN (SELECT * FROM authz.founded_organizations())
      AND (SELECT authz.acting_installation_id()) IS NULL)
    OR (namespace_id, id) IN (SELECT * FROM authz.invited_organizations()));
CREATE POLICY organizations_delete ON organizations FOR DELETE TO authenticated, bot_installation, delegated
  USING ((namespace_id, id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY organizations_insert ON organizations FOR INSERT TO authenticated
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
        AND created_by_id = (SELECT authz.user_id()) AND (SELECT authz.acting_installation_id()) IS NULL);

GRANT SELECT, INSERT, UPDATE (state), DELETE ON memberships TO authenticated;
CREATE POLICY memberships_select ON memberships FOR SELECT TO authenticated, bot_installation
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.member_organizations())
    OR (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (user_id = (SELECT authz.user_id())
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz.capped_kinds('reader')))));
-- Members join only by founding or by accepting an invitation.
CREATE POLICY memberships_insert ON memberships FOR INSERT TO authenticated
  WITH CHECK (((organization_namespace_id, organization_id) IN (SELECT * FROM authz.founded_organizations())
      AND user_id = (SELECT authz.user_id())
      AND state = 'active'::authz.membership_state AND invitation_id IS NULL
      AND (SELECT authz.acting_installation_id()) IS NULL)
    OR ((organization_namespace_id, organization_id, invitation_namespace_id, invitation_id) IN (SELECT * FROM authz.pending_invitations())
      AND user_id = (SELECT authz.user_id())
      AND state = 'active'::authz.membership_state
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz.capped_kinds('writer')))));
CREATE POLICY memberships_update ON memberships FOR UPDATE TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')))
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY memberships_delete ON memberships FOR DELETE TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (user_id = (SELECT authz.user_id())
      AND state = 'active'::authz.membership_state
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz.capped_kinds('writer')))));

GRANT SELECT, DELETE ON invitations TO authenticated;
GRANT INSERT (namespace_id, id, organization_namespace_id, organization_id, email, expires_at, invited_by_id)
  ON invitations TO authenticated;
CREATE POLICY invitations_select ON invitations FOR SELECT TO authenticated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (email = (SELECT authz.verified_email())
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz.capped_kinds('reader')))));
CREATE POLICY invitations_insert ON invitations FOR INSERT TO authenticated
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
    AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
        AND invited_by_id = (SELECT authz.user_id()));
CREATE POLICY invitations_delete ON invitations FOR DELETE TO authenticated, bot_installation
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));

GRANT SELECT, INSERT, UPDATE (parent_namespace_id, parent_id), DELETE ON teams TO authenticated;
CREATE POLICY teams_select ON teams FOR SELECT TO authenticated, anon, bot_installation
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.member_organizations())
    OR (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY teams_insert ON teams FOR INSERT TO authenticated, bot_installation, delegated
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
    AND ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
      OR ((parent_namespace_id, parent_id) IN (SELECT * FROM authz.administered_teams())
        AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.team_admin_organizations()))));
CREATE POLICY teams_delete ON teams FOR DELETE TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY teams_update ON teams FOR UPDATE TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')))
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));

GRANT SELECT, INSERT, UPDATE (team_role), DELETE ON team_members TO authenticated;
CREATE POLICY team_members_select ON team_members FOR SELECT TO authenticated, bot_installation
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.member_organizations())
    OR (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY team_members_insert ON team_members FOR INSERT TO authenticated, bot_installation, delegated
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR ((team_namespace_id, team_id) IN (SELECT * FROM authz.administered_teams())
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.team_admin_organizations())));
CREATE POLICY team_members_update ON team_members FOR UPDATE TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (team_namespace_id, team_id) IN (SELECT * FROM authz.administered_teams()))
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (team_namespace_id, team_id) IN (SELECT * FROM authz.administered_teams()));
CREATE POLICY team_members_delete ON team_members FOR DELETE TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (team_namespace_id, team_id) IN (SELECT * FROM authz.administered_teams()));

GRANT SELECT, INSERT (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind,
    created_by_id, archived_at, writers_can_share),
  UPDATE (archived_at, writers_can_share), DELETE
  ON resources TO authenticated;
CREATE POLICY resources_select ON resources FOR SELECT TO authenticated, anon, bot_installation, delegated
  USING ((kind = 'ownable'::authz.resource_kind
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organization_resources_with('ownable', 'reader')))
    OR (kind IN ('organization'::authz.resource_kind, 'folder'::authz.resource_kind, 'project'::authz.resource_kind)
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('reader'))
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.capped_kinds('reader'))))
    OR (namespace_id, id) IN (SELECT * FROM authz.residual_read_resources('reader', true))
    OR ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.founded_organizations())
      AND (SELECT authz.acting_installation_id()) IS NULL));
CREATE POLICY resources_insert ON resources FOR INSERT TO authenticated, delegated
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
            AND created_by_id = (SELECT authz.user_id())
            AND created_by_installation_namespace_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_namespace_id())
            AND created_by_installation_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_id())
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.capped_kinds('writer'))))
    OR (kind = 'organization'::authz.resource_kind
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.founded_organizations())
      AND (SELECT authz.acting_installation_id()) IS NULL)));
CREATE POLICY resources_update ON resources FOR UPDATE TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
    OR (namespace_id, id) IN (SELECT * FROM authz.residual_read_resources('admin', true)))
  WITH CHECK ((organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
    OR (namespace_id, id) IN (SELECT * FROM authz.residual_read_resources('admin', true)));
CREATE POLICY resources_delete ON resources FOR DELETE TO authenticated, bot_installation, delegated
  USING (((organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
      OR (namespace_id, id) IN (SELECT * FROM authz.residual_read_resources('admin', true)))
    AND (kind IN ('organization'::authz.resource_kind, 'ownable'::authz.resource_kind, 'fork'::authz.resource_kind)
      OR (kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind)
        AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')))));

-- Exposes readable, unarchived resources eligible for moves by users, installations and delegated agents.
-- The index columns of both reader sets drive a bitmap scan, which the exact reader test then filters.
CREATE VIEW resource_moves WITH (check_option = cascaded, security_barrier = true) AS
SELECT namespace_id, id, kind, parent_namespace_id, parent_id, parent_kind
FROM resources
WHERE ((organization_namespace_id = ANY (ARRAY(SELECT organization.namespace_id FROM authz.organization_kinds_with('reader') organization))
      AND organization_id = ANY (ARRAY(SELECT organization.id FROM authz.organization_kinds_with('reader') organization)))
    OR (namespace_id = ANY (ARRAY(SELECT residual.namespace_id FROM authz.residual_read_resources('reader', true) residual))
      AND id = ANY (ARRAY(SELECT residual.id FROM authz.residual_read_resources('reader', true) residual))))
  AND ((organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.organization_kinds_with('reader'))
    OR (namespace_id, id) IN (SELECT * FROM authz.residual_read_resources('reader', true)))
  AND NOT archived AND NOT parent_archived
  AND (
    (kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind)
      AND ((organization_namespace_id, organization_id, parent_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
        OR (parent_namespace_id, parent_id) IN (SELECT * FROM authz.residual_read_resources('admin', true))))
    OR (kind = 'ownable'::authz.resource_kind
      AND ((organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
        OR (namespace_id, id) IN (SELECT * FROM authz.residual_read_resources('admin', true)))
      AND ((organization_namespace_id, organization_id, parent_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
        OR (parent_namespace_id, parent_id) IN (SELECT * FROM authz.residual_read_resources('writer', true))))
  );
REVOKE ALL ON TABLE resource_moves
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
ALTER VIEW resource_moves OWNER TO authz_mover;
GRANT SELECT, UPDATE (parent_namespace_id, parent_id) ON resources TO authz_mover;
GRANT SELECT, UPDATE (parent_namespace_id, parent_id) ON resource_moves TO authenticated, bot_installation, delegated;
CREATE POLICY resources_move_read ON resources FOR SELECT TO authz_mover
  USING ((SELECT authz.scope_allows('resource_moves', 'read'::authz.list_verb)));
CREATE POLICY resources_move_update ON resources FOR UPDATE TO authz_mover
  USING ((SELECT authz.scope_allows('resource_moves', 'update'::authz.list_verb)))
  WITH CHECK ((SELECT authz.scope_allows('resource_moves', 'update'::authz.list_verb)));

-- A copy record shows with the resource of its copy.
GRANT SELECT ON savepoints, proposals, revisions, submission_decisions TO authenticated;
CREATE POLICY savepoints_select ON savepoints FOR SELECT TO authenticated, anon, bot_installation, delegated
  USING ((namespace_id, id) IN (SELECT * FROM authz.residual_read_resources('reader', true)));
CREATE POLICY proposals_select ON proposals FOR SELECT TO authenticated, anon, bot_installation, delegated
  USING ((namespace_id, id) IN (SELECT * FROM authz.residual_read_resources('reader', true)));
CREATE POLICY revisions_select ON revisions FOR SELECT TO authenticated, anon, bot_installation, delegated
  USING ((namespace_id, id) IN (SELECT * FROM authz.residual_read_resources('reader', true)));
CREATE POLICY submission_decisions_select ON submission_decisions FOR SELECT TO authenticated, anon, bot_installation, delegated
  USING ((namespace_id, id) IN (SELECT * FROM authz.residual_read_resources('reader', true)));

GRANT SELECT,
  INSERT (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id,
    grantee_kind, role, expires_at),
  UPDATE (role, expires_at), DELETE
  ON grants TO authenticated;
-- The organization arm comes last, so a refused row costs no more than an admitted one.
CREATE POLICY grants_select ON grants FOR SELECT TO authenticated, anon, bot_installation, delegated
  USING ((resource_namespace_id, resource_id) IN (SELECT * FROM authz.residual_read_resources('admin', true))
    OR (resource_namespace_id, resource_id) IN (SELECT * FROM authz.writer_sharable_resources())
    OR ((grantee_namespace_id, grantee_id) IN (SELECT * FROM authz.caller_grantees())
      AND (resource_kind IN ('organization'::authz.resource_kind, 'folder'::authz.resource_kind, 'project'::authz.resource_kind,
          'ownable'::authz.resource_kind)
        OR (resource_namespace_id, resource_id) IN (SELECT * FROM authz.residual_read_resources('reader', true)))
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz.capped_kinds('reader'))))
    OR (organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin')));
CREATE POLICY grants_insert ON grants FOR INSERT TO authenticated, bot_installation, delegated
  WITH CHECK ((grantee_namespace_id, grantee_id) IN (SELECT grantee.namespace_id, grantee.id FROM grantees grantee)
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
      OR (resource_namespace_id, resource_id) IN (SELECT * FROM authz.residual_read_resources('admin', true))
      OR (role IN ('reader'::authz.role, 'writer'::authz.role)
        AND (resource_namespace_id, resource_id) IN (SELECT * FROM authz.writer_sharable_resources()))));
CREATE POLICY grants_update ON grants FOR UPDATE TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
    OR (resource_namespace_id, resource_id) IN (SELECT * FROM authz.residual_read_resources('admin', true))
    OR (role IN ('reader'::authz.role, 'writer'::authz.role)
      AND (resource_namespace_id, resource_id) IN (SELECT * FROM authz.writer_sharable_resources())))
  WITH CHECK ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
    OR (resource_namespace_id, resource_id) IN (SELECT * FROM authz.residual_read_resources('admin', true))
    OR (role IN ('reader'::authz.role, 'writer'::authz.role)
      AND (resource_namespace_id, resource_id) IN (SELECT * FROM authz.writer_sharable_resources())));
CREATE POLICY grants_delete ON grants FOR DELETE TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
    OR (resource_namespace_id, resource_id) IN (SELECT * FROM authz.residual_read_resources('admin', true))
    OR (role IN ('reader'::authz.role, 'writer'::authz.role)
      AND (resource_namespace_id, resource_id) IN (SELECT * FROM authz.writer_sharable_resources())));

GRANT SELECT,
  INSERT (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role,
    expires_at),
  UPDATE (role, expires_at), DELETE
  ON user_grants TO authenticated;
-- The organization arm comes last, so a refused row costs no more than an admitted one.
CREATE POLICY user_grants_select ON user_grants FOR SELECT TO authenticated, bot_installation
  USING ((resource_namespace_id, resource_id) IN (SELECT * FROM authz.residual_read_resources('admin', true))
    OR (resource_namespace_id, resource_id) IN (SELECT * FROM authz.writer_sharable_resources())
    OR (user_id = (SELECT authz.user_id())
      AND (resource_kind IN ('organization'::authz.resource_kind, 'folder'::authz.resource_kind, 'project'::authz.resource_kind,
          'ownable'::authz.resource_kind)
        OR (resource_namespace_id, resource_id) IN (SELECT * FROM authz.residual_read_resources('reader', true)))
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz.capped_kinds('reader'))))
    OR (organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin')));
-- A sharer grants others, never itself, so access held through a team or an audience ends with it.
CREATE POLICY user_grants_insert ON user_grants FOR INSERT TO authenticated, bot_installation, delegated
  WITH CHECK (user_id IN (SELECT person.id FROM users person)
    AND user_id IS DISTINCT FROM (SELECT authz.user_id())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
      OR (resource_namespace_id, resource_id) IN (SELECT * FROM authz.residual_read_resources('admin', true))
      OR (role IN ('reader'::authz.role, 'writer'::authz.role)
        AND (resource_namespace_id, resource_id) IN (SELECT * FROM authz.writer_sharable_resources()))));
CREATE POLICY user_grants_update ON user_grants FOR UPDATE TO authenticated, bot_installation, delegated
  USING (user_id IS DISTINCT FROM (SELECT authz.user_id())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
      OR (resource_namespace_id, resource_id) IN (SELECT * FROM authz.residual_read_resources('admin', true))
      OR (role IN ('reader'::authz.role, 'writer'::authz.role)
        AND (resource_namespace_id, resource_id) IN (SELECT * FROM authz.writer_sharable_resources()))))
  WITH CHECK (user_id IS DISTINCT FROM (SELECT authz.user_id())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
      OR (resource_namespace_id, resource_id) IN (SELECT * FROM authz.residual_read_resources('admin', true))
      OR (role IN ('reader'::authz.role, 'writer'::authz.role)
        AND (resource_namespace_id, resource_id) IN (SELECT * FROM authz.writer_sharable_resources()))));
CREATE POLICY user_grants_delete ON user_grants FOR DELETE TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
    OR (resource_namespace_id, resource_id) IN (SELECT * FROM authz.residual_read_resources('admin', true))
    OR (role IN ('reader'::authz.role, 'writer'::authz.role)
      AND (resource_namespace_id, resource_id) IN (SELECT * FROM authz.writer_sharable_resources())));

GRANT SELECT, INSERT, UPDATE (revoked_at, expires_at), DELETE ON share_links TO authenticated;
CREATE POLICY share_links_select ON share_links FOR SELECT TO authenticated, anon
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (created_by_id = (SELECT authz.user_id())
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz.capped_kinds('reader'))))
    OR ((namespace_id, id) IN (SELECT * FROM authz.link_ids())
      AND (namespace_id, id) IN (SELECT * FROM authz.caller_grantees())));
CREATE POLICY share_links_insert ON share_links FOR INSERT TO authenticated
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
    AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.member_organizations())
    AND created_by_id = (SELECT authz.user_id())
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
        IN (SELECT * FROM authz.capped_kinds('writer'))));
CREATE POLICY share_links_update ON share_links FOR UPDATE TO authenticated, bot_installation
  USING (revoked_at IS NULL
    AND ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
      OR (created_by_id = (SELECT authz.user_id())
        AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.member_organizations())
        AND ((SELECT authz.acting_installation_id()) IS NULL
          OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
            IN (SELECT * FROM authz.capped_kinds('writer'))))))
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (created_by_id = (SELECT authz.user_id())
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.member_organizations())
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz.capped_kinds('writer')))));
CREATE POLICY share_links_delete ON share_links FOR DELETE TO authenticated, bot_installation
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));

GRANT SELECT, INSERT, UPDATE (expires_at), DELETE ON user_blocks TO authenticated;
CREATE POLICY user_blocks_select ON user_blocks FOR SELECT TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (user_id = (SELECT authz.user_id())));
CREATE POLICY user_blocks_insert ON user_blocks FOR INSERT TO authenticated, bot_installation, delegated
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    AND user_id IN (SELECT person.id FROM users person));
CREATE POLICY user_blocks_update ON user_blocks FOR UPDATE TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')))
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY user_blocks_delete ON user_blocks FOR DELETE TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));

GRANT SELECT, INSERT, UPDATE (expires_at), DELETE ON installation_blocks TO authenticated;
CREATE POLICY installation_blocks_select ON installation_blocks FOR SELECT TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (installation_namespace_id = (SELECT authz.acting_installation_namespace_id())
      AND installation_id = (SELECT authz.acting_installation_id())));
CREATE POLICY installation_blocks_insert ON installation_blocks FOR INSERT TO authenticated, bot_installation, delegated
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    AND (organization_namespace_id, organization_id, installation_namespace_id, installation_id) IN (
      SELECT installation.organization_namespace_id, installation.organization_id, installation.namespace_id, installation.id
      FROM app_installations installation));
CREATE POLICY installation_blocks_update ON installation_blocks FOR UPDATE TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')))
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY installation_blocks_delete ON installation_blocks FOR DELETE TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));

GRANT SELECT, INSERT, UPDATE (name), DELETE ON apps TO authenticated;
CREATE POLICY apps_select ON apps FOR SELECT TO authenticated, anon
  USING ((namespace_id, id) IN (SELECT * FROM authz.visible_apps()));
CREATE POLICY apps_insert ON apps FOR INSERT TO authenticated
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
    AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY apps_update ON apps FOR UPDATE TO authenticated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')))
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
CREATE POLICY apps_delete ON apps FOR DELETE TO authenticated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
GRANT SELECT, DELETE ON app_installations TO authenticated;
GRANT INSERT (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, owned_namespace_id) ON app_installations TO authenticated;
CREATE POLICY app_installations_select ON app_installations FOR SELECT TO authenticated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (organization_namespace_id, organization_id) IN (SELECT * FROM authz.member_organizations()));
CREATE POLICY app_installations_insert ON app_installations FOR INSERT TO authenticated
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
    AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    AND (app_namespace_id, app_id) IN (SELECT app.namespace_id, app.id FROM apps app));
CREATE POLICY app_installations_delete ON app_installations FOR DELETE TO authenticated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));
GRANT SELECT, INSERT, DELETE ON installation_permissions TO authenticated;
CREATE POLICY installation_permissions_select ON installation_permissions FOR SELECT TO authenticated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (organization_namespace_id, organization_id) IN (SELECT * FROM authz.member_organizations()));
CREATE POLICY installation_permissions_insert ON installation_permissions FOR INSERT TO authenticated
  WITH CHECK ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    AND (organization_namespace_id, organization_id, installation_namespace_id, installation_id) IN (
      SELECT installation.organization_namespace_id, installation.organization_id, installation.namespace_id, installation.id
      FROM app_installations installation)
    AND (SELECT authz.acting_installation_id()) IS NULL);
CREATE POLICY installation_permissions_delete ON installation_permissions FOR DELETE TO authenticated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));

GRANT SELECT ON audit_events TO authenticated;
CREATE POLICY audit_events_select ON audit_events FOR SELECT TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));

GRANT SELECT ON platform_operators TO authenticated;
CREATE POLICY platform_operators_select ON platform_operators FOR SELECT TO authenticated
  USING (id = (SELECT authz.user_id())
    AND (SELECT authz.acting_installation_id()) IS NULL);
GRANT SELECT ON platform_audit_events TO authenticated;
CREATE POLICY platform_audit_events_select ON platform_audit_events FOR SELECT TO authenticated
  USING ((SELECT authz.is_platform_operator()));

CREATE POLICY resources_archived_update ON resources AS RESTRICTIVE FOR UPDATE TO authenticated, bot_installation, delegated
  USING (NOT inherits_archive);
CREATE POLICY resources_archived_delete ON resources AS RESTRICTIVE FOR DELETE TO authenticated, bot_installation, delegated
  USING (NOT inherits_archive);
CREATE POLICY resources_archived_insert ON resources AS RESTRICTIVE FOR INSERT TO authenticated, bot_installation, delegated
  WITH CHECK (NOT parent_archived);
CREATE POLICY grants_archived_insert ON grants AS RESTRICTIVE FOR INSERT TO authenticated, bot_installation, delegated
  WITH CHECK (NOT resource_archived);
CREATE POLICY grants_archived_update ON grants AS RESTRICTIVE FOR UPDATE TO authenticated, bot_installation, delegated
  USING (NOT resource_archived)
  WITH CHECK (NOT resource_archived);
CREATE POLICY grants_archived_delete ON grants AS RESTRICTIVE FOR DELETE TO authenticated, bot_installation, delegated
  USING (NOT resource_archived);

CREATE POLICY grants_blocked ON grants AS RESTRICTIVE FOR ALL TO authenticated, anon, bot_installation, delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY user_grants_archived_insert ON user_grants AS RESTRICTIVE FOR INSERT TO authenticated, bot_installation, delegated
  WITH CHECK (NOT resource_archived);
CREATE POLICY user_grants_archived_update ON user_grants AS RESTRICTIVE FOR UPDATE TO authenticated, bot_installation, delegated
  USING (NOT resource_archived)
  WITH CHECK (NOT resource_archived);
CREATE POLICY user_grants_archived_delete ON user_grants AS RESTRICTIVE FOR DELETE TO authenticated, bot_installation, delegated
  USING (NOT resource_archived);

CREATE POLICY user_grants_blocked ON user_grants AS RESTRICTIVE FOR ALL TO authenticated, bot_installation
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY organizations_blocked ON organizations AS RESTRICTIVE FOR ALL TO authenticated, anon, bot_installation, delegated
  USING (NOT ((namespace_id, id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((namespace_id, id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY memberships_blocked ON memberships AS RESTRICTIVE FOR ALL TO authenticated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY invitations_blocked ON invitations AS RESTRICTIVE FOR ALL TO authenticated, bot_installation
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY teams_blocked ON teams AS RESTRICTIVE FOR ALL TO authenticated, anon, bot_installation
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY team_members_blocked ON team_members AS RESTRICTIVE FOR ALL TO authenticated, bot_installation
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY share_links_blocked ON share_links AS RESTRICTIVE FOR ALL TO authenticated, anon, bot_installation
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
-- A blocked principal still reads its own blocks, and only an unblocked admin writes them.
CREATE POLICY user_blocks_blocked_select ON user_blocks AS RESTRICTIVE FOR SELECT TO authenticated, bot_installation, delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations()))
    OR (user_id = (SELECT authz.user_id())));
CREATE POLICY user_blocks_blocked_insert ON user_blocks AS RESTRICTIVE FOR INSERT TO authenticated, bot_installation, delegated
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY user_blocks_blocked_update ON user_blocks AS RESTRICTIVE FOR UPDATE TO authenticated, bot_installation, delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY user_blocks_blocked_delete ON user_blocks AS RESTRICTIVE FOR DELETE TO authenticated, bot_installation, delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY installation_blocks_blocked_select ON installation_blocks AS RESTRICTIVE FOR SELECT TO authenticated, bot_installation, delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations()))
    OR (installation_namespace_id = (SELECT authz.acting_installation_namespace_id())
      AND installation_id = (SELECT authz.acting_installation_id())));
CREATE POLICY installation_blocks_blocked_insert ON installation_blocks AS RESTRICTIVE FOR INSERT TO authenticated, bot_installation, delegated
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY installation_blocks_blocked_update ON installation_blocks AS RESTRICTIVE FOR UPDATE TO authenticated, bot_installation, delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY installation_blocks_blocked_delete ON installation_blocks AS RESTRICTIVE FOR DELETE TO authenticated, bot_installation, delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY apps_blocked ON apps AS RESTRICTIVE FOR ALL TO authenticated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY app_installations_blocked ON app_installations AS RESTRICTIVE FOR ALL TO authenticated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY audit_events_blocked ON audit_events AS RESTRICTIVE FOR ALL TO authenticated, bot_installation, delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
-- Events about a copy show only while the caller reads the copy, so deleting it hides them.
CREATE POLICY audit_events_copies ON audit_events AS RESTRICTIVE FOR SELECT TO authenticated, bot_installation, delegated
  USING (resource_kind IS NULL
    OR resource_kind IN ('organization'::authz.resource_kind, 'folder'::authz.resource_kind, 'project'::authz.resource_kind,
      'ownable'::authz.resource_kind)
    OR (resource_namespace_id, resource_id) IN (SELECT * FROM authz.residual_read_resources('reader', true)));
CREATE POLICY installation_permissions_blocked ON installation_permissions AS RESTRICTIVE FOR ALL TO authenticated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
