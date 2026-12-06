-- Organization identities that scope memberships, resources and applications.
CREATE TABLE organizations (
  -- Namespace containing the organization grantee.
  namespace_id UUID NOT NULL,
  -- Organization identifier within its namespace.
  id UUID NOT NULL,
  -- Constant `organization` discriminator for the grantee reference.
  kind authz.grantee_kind NOT NULL DEFAULT 'organization' CHECK (kind = 'organization'::authz.grantee_kind),
  -- Identity of the user who created the organization.
  created_by_id UUID NOT NULL,
  -- The founder membership writes the admin grant that stamps `founded_at`.
  founded_at TIMESTAMPTZ,
  PRIMARY KEY (namespace_id, id),
  FOREIGN KEY (namespace_id, id, kind) REFERENCES grantees (namespace_id, id, kind) ON DELETE CASCADE NOT DEFERRABLE
);
-- Supports founder access checks by the creating user.
CREATE INDEX ON organizations (created_by_id);
ALTER TABLE organizations ENABLE ROW LEVEL SECURITY;
ALTER TABLE organizations FORCE ROW LEVEL SECURITY;

-- Email invitations to join an organization.
CREATE TABLE invitations (
  -- Namespace containing the invitation.
  namespace_id UUID NOT NULL,
  -- Invitation identifier within its namespace.
  id UUID NOT NULL,
  -- Namespace of the organization offering membership.
  organization_namespace_id UUID NOT NULL,
  -- Identifier of the organization offering membership.
  organization_id UUID NOT NULL,
  -- Lowercase recipient email address, limited to 320 characters.
  email TEXT NOT NULL CHECK (email <> '' AND length(email) <= 320 AND email LIKE '%_@_%' AND email = lower(email)),
  -- Time after which the invitation cannot be accepted.
  expires_at TIMESTAMPTZ NOT NULL,
  -- Identity of the user who issued the invitation.
  invited_by_id UUID NOT NULL,
  -- Identity of the accepting user, absent until acceptance.
  accepted_by_id UUID,
  PRIMARY KEY (namespace_id, id),
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id),
  FOREIGN KEY (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id) ON DELETE CASCADE
);
-- Supports invitation lookups by the issuing user.
CREATE INDEX ON invitations (invited_by_id);
-- Supports unaccepted invitation lookups for organization visibility.
CREATE INDEX ON invitations (accepted_by_id);
-- Supports invitation visibility and acceptance checks by verified email.
CREATE INDEX ON invitations (email);
ALTER TABLE invitations ENABLE ROW LEVEL SECURITY;
ALTER TABLE invitations FORCE ROW LEVEL SECURITY;

-- User membership and activation state within each organization.
CREATE TABLE memberships (
  -- Namespace of the organization the user belongs to.
  organization_namespace_id UUID NOT NULL,
  -- Identifier of the organization the user belongs to.
  organization_id UUID NOT NULL,
  -- Identity of the member user.
  user_id UUID NOT NULL,
  -- Membership status, either `active` or `deactivated`.
  state authz.membership_state NOT NULL,
  -- Namespace of the invitation associated with this membership, when present.
  invitation_namespace_id UUID,
  -- Identifier of the invitation associated with this membership, when present.
  invitation_id UUID,
  CHECK ((invitation_namespace_id IS NULL) = (invitation_id IS NULL)),
  UNIQUE (invitation_namespace_id, invitation_id),
  PRIMARY KEY (organization_namespace_id, organization_id, user_id),
  FOREIGN KEY (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
);
-- Supports caller membership lookups and cascading user deletion.
CREATE INDEX ON memberships (user_id);
ALTER TABLE memberships ENABLE ROW LEVEL SECURITY;
ALTER TABLE memberships FORCE ROW LEVEL SECURITY;

-- Organization teams arranged in a parent hierarchy.
CREATE TABLE teams (
  -- Namespace containing the team grantee.
  namespace_id UUID NOT NULL,
  -- Team identifier within its namespace.
  id UUID NOT NULL,
  -- Constant `team` discriminator for the grantee reference.
  kind authz.grantee_kind NOT NULL DEFAULT 'team' CHECK (kind = 'team'::authz.grantee_kind),
  -- Namespace of the organization containing the team.
  organization_namespace_id UUID NOT NULL,
  -- Identifier of the organization containing the team.
  organization_id UUID NOT NULL,
  -- Namespace of the parent team, absent for a root team.
  parent_namespace_id UUID,
  -- Identifier of the parent team within the same organization.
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
-- Supports child-team lookups and cascading parent deletion.
CREATE INDEX ON teams (parent_namespace_id, parent_id);
ALTER TABLE teams ENABLE ROW LEVEL SECURITY;
ALTER TABLE teams FORCE ROW LEVEL SECURITY;


-- Organization members assigned a role in a team.
CREATE TABLE team_members (
  -- Namespace of the team receiving the member.
  team_namespace_id UUID NOT NULL,
  -- Identifier of the team receiving the member.
  team_id UUID NOT NULL,
  -- Namespace of the organization shared by the team and membership.
  organization_namespace_id UUID NOT NULL,
  -- Identifier of the organization shared by the team and membership.
  organization_id UUID NOT NULL,
  -- Identity of the organization member assigned to the team.
  user_id UUID NOT NULL,
  -- Team privilege level, either `member` or `admin`.
  team_role authz.team_role NOT NULL,
  PRIMARY KEY (organization_namespace_id, organization_id, team_namespace_id, team_id, user_id),
  FOREIGN KEY (organization_namespace_id, organization_id, team_namespace_id, team_id)
    REFERENCES teams (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE,
  FOREIGN KEY (organization_namespace_id, organization_id, user_id)
    REFERENCES memberships (organization_namespace_id, organization_id, user_id) ON DELETE CASCADE
);
-- Supports caller team lookups within active organizations and membership deletion.
CREATE INDEX ON team_members (user_id, organization_namespace_id, organization_id);
ALTER TABLE team_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE team_members FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE organizations, invitations, memberships, teams, team_members
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
