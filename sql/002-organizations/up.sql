CREATE TABLE organizations (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  kind authz.grantee_kind NOT NULL DEFAULT 'organization' CHECK (kind = 'organization'::authz.grantee_kind),
  created_by_id UUID NOT NULL,
  founded_at TIMESTAMPTZ,
  PRIMARY KEY (namespace_id, id),
  FOREIGN KEY (namespace_id, id, kind) REFERENCES grantees (namespace_id, id, kind) ON DELETE CASCADE NOT DEFERRABLE
);
COMMENT ON TABLE organizations IS 'Organization identities that scope memberships, resources and applications.';
COMMENT ON COLUMN organizations.namespace_id IS 'Namespace containing the organization grantee.';
COMMENT ON COLUMN organizations.id IS 'Organization identifier within its namespace.';
COMMENT ON COLUMN organizations.kind IS 'Constant `organization` discriminator for the grantee reference.';
COMMENT ON COLUMN organizations.created_by_id IS 'Identity of the user who created the organization.';
COMMENT ON COLUMN organizations.founded_at IS 'The founder membership writes the admin grant that stamps `founded_at`.';
-- Supports founder access checks by the creating user.
CREATE INDEX ON organizations (created_by_id);
ALTER TABLE organizations ENABLE ROW LEVEL SECURITY;
ALTER TABLE organizations FORCE ROW LEVEL SECURITY;

CREATE TABLE invitations (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  email TEXT NOT NULL CHECK (email <> '' AND length(email) <= 320 AND email LIKE '%_@_%' AND email = lower(email)),
  expires_at TIMESTAMPTZ NOT NULL,
  invited_by_id UUID NOT NULL,
  accepted_by_id UUID,
  PRIMARY KEY (namespace_id, id),
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id),
  FOREIGN KEY (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id) ON DELETE CASCADE
);
COMMENT ON TABLE invitations IS 'Email invitations to join an organization.';
COMMENT ON COLUMN invitations.namespace_id IS 'Namespace containing the invitation.';
COMMENT ON COLUMN invitations.id IS 'Invitation identifier within its namespace.';
COMMENT ON COLUMN invitations.organization_namespace_id IS 'Namespace of the organization offering membership.';
COMMENT ON COLUMN invitations.organization_id IS 'Identifier of the organization offering membership.';
COMMENT ON COLUMN invitations.email IS 'Lowercase recipient email address, limited to 320 characters.';
COMMENT ON COLUMN invitations.expires_at IS 'Time after which the invitation cannot be accepted.';
COMMENT ON COLUMN invitations.invited_by_id IS 'Identity of the user who issued the invitation.';
COMMENT ON COLUMN invitations.accepted_by_id IS 'Identity of the accepting user, absent until acceptance.';
-- Supports invitation lookups by the issuing user.
CREATE INDEX ON invitations (invited_by_id);
-- Supports unaccepted invitation lookups for organization visibility.
CREATE INDEX ON invitations (accepted_by_id);
-- Supports invitation visibility and acceptance checks by verified email.
CREATE INDEX ON invitations (email);
ALTER TABLE invitations ENABLE ROW LEVEL SECURITY;
ALTER TABLE invitations FORCE ROW LEVEL SECURITY;

CREATE TABLE memberships (
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  user_id UUID NOT NULL,
  state authz.membership_state NOT NULL,
  invitation_namespace_id UUID,
  invitation_id UUID,
  CHECK ((invitation_namespace_id IS NULL) = (invitation_id IS NULL)),
  UNIQUE (invitation_namespace_id, invitation_id),
  PRIMARY KEY (organization_namespace_id, organization_id, user_id),
  FOREIGN KEY (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
);
COMMENT ON TABLE memberships IS 'User membership and activation state within each organization.';
COMMENT ON COLUMN memberships.organization_namespace_id IS 'Namespace of the organization the user belongs to.';
COMMENT ON COLUMN memberships.organization_id IS 'Identifier of the organization the user belongs to.';
COMMENT ON COLUMN memberships.user_id IS 'Identity of the member user.';
COMMENT ON COLUMN memberships.state IS 'Membership status, either `active` or `deactivated`.';
COMMENT ON COLUMN memberships.invitation_namespace_id IS 'Namespace of the invitation associated with this membership, when present.';
COMMENT ON COLUMN memberships.invitation_id IS 'Identifier of the invitation associated with this membership, when present.';
-- Supports caller membership lookups and cascading user deletion.
CREATE INDEX ON memberships (user_id);
ALTER TABLE memberships ENABLE ROW LEVEL SECURITY;
ALTER TABLE memberships FORCE ROW LEVEL SECURITY;

CREATE TABLE teams (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  kind authz.grantee_kind NOT NULL DEFAULT 'team' CHECK (kind = 'team'::authz.grantee_kind),
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  parent_namespace_id UUID,
  parent_id UUID,
  CHECK ((parent_namespace_id IS NULL) = (parent_id IS NULL)),
  CHECK ((parent_namespace_id, parent_id) <> (namespace_id, id)),
  PRIMARY KEY (namespace_id, id),
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id),
  FOREIGN KEY (namespace_id, id, kind) REFERENCES grantees (namespace_id, id, kind) ON DELETE CASCADE NOT DEFERRABLE,
  FOREIGN KEY (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id) ON DELETE CASCADE,
  FOREIGN KEY (organization_namespace_id, organization_id, parent_namespace_id, parent_id)
    REFERENCES teams (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
COMMENT ON TABLE teams IS 'Organization teams arranged in a parent hierarchy.';
COMMENT ON COLUMN teams.namespace_id IS 'Namespace containing the team grantee.';
COMMENT ON COLUMN teams.id IS 'Team identifier within its namespace.';
COMMENT ON COLUMN teams.kind IS 'Constant `team` discriminator for the grantee reference.';
COMMENT ON COLUMN teams.organization_namespace_id IS 'Namespace of the organization containing the team.';
COMMENT ON COLUMN teams.organization_id IS 'Identifier of the organization containing the team.';
COMMENT ON COLUMN teams.parent_namespace_id IS 'Namespace of the parent team, absent for a root team.';
COMMENT ON COLUMN teams.parent_id IS 'Identifier of the parent team within the same organization.';
-- Supports child-team lookups and cascading parent deletion.
CREATE INDEX ON teams (parent_namespace_id, parent_id);
ALTER TABLE teams ENABLE ROW LEVEL SECURITY;
ALTER TABLE teams FORCE ROW LEVEL SECURITY;


CREATE TABLE team_members (
  team_namespace_id UUID NOT NULL,
  team_id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  user_id UUID NOT NULL,
  team_role authz.team_role NOT NULL,
  PRIMARY KEY (team_namespace_id, team_id, user_id),
  FOREIGN KEY (organization_namespace_id, organization_id, team_namespace_id, team_id)
    REFERENCES teams (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE,
  FOREIGN KEY (organization_namespace_id, organization_id, user_id)
    REFERENCES memberships (organization_namespace_id, organization_id, user_id) ON DELETE CASCADE
);
COMMENT ON TABLE team_members IS 'Organization members assigned a role in a team.';
COMMENT ON COLUMN team_members.team_namespace_id IS 'Namespace of the team receiving the member.';
COMMENT ON COLUMN team_members.team_id IS 'Identifier of the team receiving the member.';
COMMENT ON COLUMN team_members.organization_namespace_id IS 'Namespace of the organization shared by the team and membership.';
COMMENT ON COLUMN team_members.organization_id IS 'Identifier of the organization shared by the team and membership.';
COMMENT ON COLUMN team_members.user_id IS 'Identity of the organization member assigned to the team.';
COMMENT ON COLUMN team_members.team_role IS 'Team privilege level, either `member` or `admin`.';
-- Supports caller team lookups within active organizations and membership deletion.
CREATE INDEX ON team_members (user_id, organization_namespace_id, organization_id);
ALTER TABLE team_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE team_members FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE organizations, invitations, memberships, teams, team_members
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
