CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE bot_installation NOLOGIN;
CREATE ROLE bot NOLOGIN;
CREATE ROLE delegated NOLOGIN;
CREATE ROLE app_registrar NOLOGIN;
CREATE ROLE identity_writer NOLOGIN;
CREATE ROLE authz_owner NOLOGIN BYPASSRLS;
CREATE ROLE authz_writer NOLOGIN BYPASSRLS;
CREATE ROLE authz_freezer NOLOGIN BYPASSRLS;
CREATE ROLE account_service NOLOGIN;
CREATE ROLE enrolment_service NOLOGIN;
CREATE ROLE account_auditor NOLOGIN;
CREATE ROLE abuse_service NOLOGIN;
CREATE ROLE claim_service NOLOGIN;

CREATE SCHEMA authz;
REVOKE ALL ON SCHEMA authz FROM PUBLIC;
GRANT USAGE ON SCHEMA authz TO anon, authenticated, bot_installation, bot, delegated, authz_owner, identity_writer, app_registrar;

-- Ordered access levels for resource grants and installation role ceilings.
CREATE TYPE authz.role AS ENUM ('reader', 'writer', 'admin');
-- Resource hierarchy categories, the live kinds `organization` to `ownable` followed by the kinds of an ownable's copies.
CREATE TYPE authz.resource_kind AS ENUM ('organization', 'folder', 'project', 'ownable', 'fork', 'savepoint', 'submission', 'proposal', 'revision');
-- Principal categories used by grantee identities and resource grants.
CREATE TYPE authz.grantee_kind AS ENUM ('user', 'installation', 'team', 'organization', 'everyone', 'signed_in', 'link');
-- Activation states of user memberships in organizations.
CREATE TYPE authz.membership_state AS ENUM ('active', 'deactivated');
-- Membership and administration roles assigned within teams.
CREATE TYPE authz.team_role AS ENUM ('member', 'admin');
-- Row change operations recorded in organization and platform audit events.
CREATE TYPE authz.audit_operation AS ENUM ('INSERT', 'UPDATE', 'DELETE');
-- Table operations requested by application access lists and checked by scope helpers.
CREATE TYPE authz.list_verb AS ENUM ('read', 'insert', 'update', 'delete', 'propose');

CREATE TABLE namespaces (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  reserved BOOLEAN NOT NULL DEFAULT false,
  CHECK (reserved = (id = 'bc3cf2e2-768c-4af9-bf86-65f23378a212'::uuid))
);
COMMENT ON TABLE namespaces IS 'Holds no reference to its owner, which names it through `owned_namespace_id`, so a namespace outlives its owner.';
COMMENT ON COLUMN namespaces.id IS 'Randomly generated namespace identifier.';
COMMENT ON COLUMN namespaces.reserved IS 'Whether this is the fixed namespace for public audiences.';
-- Enforces a single reserved namespace for public audiences.
CREATE UNIQUE INDEX ON namespaces (reserved) WHERE reserved;
ALTER TABLE namespaces ENABLE ROW LEVEL SECURITY;
ALTER TABLE namespaces FORCE ROW LEVEL SECURITY;
INSERT INTO namespaces (id, reserved) VALUES ('bc3cf2e2-768c-4af9-bf86-65f23378a212', true);

CREATE TABLE grantees (
  namespace_id UUID NOT NULL REFERENCES namespaces (id),
  id UUID NOT NULL,
  kind authz.grantee_kind NOT NULL CHECK (kind <> 'user'::authz.grantee_kind),
  PRIMARY KEY (namespace_id, id),
  UNIQUE (namespace_id, id, kind),
  CHECK ((kind IN ('everyone'::authz.grantee_kind, 'signed_in'::authz.grantee_kind)) = (namespace_id = 'bc3cf2e2-768c-4af9-bf86-65f23378a212'::uuid))
);
COMMENT ON TABLE grantees IS 'The two audiences hold the reserved namespace, which no client creates in.';
COMMENT ON COLUMN grantees.namespace_id IS 'Namespace containing the grantee identity.';
COMMENT ON COLUMN grantees.id IS 'Grantee identifier within its namespace.';
COMMENT ON COLUMN grantees.kind IS 'Principal category excluding individual users.';
ALTER TABLE grantees ENABLE ROW LEVEL SECURITY;
ALTER TABLE grantees FORCE ROW LEVEL SECURITY;

-- Enforces one grantee per public audience and supports audience grant lookups.
CREATE UNIQUE INDEX ON grantees (kind) WHERE kind IN ('everyone', 'signed_in');
INSERT INTO grantees (namespace_id, id, kind) VALUES
  ('bc3cf2e2-768c-4af9-bf86-65f23378a212', gen_random_uuid(), 'everyone'),
  ('bc3cf2e2-768c-4af9-bf86-65f23378a212', gen_random_uuid(), 'signed_in');

CREATE TABLE users (
  id UUID NOT NULL,
  owned_namespace_id UUID NOT NULL UNIQUE DEFAULT gen_random_uuid(),
  agent_share_percent INTEGER NOT NULL DEFAULT 50 CHECK (agent_share_percent BETWEEN 0 AND 100),
  PRIMARY KEY (id),
  FOREIGN KEY (owned_namespace_id) REFERENCES namespaces (id) DEFERRABLE INITIALLY DEFERRED
);
COMMENT ON TABLE users IS '`owned_namespace_id` is the namespace the user creates in, never the namespace of its own identity.';
COMMENT ON COLUMN users.id IS 'User identity shared by memberships and individual grants.';
COMMENT ON COLUMN users.owned_namespace_id IS 'Exclusive namespace in which this user creates objects.';
COMMENT ON COLUMN users.agent_share_percent IS 'Percentage of the user''s allowance reserved for agents, from 0 to 100.';
ALTER TABLE users ENABLE ROW LEVEL SECURITY;
ALTER TABLE users FORCE ROW LEVEL SECURITY;

CREATE TABLE platform_operators (
  id UUID NOT NULL,
  PRIMARY KEY (id),
  FOREIGN KEY (id) REFERENCES users (id) ON DELETE CASCADE
);
COMMENT ON TABLE platform_operators IS 'Users authorized to administer the platform.';
COMMENT ON COLUMN platform_operators.id IS 'Identity of the user holding platform operator privileges.';
ALTER TABLE platform_operators ENABLE ROW LEVEL SECURITY;
ALTER TABLE platform_operators FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE namespaces, grantees, users, platform_operators
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;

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
  email TEXT NOT NULL CHECK (length(email) <= 320 AND email LIKE '%_@_%' AND email = lower(email)),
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
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;

CREATE TABLE resources (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  kind authz.resource_kind NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  parent_namespace_id UUID,
  parent_id UUID,
  parent_kind authz.resource_kind,
  created_by_id UUID,
  created_by_installation_namespace_id UUID,
  created_by_installation_id UUID,
  archived_at TIMESTAMPTZ,
  parent_archived BOOLEAN NOT NULL DEFAULT FALSE,
  inherits_archive BOOLEAN NOT NULL DEFAULT FALSE,
  archived BOOLEAN GENERATED ALWAYS AS (archived_at IS NOT NULL OR inherits_archive) STORED NOT NULL,
  writers_can_share BOOLEAN NOT NULL DEFAULT FALSE,
  PRIMARY KEY (namespace_id, id),
  -- Root keys of owned rows name their root's kind through this key.
  UNIQUE (namespace_id, id, kind),
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id),
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id, kind),
  UNIQUE (namespace_id, id, archived),
  -- Extension schemas carry a resource's organization and archive in one key through these.
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id, archived),
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id, kind, archived),
  -- Extension schemas pin their copy of a resource's parent through this key, so moving the resource rewrites the copy.
  UNIQUE (namespace_id, id, parent_namespace_id, parent_id),
  -- Extension schemas naming another resource with its parent use this key, so one of another organization fails like a missing one.
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id, parent_namespace_id, parent_id),
  CHECK ((parent_namespace_id IS NULL) = (parent_id IS NULL)),
  CHECK ((parent_namespace_id, parent_id) <> (namespace_id, id)),
  CHECK ((kind = 'organization'::authz.resource_kind) = ((namespace_id, id) = (organization_namespace_id, organization_id))),
  CHECK ((kind = 'organization'::authz.resource_kind) = (parent_id IS NULL)),
  CHECK ((kind = 'organization'::authz.resource_kind) = (parent_kind IS NULL)),
  CHECK (
    kind = 'organization'::authz.resource_kind
    OR (kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind) AND parent_kind IN ('organization'::authz.resource_kind, 'folder'::authz.resource_kind))
    OR (kind = 'ownable'::authz.resource_kind AND parent_kind = 'project'::authz.resource_kind)
    OR (kind IN ('fork'::authz.resource_kind, 'revision'::authz.resource_kind) AND parent_kind = 'ownable'::authz.resource_kind)
    OR (kind IN ('savepoint'::authz.resource_kind, 'submission'::authz.resource_kind) AND parent_kind = 'fork'::authz.resource_kind)
    OR (kind = 'proposal'::authz.resource_kind AND parent_kind = 'submission'::authz.resource_kind)
  ),
  CHECK ((created_by_installation_namespace_id IS NULL) = (created_by_installation_id IS NULL)),
  CHECK ((kind IN ('ownable'::authz.resource_kind, 'fork'::authz.resource_kind)) = (created_by_id IS NOT NULL OR created_by_installation_id IS NOT NULL)),
  CHECK (inherits_archive = parent_archived),
  CHECK (kind <> 'organization'::authz.resource_kind OR NOT parent_archived),
  FOREIGN KEY (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id) ON DELETE CASCADE,
  CONSTRAINT resources_parent_fkey
    FOREIGN KEY (organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE,
  -- Checked at commit, as an archive cascades to a descendant along more than one path. Deletion follows resources_parent_fkey.
  CONSTRAINT resources_parent_archive_fkey
    FOREIGN KEY (parent_namespace_id, parent_id, parent_archived)
    REFERENCES resources (namespace_id, id, archived) ON UPDATE CASCADE DEFERRABLE INITIALLY DEFERRED
);
COMMENT ON TABLE resources IS 'Hierarchical authorization resources with organization scope and inherited archive state.';
COMMENT ON COLUMN resources.namespace_id IS 'Namespace containing the resource.';
COMMENT ON COLUMN resources.id IS 'Resource identifier within its namespace.';
COMMENT ON COLUMN resources.kind IS 'Resource category, a live kind or a copy kind of an ownable.';
COMMENT ON COLUMN resources.organization_namespace_id IS 'Namespace of the organization containing the resource.';
COMMENT ON COLUMN resources.organization_id IS 'Identifier of the organization containing the resource.';
COMMENT ON COLUMN resources.parent_namespace_id IS 'Namespace of the parent resource, absent for organizations.';
COMMENT ON COLUMN resources.parent_id IS 'Identifier of the parent resource within the same organization.';
COMMENT ON COLUMN resources.parent_kind IS 'Parent category used to constrain the resource hierarchy.';
COMMENT ON COLUMN resources.created_by_id IS 'Identity of the user who created an ownable or a fork, absent when an installation created it alone.';
COMMENT ON COLUMN resources.created_by_installation_namespace_id IS 'Namespace of the installation that created an ownable or a fork, alone or acting for the user.';
COMMENT ON COLUMN resources.created_by_installation_id IS 'Identifier of the installation that created an ownable or a fork, alone or acting for the user.';
COMMENT ON COLUMN resources.archived_at IS 'Time of direct archival, absent when the resource is not directly archived.';
COMMENT ON COLUMN resources.parent_archived IS 'Parent archive state maintained through cascading updates.';
COMMENT ON COLUMN resources.inherits_archive IS 'Whether archival is inherited, constrained to match the parent archive state.';
COMMENT ON COLUMN resources.archived IS 'Generated effective archive state combining direct and inherited archival.';
COMMENT ON COLUMN resources.writers_can_share IS 'Whether writers may share this resource.';
-- Supports descendant access traversal by kind and cascading parent archival and deletion.
CREATE INDEX ON resources (parent_namespace_id, parent_id, kind);
-- Supports the sharable children of the containers a writer reaches.
CREATE INDEX ON resources (parent_namespace_id, parent_id) WHERE writers_can_share;
-- Supports ownable lookups by the creating user.
CREATE INDEX ON resources (created_by_id);
-- Supports ownable lookups by the creating installation.
CREATE INDEX ON resources (created_by_installation_namespace_id, created_by_installation_id);
-- Supports finding the copies under a live root, a fork or a submission.
CREATE INDEX ON resources (kind, parent_namespace_id, parent_id)
  WHERE kind IN ('fork'::authz.resource_kind, 'savepoint'::authz.resource_kind, 'submission'::authz.resource_kind,
    'proposal'::authz.resource_kind, 'revision'::authz.resource_kind);
-- Supports finding the revisions in an organization.
CREATE INDEX ON resources (organization_namespace_id, organization_id) INCLUDE (namespace_id, id)
  WHERE kind = 'revision'::authz.resource_kind;
-- Supports resource lookups for writer-authorized sharing.
CREATE INDEX ON resources (namespace_id, id) WHERE writers_can_share;
-- Supports the sharable resources of a writer's organizations.
CREATE INDEX ON resources (organization_namespace_id, organization_id) WHERE writers_can_share;
ALTER TABLE resources ENABLE ROW LEVEL SECURITY;
ALTER TABLE resources FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE resources
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;

CREATE TABLE savepoints (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  kind authz.resource_kind GENERATED ALWAYS AS ('savepoint'::authz.resource_kind) STORED NOT NULL,
  fork_namespace_id UUID NOT NULL,
  fork_id UUID NOT NULL,
  number BIGINT NOT NULL CHECK (number > 0),
  PRIMARY KEY (namespace_id, id),
  UNIQUE (fork_namespace_id, fork_id, number),
  -- Proposals check through this key that their savepoint belongs to their submission's fork.
  UNIQUE (namespace_id, id, fork_namespace_id, fork_id),
  FOREIGN KEY (namespace_id, id, kind) REFERENCES resources (namespace_id, id, kind) ON DELETE CASCADE,
  FOREIGN KEY (namespace_id, id, fork_namespace_id, fork_id)
    REFERENCES resources (namespace_id, id, parent_namespace_id, parent_id) ON DELETE CASCADE
);
COMMENT ON TABLE savepoints IS 'Order of the base savepoints frozen for a fork, the highest numbered being its base.';
COMMENT ON COLUMN savepoints.namespace_id IS 'Namespace of the savepoint resource.';
COMMENT ON COLUMN savepoints.id IS 'Identifier of the savepoint resource within its namespace.';
COMMENT ON COLUMN savepoints.kind IS 'Resource category of the savepoint, always `savepoint`.';
COMMENT ON COLUMN savepoints.fork_namespace_id IS 'Namespace of the fork the savepoint sits under.';
COMMENT ON COLUMN savepoints.fork_id IS 'Identifier of the fork the savepoint sits under.';
COMMENT ON COLUMN savepoints.number IS 'Position of the savepoint among its fork''s savepoints, starting at one.';
ALTER TABLE savepoints ENABLE ROW LEVEL SECURITY;
ALTER TABLE savepoints FORCE ROW LEVEL SECURITY;

CREATE TABLE proposals (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  kind authz.resource_kind GENERATED ALWAYS AS ('proposal'::authz.resource_kind) STORED NOT NULL,
  submission_namespace_id UUID NOT NULL,
  submission_id UUID NOT NULL,
  fork_namespace_id UUID NOT NULL,
  fork_id UUID NOT NULL,
  number BIGINT NOT NULL CHECK (number > 0),
  savepoint_namespace_id UUID NOT NULL,
  savepoint_id UUID NOT NULL,
  PRIMARY KEY (namespace_id, id),
  UNIQUE (submission_namespace_id, submission_id, number),
  FOREIGN KEY (namespace_id, id, kind) REFERENCES resources (namespace_id, id, kind) ON DELETE CASCADE,
  FOREIGN KEY (namespace_id, id, submission_namespace_id, submission_id)
    REFERENCES resources (namespace_id, id, parent_namespace_id, parent_id) ON DELETE CASCADE,
  FOREIGN KEY (submission_namespace_id, submission_id, fork_namespace_id, fork_id)
    REFERENCES resources (namespace_id, id, parent_namespace_id, parent_id) ON DELETE CASCADE,
  -- Keeps a savepoint while a proposal names it.
  FOREIGN KEY (savepoint_namespace_id, savepoint_id, fork_namespace_id, fork_id)
    REFERENCES savepoints (namespace_id, id, fork_namespace_id, fork_id)
);
COMMENT ON TABLE proposals IS 'Order of the frozen copies submitted for review under a submission, the highest numbered being the one under review.';
COMMENT ON COLUMN proposals.namespace_id IS 'Namespace of the proposal resource.';
COMMENT ON COLUMN proposals.id IS 'Identifier of the proposal resource within its namespace.';
COMMENT ON COLUMN proposals.kind IS 'Resource category of the proposal, always `proposal`.';
COMMENT ON COLUMN proposals.submission_namespace_id IS 'Namespace of the submission the proposal sits under.';
COMMENT ON COLUMN proposals.submission_id IS 'Identifier of the submission the proposal sits under.';
COMMENT ON COLUMN proposals.fork_namespace_id IS 'Namespace of the fork the submission sits under.';
COMMENT ON COLUMN proposals.fork_id IS 'Identifier of the fork the submission sits under.';
COMMENT ON COLUMN proposals.number IS 'Position of the proposal among its submission''s proposals, starting at one.';
COMMENT ON COLUMN proposals.savepoint_namespace_id IS 'Namespace of the savepoint the proposal was taken against.';
COMMENT ON COLUMN proposals.savepoint_id IS 'Identifier of the savepoint the proposal was taken against.';
-- Supports the foreign key keeping a savepoint while a proposal names it.
CREATE INDEX ON proposals (savepoint_namespace_id, savepoint_id, fork_namespace_id, fork_id);
ALTER TABLE proposals ENABLE ROW LEVEL SECURITY;
ALTER TABLE proposals FORCE ROW LEVEL SECURITY;

CREATE TABLE revisions (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  kind authz.resource_kind GENERATED ALWAYS AS ('revision'::authz.resource_kind) STORED NOT NULL,
  root_namespace_id UUID NOT NULL,
  root_id UUID NOT NULL,
  number BIGINT NOT NULL CHECK (number > 0),
  PRIMARY KEY (namespace_id, id),
  UNIQUE (root_namespace_id, root_id, number),
  FOREIGN KEY (namespace_id, id, kind) REFERENCES resources (namespace_id, id, kind) ON DELETE CASCADE,
  FOREIGN KEY (namespace_id, id, root_namespace_id, root_id)
    REFERENCES resources (namespace_id, id, parent_namespace_id, parent_id) ON DELETE CASCADE
);
COMMENT ON TABLE revisions IS 'Order of the published copies of a live root, the highest numbered being the newest.';
COMMENT ON COLUMN revisions.namespace_id IS 'Namespace of the revision resource.';
COMMENT ON COLUMN revisions.id IS 'Identifier of the revision resource within its namespace.';
COMMENT ON COLUMN revisions.kind IS 'Resource category of the revision, always `revision`.';
COMMENT ON COLUMN revisions.root_namespace_id IS 'Namespace of the live root the revision was published from.';
COMMENT ON COLUMN revisions.root_id IS 'Identifier of the live root the revision was published from.';
COMMENT ON COLUMN revisions.number IS 'Position of the revision among its live root''s revisions, starting at one.';
ALTER TABLE revisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE revisions FORCE ROW LEVEL SECURITY;

-- How a submission was closed.
CREATE TYPE authz.submission_outcome AS ENUM ('accepted', 'dismissed', 'withdrawn');

CREATE TABLE submission_decisions (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  kind authz.resource_kind GENERATED ALWAYS AS ('submission'::authz.resource_kind) STORED NOT NULL,
  outcome authz.submission_outcome NOT NULL,
  decided_by_id UUID,
  decided_by_installation_namespace_id UUID,
  decided_by_installation_id UUID,
  decided_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  proposal_namespace_id UUID NOT NULL,
  proposal_id UUID NOT NULL,
  PRIMARY KEY (namespace_id, id),
  CHECK ((decided_by_installation_namespace_id IS NULL) = (decided_by_installation_id IS NULL)),
  CHECK (decided_by_id IS NOT NULL OR decided_by_installation_id IS NOT NULL),
  FOREIGN KEY (namespace_id, id, kind) REFERENCES resources (namespace_id, id, kind) ON DELETE CASCADE
);
COMMENT ON TABLE submission_decisions IS 'The closing decision of a submission, absent while the submission is open.';
COMMENT ON COLUMN submission_decisions.namespace_id IS 'Namespace of the decided submission.';
COMMENT ON COLUMN submission_decisions.id IS 'Identifier of the decided submission.';
COMMENT ON COLUMN submission_decisions.kind IS 'Resource category of the decided submission, always `submission`.';
COMMENT ON COLUMN submission_decisions.outcome IS 'How the submission was closed, one of `accepted`, `dismissed` or `withdrawn`.';
COMMENT ON COLUMN submission_decisions.decided_by_id IS 'Identity of the user who decided, absent when an installation decided alone.';
COMMENT ON COLUMN submission_decisions.decided_by_installation_namespace_id IS 'Namespace of the installation that decided, alone or acting for the user.';
COMMENT ON COLUMN submission_decisions.decided_by_installation_id IS 'Identifier of the installation that decided, alone or acting for the user.';
COMMENT ON COLUMN submission_decisions.decided_at IS 'Time of the decision.';
COMMENT ON COLUMN submission_decisions.proposal_namespace_id IS 'Namespace of the proposal the decision was taken on, which closing deletes.';
COMMENT ON COLUMN submission_decisions.proposal_id IS 'Identifier of the proposal the decision was taken on, which closing deletes.';
ALTER TABLE submission_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE submission_decisions FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE savepoints, proposals, revisions, submission_decisions
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;

CREATE TABLE grants (
  resource_namespace_id UUID NOT NULL,
  resource_id UUID NOT NULL,
  resource_kind authz.resource_kind NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  grantee_namespace_id UUID NOT NULL,
  grantee_id UUID NOT NULL,
  grantee_kind authz.grantee_kind NOT NULL,
  role authz.role NOT NULL,
  expires_at TIMESTAMPTZ,
  resource_archived BOOLEAN NOT NULL DEFAULT FALSE,
  PRIMARY KEY (resource_namespace_id, resource_id, grantee_namespace_id, grantee_id),
  CONSTRAINT grants_resource_fkey
    FOREIGN KEY (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE,
  CONSTRAINT grants_resource_archive_fkey
    FOREIGN KEY (resource_namespace_id, resource_id, resource_archived)
    REFERENCES resources (namespace_id, id, archived) ON UPDATE CASCADE DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (grantee_namespace_id, grantee_id, grantee_kind) REFERENCES grantees (namespace_id, id, kind) ON DELETE CASCADE,
  CHECK (grantee_kind NOT IN ('everyone'::authz.grantee_kind, 'signed_in'::authz.grantee_kind, 'link'::authz.grantee_kind) OR role < 'admin'::authz.role)
);
COMMENT ON TABLE grants IS 'Resource roles assigned to non-user grantees.';
COMMENT ON COLUMN grants.resource_namespace_id IS 'Namespace of the resource covered by the grant.';
COMMENT ON COLUMN grants.resource_id IS 'Identifier of the resource covered by the grant.';
COMMENT ON COLUMN grants.resource_kind IS 'Kind of the resource covered by the grant.';
COMMENT ON COLUMN grants.organization_namespace_id IS 'Namespace of the organization containing the granted resource.';
COMMENT ON COLUMN grants.organization_id IS 'Identifier of the organization containing the granted resource.';
COMMENT ON COLUMN grants.grantee_namespace_id IS 'Namespace of the principal receiving the grant.';
COMMENT ON COLUMN grants.grantee_id IS 'Identifier of the principal receiving the grant.';
COMMENT ON COLUMN grants.grantee_kind IS 'Grantee category used to restrict audience and link privileges.';
COMMENT ON COLUMN grants.role IS 'Granted access level, one of `reader`, `writer` or `admin`.';
COMMENT ON COLUMN grants.expires_at IS 'Grant expiration time, absent for an indefinite grant.';
COMMENT ON COLUMN grants.resource_archived IS 'Resource archive state maintained through cascading updates.';
-- Supports caller grantee access checks and cascading grantee deletion.
CREATE INDEX ON grants (grantee_namespace_id, grantee_id);
-- Supports the organization grants of a caller grantee.
CREATE INDEX ON grants (grantee_namespace_id, grantee_id) WHERE resource_kind = 'organization';
ALTER TABLE grants ENABLE ROW LEVEL SECURITY;
ALTER TABLE grants FORCE ROW LEVEL SECURITY;

CREATE TABLE user_grants (
  resource_namespace_id UUID NOT NULL,
  resource_id UUID NOT NULL,
  resource_kind authz.resource_kind NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  role authz.role NOT NULL,
  expires_at TIMESTAMPTZ,
  resource_archived BOOLEAN NOT NULL DEFAULT FALSE,
  PRIMARY KEY (resource_namespace_id, resource_id, user_id),
  CONSTRAINT user_grants_resource_fkey
    FOREIGN KEY (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE,
  CONSTRAINT user_grants_resource_archive_fkey
    FOREIGN KEY (resource_namespace_id, resource_id, resource_archived)
    REFERENCES resources (namespace_id, id, archived) ON UPDATE CASCADE DEFERRABLE INITIALLY DEFERRED
);
COMMENT ON TABLE user_grants IS 'Resource roles granted directly to individual users.';
COMMENT ON COLUMN user_grants.resource_namespace_id IS 'Namespace of the resource covered by the user grant.';
COMMENT ON COLUMN user_grants.resource_id IS 'Identifier of the resource covered by the user grant.';
COMMENT ON COLUMN user_grants.resource_kind IS 'Kind of the resource covered by the user grant.';
COMMENT ON COLUMN user_grants.organization_namespace_id IS 'Namespace of the organization containing the granted resource.';
COMMENT ON COLUMN user_grants.organization_id IS 'Identifier of the organization containing the granted resource.';
COMMENT ON COLUMN user_grants.user_id IS 'Identity of the user receiving access.';
COMMENT ON COLUMN user_grants.role IS 'User access level, one of `reader`, `writer` or `admin`.';
COMMENT ON COLUMN user_grants.expires_at IS 'User grant expiration time, absent for indefinite access.';
COMMENT ON COLUMN user_grants.resource_archived IS 'Resource archive state maintained through cascading updates.';
-- Supports direct user access checks and cascading user deletion.
CREATE INDEX ON user_grants (user_id);
-- Supports a user's organization grants.
CREATE INDEX ON user_grants (user_id) WHERE resource_kind = 'organization';
ALTER TABLE user_grants ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_grants FORCE ROW LEVEL SECURITY;

CREATE TABLE share_links (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  kind authz.grantee_kind GENERATED ALWAYS AS ('link') STORED NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  expires_at TIMESTAMPTZ,
  revoked_at TIMESTAMPTZ,
  created_by_id UUID NOT NULL,
  PRIMARY KEY (namespace_id, id),
  FOREIGN KEY (namespace_id, id, kind) REFERENCES grantees (namespace_id, id, kind) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id) ON DELETE CASCADE
);
COMMENT ON TABLE share_links IS 'Revocable share-link identities used as grant recipients.';
COMMENT ON COLUMN share_links.namespace_id IS 'Namespace containing the share-link grantee.';
COMMENT ON COLUMN share_links.id IS 'Share-link identifier within its namespace.';
COMMENT ON COLUMN share_links.kind IS 'Generated `link` discriminator for the grantee reference.';
COMMENT ON COLUMN share_links.organization_namespace_id IS 'Namespace of the organization containing the share link.';
COMMENT ON COLUMN share_links.organization_id IS 'Identifier of the organization containing the share link.';
COMMENT ON COLUMN share_links.expires_at IS 'Link expiration time, absent for a link without an expiration.';
COMMENT ON COLUMN share_links.revoked_at IS 'Time of link revocation, absent while unrevoked.';
COMMENT ON COLUMN share_links.created_by_id IS 'Identity of the user who created the share link.';
-- Supports organization-admin link access and cascading organization deletion.
CREATE INDEX ON share_links (organization_namespace_id, organization_id);
-- Supports creator visibility and revocation of share links.
CREATE INDEX ON share_links (created_by_id);
ALTER TABLE share_links ENABLE ROW LEVEL SECURITY;
ALTER TABLE share_links FORCE ROW LEVEL SECURITY;

CREATE TABLE user_blocks (
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  user_id UUID NOT NULL,
  expires_at TIMESTAMPTZ,
  PRIMARY KEY (organization_namespace_id, organization_id, user_id)
);
COMMENT ON TABLE user_blocks IS 'Organization-specific access blocks for user identities.';
COMMENT ON COLUMN user_blocks.organization_namespace_id IS 'Namespace of the organization applying the user block.';
COMMENT ON COLUMN user_blocks.organization_id IS 'Identifier of the organization applying the user block.';
COMMENT ON COLUMN user_blocks.user_id IS 'Identity of the blocked user.';
COMMENT ON COLUMN user_blocks.expires_at IS 'User block expiration time, absent for an indefinite block.';
-- Supports caller block lookups across organizations.
CREATE INDEX ON user_blocks (user_id);
ALTER TABLE user_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_blocks FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE grants, user_grants, share_links, user_blocks
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;

CREATE TABLE apps (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  name TEXT NOT NULL CHECK (name <> '' AND length(name) <= 200),
  public_key BYTEA CHECK (octet_length(public_key) = 32),
  listed BOOLEAN NOT NULL DEFAULT FALSE,
  PRIMARY KEY (namespace_id, id),
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id),
  FOREIGN KEY (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id) ON DELETE CASCADE
);
COMMENT ON TABLE apps IS 'Registered applications owned by organizations.';
COMMENT ON COLUMN apps.namespace_id IS 'Namespace containing the application.';
COMMENT ON COLUMN apps.id IS 'Application identifier within its namespace.';
COMMENT ON COLUMN apps.organization_namespace_id IS 'Namespace of the organization owning the application.';
COMMENT ON COLUMN apps.organization_id IS 'Identifier of the organization owning the application.';
COMMENT ON COLUMN apps.name IS 'Nonempty application name, limited to 200 characters.';
COMMENT ON COLUMN apps.public_key IS 'Optional 32-byte application public key.';
COMMENT ON COLUMN apps.listed IS 'Whether the application is visible to signed-in and anonymous callers.';
ALTER TABLE apps ENABLE ROW LEVEL SECURITY;
ALTER TABLE apps FORCE ROW LEVEL SECURITY;

CREATE TABLE app_wake_endpoints (
  app_namespace_id UUID NOT NULL,
  app_id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  wake_url TEXT NOT NULL CHECK ((wake_url ~ '^https://[^[:space:]/?#]+') AND length(wake_url) <= 2048),
  PRIMARY KEY (app_namespace_id, app_id),
  FOREIGN KEY (organization_namespace_id, organization_id, app_namespace_id, app_id)
    REFERENCES apps (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
COMMENT ON TABLE app_wake_endpoints IS 'Application wake endpoints associated with their owning organizations.';
COMMENT ON COLUMN app_wake_endpoints.app_namespace_id IS 'Namespace of the application to wake.';
COMMENT ON COLUMN app_wake_endpoints.app_id IS 'Identifier of the application to wake.';
COMMENT ON COLUMN app_wake_endpoints.organization_namespace_id IS 'Namespace of the organization owning the endpoint''s application.';
COMMENT ON COLUMN app_wake_endpoints.organization_id IS 'Identifier of the organization owning the endpoint''s application.';
COMMENT ON COLUMN app_wake_endpoints.wake_url IS 'HTTPS wake endpoint address, limited to 2048 characters.';
-- Supports endpoint lookups by owning organization and cascading application deletion.
CREATE INDEX ON app_wake_endpoints (organization_namespace_id, organization_id, app_namespace_id, app_id);
ALTER TABLE app_wake_endpoints ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_wake_endpoints FORCE ROW LEVEL SECURITY;

CREATE TABLE app_registration_codes (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  app_namespace_id UUID NOT NULL,
  app_id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  code_hash BYTEA NOT NULL UNIQUE CHECK (octet_length(code_hash) = 32),
  created_by_id UUID NOT NULL,
  expires_at TIMESTAMPTZ NOT NULL,
  PRIMARY KEY (namespace_id, id),
  FOREIGN KEY (organization_namespace_id, organization_id, app_namespace_id, app_id)
    REFERENCES apps (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
COMMENT ON TABLE app_registration_codes IS 'Expiring hashed codes for application registration.';
COMMENT ON COLUMN app_registration_codes.namespace_id IS 'Namespace containing the registration code.';
COMMENT ON COLUMN app_registration_codes.id IS 'Registration code identifier within its namespace.';
COMMENT ON COLUMN app_registration_codes.app_namespace_id IS 'Namespace of the application being registered.';
COMMENT ON COLUMN app_registration_codes.app_id IS 'Identifier of the application being registered.';
COMMENT ON COLUMN app_registration_codes.organization_namespace_id IS 'Namespace of the organization owning the registering application.';
COMMENT ON COLUMN app_registration_codes.organization_id IS 'Identifier of the organization owning the registering application.';
COMMENT ON COLUMN app_registration_codes.code_hash IS 'SHA-256 hash of the registration code, which alone names the row at redemption.';
COMMENT ON COLUMN app_registration_codes.created_by_id IS 'Identity of the user who issued the registration code.';
COMMENT ON COLUMN app_registration_codes.expires_at IS 'Code expiration time by the issuing client''s clock, required to fall within one hour of validation with five minutes of leeway for clock skew.';
-- Supports registration-code cleanup when the owning application is deleted.
CREATE INDEX ON app_registration_codes (organization_namespace_id, organization_id, app_namespace_id, app_id);
-- Supports registration-code visibility for the issuing user.
CREATE INDEX ON app_registration_codes (created_by_id);
ALTER TABLE app_registration_codes ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_registration_codes FORCE ROW LEVEL SECURITY;

CREATE TABLE app_list_versions (
  app_namespace_id UUID NOT NULL,
  app_id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  version BIGINT NOT NULL CHECK (version > 0),
  PRIMARY KEY (app_namespace_id, app_id, version),
  UNIQUE (organization_namespace_id, organization_id, app_namespace_id, app_id, version),
  FOREIGN KEY (organization_namespace_id, organization_id, app_namespace_id, app_id)
    REFERENCES apps (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
COMMENT ON TABLE app_list_versions IS 'Published versions of an application''s table access list.';
COMMENT ON COLUMN app_list_versions.app_namespace_id IS 'Namespace of the application publishing the list.';
COMMENT ON COLUMN app_list_versions.app_id IS 'Identifier of the application publishing the list.';
COMMENT ON COLUMN app_list_versions.organization_namespace_id IS 'Namespace of the organization owning the publishing application.';
COMMENT ON COLUMN app_list_versions.organization_id IS 'Identifier of the organization owning the publishing application.';
COMMENT ON COLUMN app_list_versions.version IS 'Positive version number identifying this application''s access list.';
ALTER TABLE app_list_versions ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_list_versions FORCE ROW LEVEL SECURITY;

CREATE TABLE app_list_entries (
  app_namespace_id UUID NOT NULL,
  app_id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  version BIGINT NOT NULL,
  table_name TEXT NOT NULL CHECK ((table_name ~ '^[a-z_][a-z0-9_]*$') AND length(table_name) <= 63),
  verb authz.list_verb NOT NULL,
  optional BOOLEAN NOT NULL,
  PRIMARY KEY (app_namespace_id, app_id, version, table_name, verb),
  FOREIGN KEY (organization_namespace_id, organization_id, app_namespace_id, app_id, version)
    REFERENCES app_list_versions (organization_namespace_id, organization_id, app_namespace_id, app_id, version) ON DELETE CASCADE
);
COMMENT ON TABLE app_list_entries IS 'Requested table operations within a published application access list.';
COMMENT ON COLUMN app_list_entries.app_namespace_id IS 'Namespace of the application requesting table access.';
COMMENT ON COLUMN app_list_entries.app_id IS 'Identifier of the application requesting table access.';
COMMENT ON COLUMN app_list_entries.organization_namespace_id IS 'Namespace of the organization owning the requesting application.';
COMMENT ON COLUMN app_list_entries.organization_id IS 'Identifier of the organization owning the requesting application.';
COMMENT ON COLUMN app_list_entries.version IS 'Published access-list version containing this entry.';
COMMENT ON COLUMN app_list_entries.table_name IS 'Lowercase table identifier covered by the entry, limited to 63 characters.';
COMMENT ON COLUMN app_list_entries.verb IS 'Requested operation, one of `read`, `insert`, `update` or `delete`.';
COMMENT ON COLUMN app_list_entries.optional IS 'Whether table access requires optional acceptance by the installation.';
-- Supports access-list entry cleanup when a published version is deleted.
CREATE INDEX ON app_list_entries (organization_namespace_id, organization_id, app_namespace_id, app_id, version);
ALTER TABLE app_list_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_list_entries FORCE ROW LEVEL SECURITY;

CREATE TABLE app_installations (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  kind authz.grantee_kind GENERATED ALWAYS AS ('installation') STORED NOT NULL,
  app_namespace_id UUID NOT NULL,
  app_id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  owned_namespace_id UUID NOT NULL UNIQUE DEFAULT gen_random_uuid(),
  accepted_version BIGINT NOT NULL,
  PRIMARY KEY (namespace_id, id),
  UNIQUE (organization_namespace_id, organization_id, namespace_id, id),
  FOREIGN KEY (app_namespace_id, app_id, accepted_version) REFERENCES app_list_versions (app_namespace_id, app_id, version) ON DELETE CASCADE,
  FOREIGN KEY (namespace_id, id, kind) REFERENCES grantees (namespace_id, id, kind) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (organization_namespace_id, organization_id) REFERENCES organizations (namespace_id, id) ON DELETE CASCADE,
  FOREIGN KEY (owned_namespace_id) REFERENCES namespaces (id) DEFERRABLE INITIALLY DEFERRED
);
COMMENT ON TABLE app_installations IS '`owned_namespace_id` is the namespace the installation creates in when it acts alone.';
COMMENT ON COLUMN app_installations.namespace_id IS 'Namespace containing the installation grantee.';
COMMENT ON COLUMN app_installations.id IS 'Installation identifier within its namespace.';
COMMENT ON COLUMN app_installations.kind IS 'Generated `installation` discriminator for the grantee reference.';
COMMENT ON COLUMN app_installations.app_namespace_id IS 'Namespace of the installed application.';
COMMENT ON COLUMN app_installations.app_id IS 'Identifier of the installed application.';
COMMENT ON COLUMN app_installations.organization_namespace_id IS 'Namespace of the organization hosting the installation.';
COMMENT ON COLUMN app_installations.organization_id IS 'Identifier of the organization hosting the installation.';
COMMENT ON COLUMN app_installations.owned_namespace_id IS 'Exclusive namespace in which the installation creates objects when acting alone.';
COMMENT ON COLUMN app_installations.accepted_version IS 'Published application access-list version accepted by the installation.';
-- Supports installation lookups by application and cascading access-list version deletion.
CREATE INDEX ON app_installations (app_namespace_id, app_id, accepted_version);
ALTER TABLE app_installations ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_installations FORCE ROW LEVEL SECURITY;

CREATE TABLE installation_permissions (
  installation_namespace_id UUID NOT NULL,
  installation_id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  kind authz.resource_kind NOT NULL,
  max_role authz.role NOT NULL,
  PRIMARY KEY (installation_namespace_id, installation_id, kind),
  CHECK (kind IN ('organization'::authz.resource_kind, 'folder'::authz.resource_kind, 'project'::authz.resource_kind, 'ownable'::authz.resource_kind)),
  FOREIGN KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
    REFERENCES app_installations (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
COMMENT ON TABLE installation_permissions IS 'Per-resource-category ceilings on installation access roles.';
COMMENT ON COLUMN installation_permissions.installation_namespace_id IS 'Namespace of the installation whose access is capped.';
COMMENT ON COLUMN installation_permissions.installation_id IS 'Identifier of the installation whose access is capped.';
COMMENT ON COLUMN installation_permissions.organization_namespace_id IS 'Namespace of the organization hosting the capped installation.';
COMMENT ON COLUMN installation_permissions.organization_id IS 'Identifier of the organization hosting the capped installation.';
COMMENT ON COLUMN installation_permissions.kind IS 'Live resource category to which the role ceiling applies, which an ownable''s copies share.';
COMMENT ON COLUMN installation_permissions.max_role IS 'Highest permitted access level, one of `reader`, `writer` or `admin`.';
ALTER TABLE installation_permissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE installation_permissions FORCE ROW LEVEL SECURITY;

CREATE TABLE installation_blocks (
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  installation_namespace_id UUID NOT NULL,
  installation_id UUID NOT NULL,
  expires_at TIMESTAMPTZ,
  PRIMARY KEY (installation_namespace_id, installation_id),
  FOREIGN KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
    REFERENCES app_installations (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
COMMENT ON TABLE installation_blocks IS 'Organization access blocks for installed applications.';
COMMENT ON COLUMN installation_blocks.organization_namespace_id IS 'Namespace of the organization blocking the installation.';
COMMENT ON COLUMN installation_blocks.organization_id IS 'Identifier of the organization blocking the installation.';
COMMENT ON COLUMN installation_blocks.installation_namespace_id IS 'Namespace of the blocked installation.';
COMMENT ON COLUMN installation_blocks.installation_id IS 'Identifier of the blocked installation.';
COMMENT ON COLUMN installation_blocks.expires_at IS 'Installation block expiration time, absent for an indefinite block.';
ALTER TABLE installation_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE installation_blocks FORCE ROW LEVEL SECURITY;

CREATE TABLE installation_optional_tables (
  installation_namespace_id UUID NOT NULL,
  installation_id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  table_name TEXT NOT NULL CHECK ((table_name ~ '^[a-z_][a-z0-9_]*$') AND length(table_name) <= 63),
  PRIMARY KEY (installation_namespace_id, installation_id, table_name),
  FOREIGN KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
    REFERENCES app_installations (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
COMMENT ON TABLE installation_optional_tables IS 'Optional application tables explicitly accepted by an installation.';
COMMENT ON COLUMN installation_optional_tables.installation_namespace_id IS 'Namespace of the installation accepting optional access.';
COMMENT ON COLUMN installation_optional_tables.installation_id IS 'Identifier of the installation accepting optional access.';
COMMENT ON COLUMN installation_optional_tables.organization_namespace_id IS 'Namespace of the organization hosting the accepting installation.';
COMMENT ON COLUMN installation_optional_tables.organization_id IS 'Identifier of the organization hosting the accepting installation.';
COMMENT ON COLUMN installation_optional_tables.table_name IS 'Accepted optional table identifier from the installation''s access-list version.';
ALTER TABLE installation_optional_tables ENABLE ROW LEVEL SECURITY;
ALTER TABLE installation_optional_tables FORCE ROW LEVEL SECURITY;

CREATE TABLE agent_consents (
  user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  installation_namespace_id UUID NOT NULL,
  installation_id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  expires_at TIMESTAMPTZ,
  allowance_percent INTEGER CHECK (allowance_percent BETWEEN 0 AND 100),
  PRIMARY KEY (user_id, installation_namespace_id, installation_id),
  FOREIGN KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
    REFERENCES app_installations (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE
);
COMMENT ON TABLE agent_consents IS 'User consent for installations to act as delegated agents.';
COMMENT ON COLUMN agent_consents.user_id IS 'Identity of the user granting consent.';
COMMENT ON COLUMN agent_consents.installation_namespace_id IS 'Namespace of the installation receiving consent.';
COMMENT ON COLUMN agent_consents.installation_id IS 'Identifier of the installation receiving consent.';
COMMENT ON COLUMN agent_consents.organization_namespace_id IS 'Namespace of the organization hosting the consented installation.';
COMMENT ON COLUMN agent_consents.organization_id IS 'Identifier of the organization hosting the consented installation.';
COMMENT ON COLUMN agent_consents.expires_at IS 'Consent expiration time, absent for indefinite consent.';
COMMENT ON COLUMN agent_consents.allowance_percent IS 'Optional percentage of the user''s agent allowance allocated to this installation.';
-- Supports consent cleanup when the receiving installation is deleted.
CREATE INDEX ON agent_consents (organization_namespace_id, organization_id, installation_namespace_id, installation_id);
ALTER TABLE agent_consents ENABLE ROW LEVEL SECURITY;
ALTER TABLE agent_consents FORCE ROW LEVEL SECURITY;

CREATE TABLE app_blocks (
  app_namespace_id UUID NOT NULL,
  app_id UUID NOT NULL,
  expires_at TIMESTAMPTZ,
  PRIMARY KEY (app_namespace_id, app_id)
);
COMMENT ON TABLE app_blocks IS 'Platform access blocks for registered application identities.';
COMMENT ON COLUMN app_blocks.app_namespace_id IS 'Namespace of the blocked application.';
COMMENT ON COLUMN app_blocks.app_id IS 'Identifier of the blocked application.';
COMMENT ON COLUMN app_blocks.expires_at IS 'Application block expiration time, absent for an indefinite block.';
ALTER TABLE app_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_blocks FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE apps, app_wake_endpoints, app_registration_codes, app_list_versions, app_list_entries,
  app_installations, installation_permissions, installation_blocks, installation_optional_tables, agent_consents, app_blocks
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;

CREATE TABLE audit_events (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  at TIMESTAMPTZ NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  actor_id UUID,
  installation_namespace_id UUID,
  installation_id UUID,
  resource_namespace_id UUID,
  resource_id UUID,
  resource_kind authz.resource_kind,
  table_name TEXT NOT NULL CHECK (table_name <> '' AND length(table_name) <= 63),
  operation authz.audit_operation NOT NULL,
  old_row JSONB,
  new_row JSONB,
  CHECK ((installation_namespace_id IS NULL) = (installation_id IS NULL)),
  CHECK ((resource_namespace_id IS NULL) = (resource_id IS NULL) AND (resource_id IS NULL) = (resource_kind IS NULL)),
  CHECK ((operation = 'INSERT'::authz.audit_operation) = (old_row IS NULL) AND (operation = 'DELETE'::authz.audit_operation) = (new_row IS NULL))
);
COMMENT ON TABLE audit_events IS 'No foreign keys, so the record outlives the rows, principals and organizations it names.';
COMMENT ON COLUMN audit_events.id IS 'Database-generated identifier for the organization audit event.';
COMMENT ON COLUMN audit_events.at IS 'Time at which the audited change occurred.';
COMMENT ON COLUMN audit_events.organization_namespace_id IS 'Namespace of the organization associated with the change.';
COMMENT ON COLUMN audit_events.organization_id IS 'Identifier of the organization associated with the change.';
COMMENT ON COLUMN audit_events.actor_id IS 'User identity associated with the change, when present.';
COMMENT ON COLUMN audit_events.installation_namespace_id IS 'Namespace of the acting installation, when present.';
COMMENT ON COLUMN audit_events.installation_id IS 'Identifier of the acting installation, when present.';
COMMENT ON COLUMN audit_events.resource_namespace_id IS 'Namespace of the resource the change concerns, absent when it concerns none.';
COMMENT ON COLUMN audit_events.resource_id IS 'Identifier of the resource the change concerns, absent when it concerns none.';
COMMENT ON COLUMN audit_events.resource_kind IS 'Category of the resource the change concerns, absent when it concerns none.';
COMMENT ON COLUMN audit_events.table_name IS 'Name of the changed table, limited to 63 characters.';
COMMENT ON COLUMN audit_events.operation IS 'Recorded operation, one of `INSERT`, `UPDATE` or `DELETE`.';
COMMENT ON COLUMN audit_events.old_row IS 'Row contents before the change, absent for an `INSERT`.';
COMMENT ON COLUMN audit_events.new_row IS 'Row contents after the change, absent for a `DELETE`.';
-- Supports chronological audit queries within an organization.
CREATE INDEX ON audit_events (organization_namespace_id, organization_id, at);
ALTER TABLE audit_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit_events FORCE ROW LEVEL SECURITY;

CREATE TABLE platform_audit_events (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  at TIMESTAMPTZ NOT NULL,
  actor_id UUID,
  installation_namespace_id UUID,
  installation_id UUID,
  table_name TEXT NOT NULL CHECK (table_name <> '' AND length(table_name) <= 63),
  operation authz.audit_operation NOT NULL,
  old_row JSONB,
  new_row JSONB,
  CHECK ((installation_namespace_id IS NULL) = (installation_id IS NULL)),
  CHECK ((operation = 'INSERT'::authz.audit_operation) = (old_row IS NULL) AND (operation = 'DELETE'::authz.audit_operation) = (new_row IS NULL))
);
COMMENT ON TABLE platform_audit_events IS 'Changes to users, organizations and platform operators, which no organization can hold, since deleting an organization removes its admins.';
COMMENT ON COLUMN platform_audit_events.id IS 'Database-generated identifier for the platform audit event.';
COMMENT ON COLUMN platform_audit_events.at IS 'Time at which the audited platform change occurred.';
COMMENT ON COLUMN platform_audit_events.actor_id IS 'User identity associated with the platform change, when present.';
COMMENT ON COLUMN platform_audit_events.installation_namespace_id IS 'Namespace of the installation acting on the platform, when present.';
COMMENT ON COLUMN platform_audit_events.installation_id IS 'Identifier of the installation acting on the platform, when present.';
COMMENT ON COLUMN platform_audit_events.table_name IS 'Name of the changed platform table, limited to 63 characters.';
COMMENT ON COLUMN platform_audit_events.operation IS 'Recorded platform operation, one of `INSERT`, `UPDATE` or `DELETE`.';
COMMENT ON COLUMN platform_audit_events.old_row IS 'Platform row contents before the change, absent for an `INSERT`.';
COMMENT ON COLUMN platform_audit_events.new_row IS 'Platform row contents after the change, absent for a `DELETE`.';
-- Supports chronological platform audit queries.
CREATE INDEX ON platform_audit_events (at);
ALTER TABLE platform_audit_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE platform_audit_events FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE audit_events, platform_audit_events
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
REVOKE ALL ON SEQUENCE audit_events_id_seq, platform_audit_events_id_seq
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;

CREATE SCHEMA authz_private;
REVOKE ALL ON SCHEMA authz_private FROM PUBLIC;
GRANT USAGE ON SCHEMA authz_private TO authz_owner;

-- Checks the requested table operation against the supplied caller kind's bot list for policy helpers.
-- A list with an entry that is no lowercase identifier, a colon and a verb allows nothing. A space or a wrong first
-- character of an entry becomes '!', and then each colon, verb and comma becomes a space, so a well-formed list leaves
-- its leading comma alone once the characters of its names and the spaces are trimmed.
CREATE FUNCTION authz_private.list_allows(caller_kind TEXT, table_name TEXT, verb authz.list_verb) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT caller_kind NOT IN ('bot', 'bot_installation', 'delegated')
    OR coalesce(
      rtrim(
        replace(replace(replace(replace(replace(
          replace(replace(replace(replace(replace(replace(
            replace(replace(replace(replace(replace(replace(
              ',' || current_setting('app.bot_list', true) || ',',
              ' ', '!'), ',:', '!'), ',0', '!'), ',1', '!'), ',2', '!'), ',3', '!'),
            ',4', '!'), ',5', '!'), ',6', '!'), ',7', '!'), ',8', '!'), ',9', '!'),
          ':read,', ' '), ':insert,', ' '), ':update,', ' '), ':delete,', ' '), ':propose,', ' '),
        'abcdefghijklmnopqrstuvwxyz0123456789_ ') = ','
      AND (table_name || ':' || verb::TEXT) = ANY(string_to_array(current_setting('app.bot_list', true), ',')),
      FALSE)
$$;
ALTER FUNCTION authz_private.list_allows(TEXT, TEXT, authz.list_verb) OWNER TO authz_owner;
REVOKE EXECUTE ON FUNCTION authz_private.list_allows(TEXT, TEXT, authz.list_verb) FROM PUBLIC;

ALTER DEFAULT PRIVILEGES REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
ALTER DEFAULT PRIVILEGES FOR ROLE authz_owner REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;

GRANT SELECT ON grantees, users, platform_operators, organizations, memberships, invitations, teams, team_members,
  share_links, resources, grants, user_grants, user_blocks, installation_blocks, app_installations, installation_permissions TO authz_owner;
GRANT SELECT ON namespaces, proposals TO authz_owner;

-- Reads the active role for authorization wrappers.
CREATE FUNCTION authz.caller_kind() RETURNS TEXT
LANGUAGE sql STABLE SET search_path = pg_catalog, pg_temp AS $$
  SELECT current_setting('role')
$$;
ALTER FUNCTION authz.caller_kind() OWNER TO authz_owner;

-- Reads the request's user identity for authorization helpers and the identity writer.
CREATE FUNCTION authz.caller_id() RETURNS UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT NULLIF(current_setting('app.user_id', true), '')::uuid
$$;

-- Returns the request user only for authenticated and delegated callers used by policy helpers.
CREATE FUNCTION authz_private.user_id(caller_kind TEXT) RETURNS UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT CASE WHEN caller_kind IN ('authenticated', 'delegated')
    THEN authz.caller_id() END
$$;
ALTER FUNCTION authz_private.user_id(TEXT) OWNER TO authz_owner;

-- A request names its installation by both settings or by neither.
CREATE FUNCTION authz.acting_installation(OUT namespace_id UUID, OUT id UUID) RETURNS RECORD
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  namespace_id := NULLIF(current_setting('app.installation_namespace_id', true), '')::UUID;
  id := NULLIF(current_setting('app.installation_id', true), '')::UUID;
  IF (namespace_id IS NULL) <> (id IS NULL) THEN
    RAISE EXCEPTION 'incomplete installation identity' USING ERRCODE = '22023';
  END IF;
END
$$;

-- Extracts the validated installation identifier for authorization helpers.
CREATE FUNCTION authz.acting_installation_id() RETURNS UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT id FROM authz.acting_installation()
$$;

-- Extracts the validated installation namespace for authorization helpers.
CREATE FUNCTION authz.acting_installation_namespace_id() RETURNS UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT CASE WHEN id IS NOT NULL THEN namespace_id END FROM authz.acting_installation()
$$;

-- Reads the request's app namespace for app policies and registration.
CREATE FUNCTION authz.acting_app_namespace_id() RETURNS UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT NULLIF(current_setting('app.app_namespace_id', true), '')::UUID
$$;
ALTER FUNCTION authz.acting_app_namespace_id() OWNER TO authz_owner;

-- Reads the request's app identifier for app policies and registration.
CREATE FUNCTION authz.acting_app_id() RETURNS UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT NULLIF(current_setting('app.app_id', true), '')::UUID
$$;
ALTER FUNCTION authz.acting_app_id() OWNER TO authz_owner;

-- A JSON array of objects, each naming one link by `namespace_id` and `id` together. An object missing either names no
-- link, since a pair holding NULL matches no row.
CREATE FUNCTION authz.link_ids() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT link.namespace_id, link.id
  FROM jsonb_to_recordset(NULLIF(current_setting('app.link_ids', true), '')::jsonb) AS link (namespace_id uuid, id uuid)
$$;

-- Normalizes the request's verified email for invitation policies and acceptance.
CREATE FUNCTION authz.verified_email() RETURNS TEXT
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT lower(NULLIF(current_setting('app.verified_email', true), ''))
$$;

-- Supplies the depth limit for team and resource tree checks.
CREATE FUNCTION authz.max_tree_depth() RETURNS INTEGER
LANGUAGE sql IMMUTABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT 20
$$;

-- Finds live user and installation blocks for helpers evaluating the supplied caller kind.
CREATE FUNCTION authz_private.blocking_organizations(caller_kind TEXT) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT block.organization_namespace_id, block.organization_id FROM public.user_blocks block
  WHERE block.user_id = (SELECT authz_private.user_id(caller_kind))
    AND (block.expires_at IS NULL OR block.expires_at > now())
  UNION
  SELECT block.organization_namespace_id, block.organization_id FROM public.installation_blocks block
  WHERE block.installation_namespace_id = (SELECT authz.acting_installation_namespace_id())
    AND block.installation_id = (SELECT authz.acting_installation_id())
    AND (block.expires_at IS NULL OR block.expires_at > now())
$$;

-- The present user's namespace, or the installation's when it acts alone and its organization does not block it, so a
-- user owning none creates nowhere.
CREATE FUNCTION authz_private.caller_namespace(caller_kind TEXT) RETURNS SETOF UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT person.owned_namespace_id FROM public.users person
  WHERE person.id = (SELECT authz_private.user_id(caller_kind))
  UNION ALL
  SELECT installation.owned_namespace_id FROM public.app_installations installation
  WHERE installation.namespace_id = (SELECT authz.acting_installation_namespace_id())
    AND installation.id = (SELECT authz.acting_installation_id())
    AND caller_kind = 'bot_installation'
    AND NOT ((installation.organization_namespace_id, installation.organization_id)
      IN (SELECT * FROM authz_private.blocking_organizations(caller_kind)))
$$;

-- Finds unblocked installation permissions meeting the requested role for resource access helpers.
-- A permission names only live kinds, and one on ownables covers their copies.
CREATE FUNCTION authz_private.capped_kinds(caller_kind TEXT, min_role authz.role)
RETURNS TABLE (organization_namespace_id UUID, organization_id UUID, kind authz.resource_kind)
LANGUAGE sql STABLE STRICT SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT permission.organization_namespace_id, permission.organization_id, permission.kind
  FROM public.installation_permissions permission
  WHERE permission.installation_namespace_id = (SELECT authz.acting_installation_namespace_id())
    AND permission.installation_id = (SELECT authz.acting_installation_id())
    AND permission.max_role >= min_role
    AND NOT ((permission.organization_namespace_id, permission.organization_id)
      IN (SELECT * FROM authz_private.blocking_organizations(caller_kind)))
  UNION ALL
  SELECT permission.organization_namespace_id, permission.organization_id, copies.kind
  FROM public.installation_permissions permission
  CROSS JOIN (VALUES ('fork'::authz.resource_kind), ('savepoint'::authz.resource_kind), ('submission'::authz.resource_kind),
    ('proposal'::authz.resource_kind), ('revision'::authz.resource_kind)) copies (kind)
  WHERE permission.installation_namespace_id = (SELECT authz.acting_installation_namespace_id())
    AND permission.installation_id = (SELECT authz.acting_installation_id())
    AND permission.kind = 'ownable'::authz.resource_kind
    AND permission.max_role >= min_role
    AND NOT ((permission.organization_namespace_id, permission.organization_id)
      IN (SELECT * FROM authz_private.blocking_organizations(caller_kind)))
$$;

-- Finds active memberships within installation caps and blocks for the supplied caller kind.
CREATE FUNCTION authz_private.member_organizations(caller_kind TEXT) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT membership.organization_namespace_id, membership.organization_id FROM public.memberships membership
  WHERE membership.user_id = (SELECT authz_private.user_id(caller_kind)) AND membership.state = 'active'::authz.membership_state
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (membership.organization_namespace_id, membership.organization_id, 'organization'::authz.resource_kind)
        IN (SELECT * FROM authz_private.capped_kinds(caller_kind, 'reader')))
    AND NOT ((membership.organization_namespace_id, membership.organization_id)
      IN (SELECT * FROM authz_private.blocking_organizations(caller_kind)))
$$;

-- Finds the organizations where the caller's membership is deactivated, for excluding their user grants.
CREATE FUNCTION authz_private.deactivated_organizations(caller_kind TEXT) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT membership.organization_namespace_id, membership.organization_id FROM public.memberships membership
  WHERE membership.user_id = (SELECT authz_private.user_id(caller_kind)) AND membership.state = 'deactivated'::authz.membership_state
$$;

-- Collects eligible audiences, links, memberships and ancestor teams for grant evaluation.
-- Hash and merge joins are off so the parent step probes the team key, since the planner otherwise reads every child team on each step.
CREATE FUNCTION authz_private.caller_grantees(caller_kind TEXT) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp SET enable_hashjoin = off SET enable_mergejoin = off AS $$
  WITH RECURSIVE reached (namespace_id, id) AS (
    SELECT grantee.namespace_id, grantee.id FROM public.grantees grantee
    WHERE grantee.namespace_id = (SELECT authz.acting_installation_namespace_id())
      AND grantee.id = (SELECT authz.acting_installation_id()) AND grantee.kind = 'installation'::authz.grantee_kind
      AND caller_kind = 'bot_installation'
    UNION
    SELECT grantee.namespace_id, grantee.id FROM public.grantees grantee
    WHERE grantee.kind = 'everyone'::authz.grantee_kind AND caller_kind IN ('anon', 'authenticated', 'delegated')
    UNION
    SELECT grantee.namespace_id, grantee.id FROM public.grantees grantee
    WHERE grantee.kind = 'signed_in'::authz.grantee_kind
      AND caller_kind IN ('authenticated', 'delegated') AND (SELECT authz_private.user_id(caller_kind)) IS NOT NULL
    UNION
    SELECT organization.namespace_id, organization.id FROM authz_private.member_organizations(caller_kind) organization
    UNION
    SELECT member.team_namespace_id, member.team_id FROM public.team_members member
    WHERE member.user_id = (SELECT authz_private.user_id(caller_kind))
      AND (member.organization_namespace_id, member.organization_id) IN (SELECT * FROM authz_private.member_organizations(caller_kind))
    UNION
    SELECT link.namespace_id, link.id FROM public.share_links link
    WHERE (link.namespace_id, link.id) IN (SELECT * FROM authz.link_ids())
      AND caller_kind IN ('anon', 'authenticated')
      AND link.revoked_at IS NULL AND (link.expires_at IS NULL OR link.expires_at > now())
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (link.organization_namespace_id, link.organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz_private.capped_kinds(caller_kind, 'reader')))
      AND NOT ((link.organization_namespace_id, link.organization_id) IN (SELECT * FROM authz_private.blocking_organizations(caller_kind)))
    UNION
    SELECT team.parent_namespace_id, team.parent_id FROM public.teams team
    JOIN reached ON team.namespace_id = reached.namespace_id AND team.id = reached.id
    WHERE team.parent_id IS NOT NULL
  )
  SELECT reached.namespace_id, reached.id FROM reached
$$;

-- With audiences false, grants to everyone, signed_in and links are left out.
CREATE FUNCTION authz_private.granted_resources(caller_kind TEXT, min_role authz.role, audiences BOOLEAN) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT permission.resource_namespace_id, permission.resource_id FROM public.grants permission
  WHERE (SELECT authz_private.list_allows(caller_kind, 'resources', 'read'::authz.list_verb))
    AND (permission.grantee_namespace_id, permission.grantee_id) IN (SELECT * FROM authz_private.caller_grantees(caller_kind))
    AND (audiences OR permission.grantee_kind NOT IN ('everyone'::authz.grantee_kind, 'signed_in'::authz.grantee_kind, 'link'::authz.grantee_kind))
    AND permission.role >= min_role AND (permission.expires_at IS NULL OR permission.expires_at > now())
    AND NOT ((permission.organization_namespace_id, permission.organization_id)
      IN (SELECT * FROM authz_private.blocking_organizations(caller_kind)))
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (permission.organization_namespace_id, permission.organization_id, 'organization'::authz.resource_kind)
        IN (SELECT * FROM authz_private.capped_kinds(caller_kind, 'reader')))
  UNION
  SELECT permission.resource_namespace_id, permission.resource_id FROM public.user_grants permission
  WHERE (SELECT authz_private.list_allows(caller_kind, 'resources', 'read'::authz.list_verb))
    AND permission.user_id = (SELECT authz_private.user_id(caller_kind))
    AND permission.role >= min_role AND (permission.expires_at IS NULL OR permission.expires_at > now())
    AND NOT ((permission.organization_namespace_id, permission.organization_id)
      IN (SELECT * FROM authz_private.blocking_organizations(caller_kind)))
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (permission.organization_namespace_id, permission.organization_id, 'organization'::authz.resource_kind)
        IN (SELECT * FROM authz_private.capped_kinds(caller_kind, 'reader')))
    AND NOT ((permission.organization_namespace_id, permission.organization_id)
      IN (SELECT * FROM authz_private.deactivated_organizations(caller_kind)))
$$;

-- The organizations whose own resource `granted_resources` returns, read through the organization grant indexes.
CREATE FUNCTION authz_private.organization_grants(caller_kind TEXT, min_role authz.role, audiences BOOLEAN) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT permission.organization_namespace_id, permission.organization_id FROM public.grants permission
  WHERE permission.resource_kind = 'organization'::authz.resource_kind
    AND (SELECT authz_private.list_allows(caller_kind, 'resources', 'read'::authz.list_verb))
    AND (permission.grantee_namespace_id, permission.grantee_id) IN (SELECT * FROM authz_private.caller_grantees(caller_kind))
    AND (audiences OR permission.grantee_kind NOT IN ('everyone'::authz.grantee_kind, 'signed_in'::authz.grantee_kind, 'link'::authz.grantee_kind))
    AND permission.role >= min_role AND (permission.expires_at IS NULL OR permission.expires_at > now())
    AND NOT ((permission.organization_namespace_id, permission.organization_id)
      IN (SELECT * FROM authz_private.blocking_organizations(caller_kind)))
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (permission.organization_namespace_id, permission.organization_id, 'organization'::authz.resource_kind)
        IN (SELECT * FROM authz_private.capped_kinds(caller_kind, 'reader')))
  UNION
  SELECT permission.organization_namespace_id, permission.organization_id FROM public.user_grants permission
  WHERE permission.resource_kind = 'organization'::authz.resource_kind
    AND (SELECT authz_private.list_allows(caller_kind, 'resources', 'read'::authz.list_verb))
    AND permission.user_id = (SELECT authz_private.user_id(caller_kind))
    AND permission.role >= min_role AND (permission.expires_at IS NULL OR permission.expires_at > now())
    AND NOT ((permission.organization_namespace_id, permission.organization_id)
      IN (SELECT * FROM authz_private.blocking_organizations(caller_kind)))
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (permission.organization_namespace_id, permission.organization_id, 'organization'::authz.resource_kind)
        IN (SELECT * FROM authz_private.capped_kinds(caller_kind, 'reader')))
    AND NOT ((permission.organization_namespace_id, permission.organization_id)
      IN (SELECT * FROM authz_private.deactivated_organizations(caller_kind)))
$$;

-- Traverses granted containers outside the organizations granted at min_role, which the organization arm covers, and their folder or project descendants for residual access checks.
-- Granted forks and submissions come along from every organization, since no organization grant reaches a copy.
CREATE FUNCTION authz_private.residual_read_containers(caller_kind TEXT, min_role authz.role, audiences BOOLEAN) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  WITH RECURSIVE containers (namespace_id, id) AS (
    SELECT resource.namespace_id, resource.id FROM public.resources resource
    WHERE (resource.namespace_id, resource.id) IN (SELECT * FROM authz_private.granted_resources(caller_kind, min_role, audiences))
      AND (resource.kind IN ('fork'::authz.resource_kind, 'submission'::authz.resource_kind)
        OR (resource.kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind, 'ownable'::authz.resource_kind)
          AND NOT ((resource.organization_namespace_id, resource.organization_id)
            IN (SELECT * FROM authz_private.organization_grants(caller_kind, min_role, audiences)))))
    UNION
    SELECT child.namespace_id, child.id FROM containers JOIN public.resources child
      ON child.parent_namespace_id = containers.namespace_id AND child.parent_id = containers.id
    WHERE child.kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind)
  )
  SELECT containers.namespace_id, containers.id FROM containers
$$;

-- Pairs each organization granted at the requested role with every live resource kind its installation cap allows
-- there, so organization grants never reach a copy.
CREATE FUNCTION authz_private.organization_kinds_with(caller_kind TEXT, min_role authz.role)
RETURNS TABLE (namespace_id UUID, id UUID, kind authz.resource_kind)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 40 SET search_path = pg_catalog, pg_temp AS $$
  WITH organizations AS MATERIALIZED (
    SELECT * FROM authz_private.organization_grants(caller_kind, min_role, true)
  )
  SELECT organizations.namespace_id, organizations.id, allowed.kind FROM organizations
  CROSS JOIN (VALUES ('organization'::authz.resource_kind), ('folder'::authz.resource_kind), ('project'::authz.resource_kind),
    ('ownable'::authz.resource_kind)) allowed (kind)
  WHERE (SELECT authz.acting_installation_id()) IS NULL
    OR (organizations.namespace_id, organizations.id, allowed.kind)
      IN (SELECT * FROM authz_private.capped_kinds(caller_kind, min_role))
$$;

-- Lists the containers residual access starts from with each kind of resource they admit. An entry admits the resource it
-- names and that resource's children of its kind. A revision or proposal entry also admits grandchildren.
-- Copies need their live root read. Grants on a fork act on the fork and its submissions at their role, grants on a
-- submission on the submission. Grantees of a submission or its fork read the submission's proposals and the savepoints
-- they name, grantees of a fork its savepoints, and readers of a live root its revisions, but never above reader.
-- Each kind is checked by a literal, since the planner does not search the index on it for a value joined in.
-- A container is listed only with a kind the caller reads it or a child of it as, so an installation gets no container its caps hide.
CREATE FUNCTION authz_private.residual_reach(caller_kind TEXT, min_role authz.role, audiences BOOLEAN)
RETURNS TABLE (namespace_id UUID, id UUID, kind authz.resource_kind)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 40 SET search_path = pg_catalog, pg_temp AS $$
  WITH capped AS MATERIALIZED (
    SELECT * FROM authz_private.capped_kinds(caller_kind, min_role)
  ), walked AS MATERIALIZED (
    SELECT * FROM authz_private.residual_read_containers(caller_kind, min_role, audiences)
  ), containers AS MATERIALIZED (
    SELECT container.namespace_id, container.id, container.kind, container.organization_namespace_id, container.organization_id
    FROM public.resources container
    WHERE container.kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind, 'ownable'::authz.resource_kind)
      AND (container.namespace_id, container.id) IN (SELECT * FROM walked)
  ), readable_organizations AS MATERIALIZED (
    SELECT * FROM authz_private.organization_kinds_with(caller_kind, 'reader')
  ), readable_containers AS MATERIALIZED (
    SELECT * FROM authz_private.residual_read_containers(caller_kind, 'reader', true)
  ), named_forks AS MATERIALIZED (
    SELECT fork.namespace_id, fork.id FROM public.resources fork
    WHERE fork.kind = 'fork'::authz.resource_kind AND (fork.namespace_id, fork.id) IN (SELECT * FROM walked)
    UNION
    SELECT submission.parent_namespace_id, submission.parent_id FROM public.resources submission
    WHERE submission.kind = 'submission'::authz.resource_kind AND (submission.namespace_id, submission.id) IN (SELECT * FROM walked)
  ), readable_forks AS MATERIALIZED (
    SELECT fork.namespace_id, fork.id FROM public.resources fork
    JOIN public.resources live ON live.namespace_id = fork.parent_namespace_id AND live.id = fork.parent_id
    WHERE fork.parent_id IS NOT NULL AND (fork.namespace_id, fork.id) IN (SELECT * FROM named_forks)
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (fork.organization_namespace_id, fork.organization_id, fork.kind) IN (SELECT * FROM capped))
      AND ((fork.organization_namespace_id, fork.organization_id, fork.parent_kind) IN (SELECT * FROM readable_organizations)
        OR (live.namespace_id, live.id) IN (SELECT * FROM readable_containers)
        OR (live.parent_namespace_id, live.parent_id) IN (SELECT * FROM readable_containers))
  ), submissions AS MATERIALIZED (
    SELECT submission.namespace_id, submission.id FROM public.resources submission
    WHERE submission.kind = 'submission'::authz.resource_kind AND (submission.namespace_id, submission.id) IN (SELECT * FROM walked)
      AND (submission.parent_namespace_id, submission.parent_id) IN (SELECT * FROM readable_forks)
  )
  SELECT container.namespace_id, container.id, container.kind FROM containers container
  WHERE (SELECT authz.acting_installation_id()) IS NULL
    OR (container.organization_namespace_id, container.organization_id, container.kind) IN (SELECT * FROM capped)
  UNION
  SELECT container.namespace_id, container.id, admitted.kind FROM containers container
  CROSS JOIN (VALUES ('folder'::authz.resource_kind)) admitted (kind)
  WHERE ((SELECT authz.acting_installation_id()) IS NULL
      OR (container.organization_namespace_id, container.organization_id, admitted.kind) IN (SELECT * FROM capped))
    AND EXISTS (SELECT 1 FROM public.resources child
      WHERE child.parent_namespace_id = container.namespace_id AND child.parent_id = container.id AND child.kind = 'folder'::authz.resource_kind)
  UNION
  SELECT container.namespace_id, container.id, admitted.kind FROM containers container
  CROSS JOIN (VALUES ('project'::authz.resource_kind)) admitted (kind)
  WHERE ((SELECT authz.acting_installation_id()) IS NULL
      OR (container.organization_namespace_id, container.organization_id, admitted.kind) IN (SELECT * FROM capped))
    AND EXISTS (SELECT 1 FROM public.resources child
      WHERE child.parent_namespace_id = container.namespace_id AND child.parent_id = container.id AND child.kind = 'project'::authz.resource_kind)
  UNION
  SELECT container.namespace_id, container.id, admitted.kind FROM containers container
  CROSS JOIN (VALUES ('ownable'::authz.resource_kind)) admitted (kind)
  WHERE ((SELECT authz.acting_installation_id()) IS NULL
      OR (container.organization_namespace_id, container.organization_id, admitted.kind) IN (SELECT * FROM capped))
    AND EXISTS (SELECT 1 FROM public.resources child
      WHERE child.parent_namespace_id = container.namespace_id AND child.parent_id = container.id AND child.kind = 'ownable'::authz.resource_kind)
  UNION
  SELECT container.namespace_id, container.id, admitted.kind FROM containers container
  CROSS JOIN (VALUES ('revision'::authz.resource_kind)) admitted (kind)
  WHERE min_role = 'reader'::authz.role
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (container.organization_namespace_id, container.organization_id, admitted.kind) IN (SELECT * FROM capped))
    AND EXISTS (SELECT 1 FROM public.resources ownable
      WHERE ownable.namespace_id = container.namespace_id AND ownable.id = container.id AND ownable.kind = 'ownable'::authz.resource_kind)
  UNION
  SELECT container.namespace_id, container.id, admitted.kind FROM containers container
  CROSS JOIN (VALUES ('revision'::authz.resource_kind)) admitted (kind)
  WHERE min_role = 'reader'::authz.role
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (container.organization_namespace_id, container.organization_id, admitted.kind) IN (SELECT * FROM capped))
    AND EXISTS (SELECT 1 FROM public.resources child
      WHERE child.parent_namespace_id = container.namespace_id AND child.parent_id = container.id AND child.kind = 'ownable'::authz.resource_kind)
  UNION
  SELECT fork.namespace_id, fork.id, admitted.kind FROM readable_forks fork
  CROSS JOIN (VALUES ('fork'::authz.resource_kind), ('submission'::authz.resource_kind)) admitted (kind)
  WHERE (fork.namespace_id, fork.id) IN (SELECT * FROM walked)
  UNION
  SELECT fork.namespace_id, fork.id, admitted.kind FROM readable_forks fork
  CROSS JOIN (VALUES ('savepoint'::authz.resource_kind), ('proposal'::authz.resource_kind)) admitted (kind)
  WHERE min_role = 'reader'::authz.role AND (fork.namespace_id, fork.id) IN (SELECT * FROM walked)
  UNION
  SELECT submission.namespace_id, submission.id, admitted.kind FROM submissions submission
  CROSS JOIN (VALUES ('submission'::authz.resource_kind)) admitted (kind)
  UNION
  SELECT submission.namespace_id, submission.id, admitted.kind FROM submissions submission
  CROSS JOIN (VALUES ('proposal'::authz.resource_kind)) admitted (kind)
  WHERE min_role = 'reader'::authz.role
  UNION
  SELECT proposal.savepoint_namespace_id, proposal.savepoint_id, admitted.kind FROM public.proposals proposal
  CROSS JOIN (VALUES ('savepoint'::authz.resource_kind)) admitted (kind)
  WHERE min_role = 'reader'::authz.role
    AND (proposal.submission_namespace_id, proposal.submission_id) IN (SELECT * FROM submissions)
$$;

-- Finds organization grants satisfying the requested resource kind cap for access helpers.
CREATE FUNCTION authz_private.organization_resources_with(caller_kind TEXT, resource_kind authz.resource_kind, min_role authz.role)
RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT organization.namespace_id, organization.id FROM authz_private.organization_grants(caller_kind, min_role, true) organization
  WHERE (SELECT authz.acting_installation_id()) IS NULL
    OR (organization.namespace_id, organization.id, resource_kind)
      IN (SELECT * FROM authz_private.capped_kinds(caller_kind, min_role))
$$;

-- Writers share only through a grant naming them, so an audience or a link never mints a grant that outlives it.
CREATE FUNCTION authz_private.writer_sharable_resources(caller_kind TEXT) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  WITH organizations AS (
    SELECT * FROM authz_private.organization_grants(caller_kind, 'writer'::authz.role, false)
  ), reach AS MATERIALIZED (
    SELECT * FROM authz_private.residual_reach(caller_kind, 'writer'::authz.role, false)
  )
  SELECT resource.namespace_id, resource.id FROM public.resources resource
  WHERE resource.writers_can_share
    AND resource.kind IN ('organization'::authz.resource_kind, 'folder'::authz.resource_kind, 'project'::authz.resource_kind,
      'ownable'::authz.resource_kind)
    AND (resource.organization_namespace_id, resource.organization_id) IN (SELECT * FROM organizations)
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (resource.organization_namespace_id, resource.organization_id, resource.kind)
        IN (SELECT * FROM authz_private.capped_kinds(caller_kind, 'writer')))
  UNION
  SELECT resource.namespace_id, resource.id FROM public.resources resource
  WHERE resource.writers_can_share AND (resource.namespace_id, resource.id, resource.kind) IN (SELECT * FROM reach)
  UNION
  SELECT resource.namespace_id, resource.id FROM public.resources resource
  WHERE resource.writers_can_share AND (resource.parent_namespace_id, resource.parent_id, resource.kind) IN (SELECT * FROM reach)
$$;

-- Finds active co-members within readable, unblocked organizations for user visibility policies.
CREATE FUNCTION authz_private.co_member_users(caller_kind TEXT) RETURNS SETOF UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT membership.user_id FROM public.memberships membership
  WHERE (SELECT authz_private.list_allows(caller_kind, 'resources', 'read'::authz.list_verb))
    AND (membership.organization_namespace_id, membership.organization_id) IN (SELECT * FROM authz_private.member_organizations(caller_kind))
    AND membership.state = 'active'::authz.membership_state
    AND NOT ((membership.organization_namespace_id, membership.organization_id)
      IN (SELECT * FROM authz_private.blocking_organizations(caller_kind)))
$$;

-- Finds teams administered through active memberships within installation caps for policy wrappers.
CREATE FUNCTION authz_private.administered_teams(caller_kind TEXT) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT member.team_namespace_id, member.team_id FROM public.team_members member
  JOIN public.memberships membership
    ON membership.organization_namespace_id = member.organization_namespace_id
      AND membership.organization_id = member.organization_id
      AND membership.user_id = member.user_id
  WHERE (SELECT authz_private.list_allows(caller_kind, 'resources', 'read'::authz.list_verb))
    AND member.user_id = (SELECT authz_private.user_id(caller_kind))
    AND member.team_role = 'admin'::authz.team_role AND membership.state = 'active'::authz.membership_state
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (membership.organization_namespace_id, membership.organization_id, 'organization'::authz.resource_kind)
        IN (SELECT * FROM authz_private.capped_kinds(caller_kind, 'admin')))
    AND NOT ((member.organization_namespace_id, member.organization_id)
      IN (SELECT * FROM authz_private.blocking_organizations(caller_kind)))
$$;

-- Finds organizations containing administered teams for the per-kind authorization helpers.
CREATE FUNCTION authz_private.team_admin_organizations(caller_kind TEXT) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT team.organization_namespace_id, team.organization_id FROM public.teams team
  WHERE (team.namespace_id, team.id) IN (SELECT * FROM authz_private.administered_teams(caller_kind))
$$;

-- Finds organizations containing accessible resources at the requested role for policy wrappers.
-- Without an acting installation the residual resources keep the grant roots residual_read_containers starts from, and a subtree stays in one organization, so the roots name the same organizations.
-- A copy shows only with its live root, so copies add no organization.
CREATE FUNCTION authz_private.organizations_reaching(caller_kind TEXT, min_role authz.role) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  WITH reach AS MATERIALIZED (
    SELECT * FROM authz_private.residual_reach(caller_kind, min_role, true)
  )
  SELECT organization.namespace_id, organization.id FROM authz_private.organization_kinds_with(caller_kind, min_role) organization
  WHERE EXISTS (
    SELECT 1 FROM public.resources resource
    WHERE resource.organization_namespace_id = organization.namespace_id AND resource.organization_id = organization.id
      AND resource.kind = organization.kind
  )
  UNION
  SELECT resource.organization_namespace_id, resource.organization_id FROM public.resources resource
  WHERE (SELECT authz.acting_installation_id()) IS NULL
    AND (resource.namespace_id, resource.id) IN (SELECT * FROM authz_private.granted_resources(caller_kind, min_role, true))
    AND resource.kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind, 'ownable'::authz.resource_kind)
    AND NOT ((resource.organization_namespace_id, resource.organization_id)
      IN (SELECT * FROM authz_private.organization_grants(caller_kind, min_role, true)))
  UNION
  SELECT resource.organization_namespace_id, resource.organization_id FROM public.resources resource
  WHERE (SELECT authz.acting_installation_id()) IS NOT NULL
    AND (resource.namespace_id, resource.id, resource.kind) IN (SELECT * FROM reach)
  UNION
  SELECT resource.organization_namespace_id, resource.organization_id FROM public.resources resource
  WHERE (SELECT authz.acting_installation_id()) IS NOT NULL
    AND (resource.parent_namespace_id, resource.parent_id, resource.kind) IN (SELECT * FROM reach)
$$;

-- Finds organization-level grants within installation caps for the per-kind policy helpers.
CREATE FUNCTION authz_private.organizations_with(caller_kind TEXT, min_role authz.role) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT organization.namespace_id, organization.id FROM authz_private.organization_grants(caller_kind, min_role, true) organization
  WHERE (SELECT authz.acting_installation_id()) IS NULL
    OR (organization.namespace_id, organization.id, 'organization'::authz.resource_kind)
      IN (SELECT * FROM authz_private.capped_kinds(caller_kind, min_role))
$$;

-- Finds unfounded organizations created by the unblocked caller acting without an installation.
CREATE FUNCTION authz_private.founded_organizations(caller_kind TEXT) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  WITH caller AS MATERIALIZED (
    SELECT authz_private.user_id(caller_kind) AS id
  )
  SELECT organization.namespace_id, organization.id FROM public.organizations organization
  WHERE (SELECT id FROM caller) IS NOT NULL
    AND organization.created_by_id = (SELECT id FROM caller) AND organization.founded_at IS NULL
    AND (SELECT authz.acting_installation_id()) IS NULL
    AND NOT ((organization.namespace_id, organization.id) IN (SELECT * FROM authz_private.blocking_organizations(caller_kind)))
$$;

-- Finds the organizations holding every resource resources_select shows at min_role, for listings to join through the organization index.
CREATE FUNCTION authz_private.resource_organizations(caller_kind TEXT, min_role authz.role) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.organizations_reaching(caller_kind, min_role)
  UNION
  SELECT * FROM authz_private.founded_organizations(caller_kind)
$$;

-- Finds live unaccepted email invitations within installation caps for the caller-kind wrapper.
CREATE FUNCTION authz_private.pending_invitations(caller_kind TEXT)
RETURNS TABLE (organization_namespace_id UUID, organization_id UUID, namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT invitation.organization_namespace_id, invitation.organization_id, invitation.namespace_id, invitation.id
  FROM public.invitations invitation
  WHERE invitation.email = (SELECT authz.verified_email()) AND invitation.accepted_by_id IS NULL
    AND invitation.expires_at > now()
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (invitation.organization_namespace_id, invitation.organization_id, 'organization'::authz.resource_kind)
        IN (SELECT * FROM authz_private.capped_kinds(caller_kind, 'reader')))
    AND NOT ((invitation.organization_namespace_id, invitation.organization_id)
      IN (SELECT * FROM authz_private.blocking_organizations(caller_kind)))
$$;

-- Finds the organizations of the caller's pending email invitations, for the organization read policy.
CREATE FUNCTION authz_private.invited_organizations(caller_kind TEXT) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT invitation.organization_namespace_id, invitation.organization_id FROM authz_private.pending_invitations(caller_kind) invitation
$$;

-- An installation never acts with its user's platform authority.
CREATE FUNCTION authz_private.is_platform_operator(caller_kind TEXT) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.platform_operators operator
    WHERE operator.id = (SELECT authz_private.user_id(caller_kind)) AND (SELECT authz.acting_installation_id()) IS NULL
  )
$$;

-- REPEATABLE READ keeps the snapshot taken before a row lock waited, so a check
-- run after the lock would still miss the write it waited for.
CREATE FUNCTION authz.refuse_repeatable_read() RETURNS VOID
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF pg_catalog.current_setting('transaction_isolation') = 'repeatable read' THEN
    RAISE EXCEPTION 'row-lock checks require read committed or serializable' USING ERRCODE = 'invalid_transaction_state';
  END IF;
END
$$;

ALTER FUNCTION authz.caller_id() OWNER TO authz_owner;
ALTER FUNCTION authz.acting_installation() OWNER TO authz_owner;
ALTER FUNCTION authz.acting_installation_id() OWNER TO authz_owner;
ALTER FUNCTION authz.acting_installation_namespace_id() OWNER TO authz_owner;
ALTER FUNCTION authz_private.caller_namespace(TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz.link_ids() OWNER TO authz_owner;
ALTER FUNCTION authz.verified_email() OWNER TO authz_owner;
ALTER FUNCTION authz.max_tree_depth() OWNER TO authz_owner;
ALTER FUNCTION authz_private.caller_grantees(TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz_private.capped_kinds(TEXT, authz.role) OWNER TO authz_owner;
ALTER FUNCTION authz_private.granted_resources(TEXT, authz.role, BOOLEAN) OWNER TO authz_owner;
ALTER FUNCTION authz_private.organization_grants(TEXT, authz.role, BOOLEAN) OWNER TO authz_owner;
ALTER FUNCTION authz_private.organization_kinds_with(TEXT, authz.role) OWNER TO authz_owner;
ALTER FUNCTION authz_private.writer_sharable_resources(TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz_private.member_organizations(TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz_private.deactivated_organizations(TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz_private.co_member_users(TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz_private.administered_teams(TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz_private.team_admin_organizations(TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz_private.organizations_reaching(TEXT, authz.role) OWNER TO authz_owner;
ALTER FUNCTION authz_private.organizations_with(TEXT, authz.role) OWNER TO authz_owner;
ALTER FUNCTION authz_private.founded_organizations(TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz_private.pending_invitations(TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz_private.invited_organizations(TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz_private.blocking_organizations(TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz_private.is_platform_operator(TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz.refuse_repeatable_read() OWNER TO authz_owner;
ALTER FUNCTION authz_private.residual_read_containers(TEXT, authz.role, BOOLEAN) OWNER TO authz_owner;
ALTER FUNCTION authz_private.residual_reach(TEXT, authz.role, BOOLEAN) OWNER TO authz_owner;
ALTER FUNCTION authz_private.organization_resources_with(TEXT, authz.resource_kind, authz.role) OWNER TO authz_owner;
ALTER FUNCTION authz_private.resource_organizations(TEXT, authz.role) OWNER TO authz_owner;

REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA authz_private FROM PUBLIC, anon, authenticated, bot_installation, bot, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA authz FROM PUBLIC, anon, authenticated, bot_installation, bot, delegated;
GRANT EXECUTE ON FUNCTION authz.refuse_repeatable_read() TO PUBLIC;
GRANT EXECUTE ON FUNCTION authz.caller_id() TO identity_writer;
GRANT EXECUTE ON FUNCTION authz.caller_kind() TO anon, authenticated, bot, bot_installation, delegated;
GRANT EXECUTE ON FUNCTION authz.acting_app_namespace_id(), authz.acting_app_id() TO bot, bot_installation, delegated;

-- Supplies the active role's blocked organizations to authorization policies.
CREATE FUNCTION authz.blocking_organizations() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.blocking_organizations(authz.caller_kind())
$$;
ALTER FUNCTION authz.blocking_organizations() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.blocking_organizations() TO authenticated, anon, bot_installation, delegated;

-- Supplies the active role's owned namespace to creation policies.
CREATE FUNCTION authz.caller_namespace() RETURNS SETOF UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.caller_namespace(authz.caller_kind())
$$;
ALTER FUNCTION authz.caller_namespace() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.caller_namespace() TO authenticated, anon, bot_installation, delegated;

-- Supplies the active role's installation kind caps at the requested role to policies.
CREATE FUNCTION authz.capped_kinds(min_role authz.role) RETURNS TABLE (organization_namespace_id UUID, organization_id UUID, kind authz.resource_kind)
LANGUAGE sql STABLE STRICT SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.capped_kinds(authz.caller_kind(), min_role)
$$;
ALTER FUNCTION authz.capped_kinds(authz.role) OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.capped_kinds(authz.role) TO authenticated, anon, bot_installation, delegated;

-- Supplies the active role's eligible organization memberships to policies.
CREATE FUNCTION authz.member_organizations() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.member_organizations(authz.caller_kind())
$$;
ALTER FUNCTION authz.member_organizations() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.member_organizations() TO authenticated, anon, bot_installation, delegated;

-- Supplies the active role's eligible grantees to authorization policies.
CREATE FUNCTION authz.caller_grantees() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.caller_grantees(authz.caller_kind())
$$;
ALTER FUNCTION authz.caller_grantees() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.caller_grantees() TO authenticated, anon, bot_installation, delegated;

-- Supplies directly granted resources for the active role with optional audience grants.
CREATE FUNCTION authz.granted_resources(min_role authz.role, audiences BOOLEAN) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.granted_resources(authz.caller_kind(), min_role, audiences)
$$;
ALTER FUNCTION authz.granted_resources(authz.role, BOOLEAN) OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.granted_resources(authz.role, BOOLEAN) TO authenticated, anon, bot_installation, delegated;

-- Supplies the containers and kinds residual access starts from for the active role to the views of residual access.
CREATE FUNCTION authz.residual_reach(min_role authz.role, audiences BOOLEAN)
RETURNS TABLE (namespace_id UUID, id UUID, kind authz.resource_kind)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 40 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.residual_reach(authz.caller_kind(), min_role, audiences)
$$;
ALTER FUNCTION authz.residual_reach(authz.role, BOOLEAN) OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.residual_reach(authz.role, BOOLEAN) TO authenticated, anon, bot_installation, delegated;

-- Supplies the organizations holding the resources the active role reads at the requested level, for listings to join.
CREATE FUNCTION authz.resource_organizations(min_role authz.role) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.resource_organizations(authz.caller_kind(), min_role)
$$;
ALTER FUNCTION authz.resource_organizations(authz.role) OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.resource_organizations(authz.role) TO authenticated, anon, bot_installation, delegated;

-- Supplies organization grants usable for the requested resource kind under the active role.
CREATE FUNCTION authz.organization_resources_with(resource_kind authz.resource_kind, min_role authz.role) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.organization_resources_with(authz.caller_kind(), resource_kind, min_role)
$$;
ALTER FUNCTION authz.organization_resources_with(authz.resource_kind, authz.role) OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.organization_resources_with(authz.resource_kind, authz.role) TO authenticated, anon, bot_installation, delegated;

-- Supplies the organizations and resource kinds the active role holds at the requested level through organization grants.
CREATE FUNCTION authz.organization_kinds_with(min_role authz.role) RETURNS TABLE (namespace_id UUID, id UUID, kind authz.resource_kind)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 40 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.organization_kinds_with(authz.caller_kind(), min_role)
$$;
ALTER FUNCTION authz.organization_kinds_with(authz.role) OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.organization_kinds_with(authz.role) TO authenticated, anon, bot_installation, delegated;

-- The live resources residual grants reach and the copies the copy rules admit, one view for each role. Policies probe a
-- view by key, so a read of a few rows checks those rows instead of listing everything the active role reaches.
-- Each view reads resources as its owner, since the policies on resources probe it too.
CREATE VIEW authz.residual_reader_resources WITH (security_barrier = true) AS
WITH reach AS MATERIALIZED (
  SELECT * FROM authz.residual_reach('reader', true)
)
SELECT resource.namespace_id, resource.id FROM public.resources resource
WHERE (resource.namespace_id, resource.id, resource.kind) IN (SELECT * FROM reach)
  OR (resource.parent_namespace_id, resource.parent_id, resource.kind) IN (SELECT * FROM reach)
  OR (resource.kind = 'revision'::authz.resource_kind
    AND (resource.organization_namespace_id, resource.organization_id, 'ownable'::authz.resource_kind) IN (SELECT * FROM authz.organization_kinds_with('reader')))
  OR (resource.kind IN ('revision'::authz.resource_kind, 'proposal'::authz.resource_kind)
    AND EXISTS (SELECT 1 FROM public.resources parent
      WHERE parent.namespace_id = resource.parent_namespace_id AND parent.id = resource.parent_id
        AND (parent.parent_namespace_id, parent.parent_id, resource.kind) IN (SELECT * FROM reach)));
CREATE VIEW authz.residual_writer_resources WITH (security_barrier = true) AS
WITH reach AS MATERIALIZED (
  SELECT * FROM authz.residual_reach('writer', true)
)
SELECT resource.namespace_id, resource.id FROM public.resources resource
WHERE (resource.namespace_id, resource.id, resource.kind) IN (SELECT * FROM reach)
  OR (resource.parent_namespace_id, resource.parent_id, resource.kind) IN (SELECT * FROM reach);
CREATE VIEW authz.residual_admin_resources WITH (security_barrier = true) AS
WITH reach AS MATERIALIZED (
  SELECT * FROM authz.residual_reach('admin', true)
)
SELECT resource.namespace_id, resource.id FROM public.resources resource
WHERE (resource.namespace_id, resource.id, resource.kind) IN (SELECT * FROM reach)
  OR (resource.parent_namespace_id, resource.parent_id, resource.kind) IN (SELECT * FROM reach);
ALTER VIEW authz.residual_reader_resources OWNER TO authz_owner;
ALTER VIEW authz.residual_writer_resources OWNER TO authz_owner;
ALTER VIEW authz.residual_admin_resources OWNER TO authz_owner;
GRANT SELECT ON authz.residual_reader_resources, authz.residual_writer_resources, authz.residual_admin_resources
  TO authenticated, anon, bot_installation, delegated;

-- Supplies resources the active role may share as a writer to sharing policies.
CREATE FUNCTION authz.writer_sharable_resources() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.writer_sharable_resources(authz.caller_kind())
$$;
ALTER FUNCTION authz.writer_sharable_resources() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.writer_sharable_resources() TO authenticated, anon, bot_installation, delegated;

-- Supplies the active role's visible co-member identities to user policies.
CREATE FUNCTION authz.co_member_users() RETURNS SETOF UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.co_member_users(authz.caller_kind())
$$;
ALTER FUNCTION authz.co_member_users() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.co_member_users() TO authenticated, anon, bot_installation, delegated;

-- Supplies teams the active role administers to team and membership policies.
CREATE FUNCTION authz.administered_teams() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.administered_teams(authz.caller_kind())
$$;
ALTER FUNCTION authz.administered_teams() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.administered_teams() TO authenticated, anon, bot_installation, delegated;

-- Supplies organizations with teams the active role administers to policies.
CREATE FUNCTION authz.team_admin_organizations() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.team_admin_organizations(authz.caller_kind())
$$;
ALTER FUNCTION authz.team_admin_organizations() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.team_admin_organizations() TO authenticated, anon, bot_installation, delegated;

-- Supplies organizations containing resources the active role can access at the requested level.
CREATE FUNCTION authz.organizations_reaching(min_role authz.role) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.organizations_reaching(authz.caller_kind(), min_role)
$$;
ALTER FUNCTION authz.organizations_reaching(authz.role) OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.organizations_reaching(authz.role) TO authenticated, anon, bot_installation, delegated;

-- Supplies organizations the active role can access through organization-level grants to policies.
CREATE FUNCTION authz.organizations_with(min_role authz.role) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.organizations_with(authz.caller_kind(), min_role)
$$;
ALTER FUNCTION authz.organizations_with(authz.role) OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.organizations_with(authz.role) TO authenticated, anon, bot_installation, delegated;

-- Supplies the active role's eligible unfounded organizations to founding policies.
CREATE FUNCTION authz.founded_organizations() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.founded_organizations(authz.caller_kind())
$$;
ALTER FUNCTION authz.founded_organizations() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.founded_organizations() TO authenticated, anon, bot_installation, delegated;

-- Supplies the authenticated caller's pending email invitations to invitation and membership policies.
CREATE FUNCTION authz.pending_invitations() RETURNS TABLE (organization_namespace_id UUID, organization_id UUID, namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.pending_invitations(authz.caller_kind())
$$;
ALTER FUNCTION authz.pending_invitations() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.pending_invitations() TO authenticated;

-- Supplies the organizations of the authenticated caller's pending email invitations to the organization read policy.
CREATE FUNCTION authz.invited_organizations() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.invited_organizations(authz.caller_kind())
$$;
ALTER FUNCTION authz.invited_organizations() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.invited_organizations() TO authenticated;

-- Checks the authenticated caller's platform authority for operator policies.
CREATE FUNCTION authz.is_platform_operator() RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT authz_private.is_platform_operator(authz.caller_kind())
$$;
ALTER FUNCTION authz.is_platform_operator() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.is_platform_operator() TO authenticated;

-- Supplies the active role's eligible user identity to authorization policies.
CREATE FUNCTION authz.user_id() RETURNS UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT authz_private.user_id(authz.caller_kind())
$$;
ALTER FUNCTION authz.user_id() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.user_id() TO anon, authenticated, bot_installation, delegated;

GRANT EXECUTE ON FUNCTION authz.caller_id(), authz.acting_installation_id(), authz.acting_installation_namespace_id(), authz.link_ids(), authz.verified_email(), authz.max_tree_depth() TO authenticated;
GRANT EXECUTE ON FUNCTION authz.caller_id(), authz.acting_installation_id(), authz.acting_installation_namespace_id(), authz.max_tree_depth() TO bot_installation, delegated;
GRANT EXECUTE ON FUNCTION authz.acting_installation_id(), authz.acting_installation_namespace_id(), authz.link_ids(), authz.max_tree_depth() TO anon;

-- Checks the active role's bot list for the requested table operation in policies.
CREATE FUNCTION authz.list_allows(table_name TEXT, verb authz.list_verb) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT authz_private.list_allows(authz.caller_kind(), table_name, verb)
$$;
ALTER FUNCTION authz.list_allows(TEXT, authz.list_verb) OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.list_allows(TEXT, authz.list_verb) TO authenticated, anon, bot, bot_installation, delegated;

-- Checks unexpired user consent for the acting installation in delegated authorization.
CREATE FUNCTION authz.has_live_consent() RETURNS BOOLEAN
LANGUAGE sql STABLE SET search_path = pg_catalog, pg_temp AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.agent_consents consent
    WHERE consent.user_id = (SELECT authz.caller_id())
      AND consent.installation_namespace_id = (SELECT authz.acting_installation_namespace_id())
      AND consent.installation_id = (SELECT authz.acting_installation_id())
      AND (consent.expires_at IS NULL OR consent.expires_at > now())
  )
$$;
ALTER FUNCTION authz.has_live_consent() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.has_live_consent() TO delegated;

-- Checks that the acting app is identified and unblocked for bot and delegated policies.
CREATE FUNCTION authz.app_unblocked() RETURNS BOOLEAN
LANGUAGE sql STABLE SET search_path = pg_catalog, pg_temp AS $$
  SELECT authz.acting_app_namespace_id() IS NOT NULL
    AND authz.acting_app_id() IS NOT NULL
    AND NOT EXISTS (
      SELECT 1 FROM public.app_blocks block
      WHERE block.app_namespace_id = authz.acting_app_namespace_id()
        AND block.app_id = authz.acting_app_id()
        AND (block.expires_at IS NULL OR block.expires_at > now())
    )
$$;
ALTER FUNCTION authz.app_unblocked() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.app_unblocked() TO bot, bot_installation, delegated;

GRANT SELECT ON agent_consents, app_blocks TO authz_owner;
-- Combines list permissions, app blocks and delegated consent for caller-kind scope checks.
CREATE FUNCTION authz_private.scope_allows(caller_kind TEXT, table_name TEXT, verb authz.list_verb) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT authz_private.list_allows(caller_kind, table_name, verb)
    AND CASE WHEN caller_kind IN ('bot_installation', 'delegated')
      THEN authz.app_unblocked() ELSE TRUE END
    AND CASE WHEN caller_kind = 'delegated'
      THEN authz.has_live_consent() ELSE TRUE END
$$;
ALTER FUNCTION authz_private.scope_allows(TEXT, TEXT, authz.list_verb) OWNER TO authz_owner;
-- Checks the active role's combined operation scope for table policies.
CREATE FUNCTION authz.scope_allows(table_name TEXT, verb authz.list_verb) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT authz_private.scope_allows(authz.caller_kind(), table_name, verb)
$$;
ALTER FUNCTION authz.scope_allows(TEXT, authz.list_verb) OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.scope_allows(TEXT, authz.list_verb) TO authenticated, bot_installation, delegated;

-- Finds installations visible through administration, membership or acting identity for a caller kind.
CREATE FUNCTION authz_private.visible_installations(caller_kind TEXT) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT installation.namespace_id, installation.id FROM public.app_installations installation
  WHERE ((installation.organization_namespace_id, installation.organization_id) IN (SELECT * FROM authz_private.organizations_with(caller_kind, 'admin'))
    OR (caller_kind = 'authenticated'
      AND (installation.organization_namespace_id, installation.organization_id) IN (SELECT * FROM authz_private.member_organizations(caller_kind)))
    OR (installation.namespace_id = (SELECT authz.acting_installation_namespace_id())
      AND installation.id = (SELECT authz.acting_installation_id())))
    AND NOT ((installation.organization_namespace_id, installation.organization_id) IN (SELECT * FROM authz_private.blocking_organizations(caller_kind)))
$$;
ALTER FUNCTION authz_private.visible_installations(TEXT) OWNER TO authz_owner;
-- Supplies the active role's visible installations to installation policies.
CREATE FUNCTION authz.visible_installations() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.visible_installations(authz.caller_kind())
$$;
ALTER FUNCTION authz.visible_installations() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.visible_installations() TO authenticated, bot_installation, delegated;

GRANT SELECT ON apps TO authz_owner;
-- Finds listed, member-owned or member-installed apps allowed for the supplied caller kind.
CREATE FUNCTION authz_private.visible_apps(caller_kind TEXT) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT app.namespace_id, app.id FROM public.apps app
  WHERE ((caller_kind IN ('authenticated', 'anon') AND app.listed)
      OR (caller_kind = 'authenticated'
        AND (app.organization_namespace_id, app.organization_id) IN (SELECT * FROM authz_private.member_organizations(caller_kind)))
      OR (caller_kind = 'authenticated'
        AND (app.namespace_id, app.id) IN (
          SELECT installation.app_namespace_id, installation.app_id FROM public.app_installations installation
          WHERE (installation.organization_namespace_id, installation.organization_id) IN (SELECT * FROM authz_private.member_organizations(caller_kind)))))
    AND NOT ((app.organization_namespace_id, app.organization_id) IN (SELECT * FROM authz_private.blocking_organizations(caller_kind)))
$$;
ALTER FUNCTION authz_private.visible_apps(TEXT) OWNER TO authz_owner;
-- Supplies apps visible to the active role for app policies.
CREATE FUNCTION authz.visible_apps() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.visible_apps(authz.caller_kind())
$$;
ALTER FUNCTION authz.visible_apps() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.visible_apps() TO authenticated, anon;

GRANT SELECT, DELETE, UPDATE (id) ON app_registration_codes TO authz_owner;
GRANT SELECT, UPDATE (public_key) ON apps TO authz_owner;
GRANT SELECT, INSERT ON app_list_versions, app_list_entries TO authz_owner;

-- Checks the shape and verbs of a presented app list during registration or publication.
CREATE FUNCTION authz_private.check_app_list(entries JSONB) RETURNS VOID
LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF entries IS NULL OR jsonb_typeof(entries) <> 'array' THEN
    RAISE EXCEPTION 'list entries must be an array' USING ERRCODE = 'check_violation';
  END IF;
  IF EXISTS (
    SELECT 1 FROM jsonb_to_recordset(entries) AS entry(table_name TEXT, verb authz.list_verb, optional BOOLEAN)
    WHERE entry.verb NOT IN ('read'::authz.list_verb, 'insert'::authz.list_verb) AND NOT EXISTS (
      SELECT 1 FROM jsonb_to_recordset(entries) AS readable(table_name TEXT, verb authz.list_verb, optional BOOLEAN)
      WHERE readable.table_name = entry.table_name AND readable.verb = 'read'::authz.list_verb
    )
  ) THEN
    RAISE EXCEPTION 'entries other than read and insert require a read entry on the same table' USING ERRCODE = 'check_violation';
  END IF;
END
$$;
ALTER FUNCTION authz_private.check_app_list(JSONB) OWNER TO authz_owner;
REVOKE EXECUTE ON FUNCTION authz_private.check_app_list(JSONB)
  FROM PUBLIC, anon, authenticated, bot_installation, bot, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;

-- Stores a checked app list as the given version during registration or publication.
CREATE FUNCTION authz_private.insert_app_list(target_namespace UUID, target_app UUID, target_version BIGINT, entries JSONB) RETURNS VOID
LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  INSERT INTO public.app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
    SELECT application.namespace_id, application.id, application.organization_namespace_id, application.organization_id, target_version
    FROM public.apps application WHERE application.namespace_id = target_namespace AND application.id = target_app;
  INSERT INTO public.app_list_entries (app_namespace_id, app_id, organization_namespace_id, organization_id, version, table_name, verb, optional)
    SELECT published.app_namespace_id, published.app_id, published.organization_namespace_id, published.organization_id,
      published.version, entry.table_name, entry.verb, entry.optional
    FROM public.app_list_versions published
    CROSS JOIN jsonb_to_recordset(entries) AS entry(table_name TEXT, verb authz.list_verb, optional BOOLEAN)
    WHERE published.app_namespace_id = target_namespace AND published.app_id = target_app AND published.version = target_version;
END
$$;
ALTER FUNCTION authz_private.insert_app_list(UUID, UUID, BIGINT, JSONB) OWNER TO authz_owner;
REVOKE EXECUTE ON FUNCTION authz_private.insert_app_list(UUID, UUID, BIGINT, JSONB)
  FROM PUBLIC, anon, authenticated, bot_installation, bot, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;

-- Reports whether a user may still issue registration codes for an organization, by the conditions that admit a new code.
-- The function clears the session's identity settings and acts as the user, and they return to their values when it ends.
CREATE FUNCTION authz_private.may_issue_codes(issuer UUID, target_namespace UUID, target_organization UUID) RETURNS BOOLEAN
LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog, pg_temp
SET app.user_id = '' SET app.installation_namespace_id = '' SET app.installation_id = '' SET app.link_ids = '' AS $$
BEGIN
  PERFORM set_config('app.user_id', issuer::TEXT, true);
  RETURN (target_namespace, target_organization) IN (SELECT * FROM authz_private.organizations_with('authenticated', 'admin'::authz.role))
    AND NOT EXISTS (
      SELECT 1 FROM public.platform_user_blocks block
      WHERE block.id = issuer AND (block.expires_at IS NULL OR block.expires_at > now())
    );
END
$$;
ALTER FUNCTION authz_private.may_issue_codes(UUID, UUID, UUID) OWNER TO authz_owner;
REVOKE EXECUTE ON FUNCTION authz_private.may_issue_codes(UUID, UUID, UUID)
  FROM PUBLIC, anon, authenticated, bot_installation, bot, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;

-- What redeeming a registration code did to the app's public key.
CREATE TYPE authz.key_registration AS ENUM ('registered', 'rotated', 'unchanged');

-- Lets the app registrar consume the code a secret names, storing the presented public key and publishing the presented
-- list when it differs from the app's latest one. Answers the app, what happened to its key, and the version published
-- or NULL. An unknown or expired code, a blocked app and an issuer who may no longer issue codes are refused alike.
CREATE FUNCTION authz.redeem_registration_code(secret BYTEA, public_key BYTEA, entries JSONB)
RETURNS TABLE (app_namespace_id UUID, app_id UUID, key_registration authz.key_registration, published_version BIGINT)
LANGUAGE plpgsql SECURITY DEFINER ROWS 1 SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  registration public.app_registration_codes%ROWTYPE;
  stored_key BYTEA;
  latest_version BIGINT;
BEGIN
  PERFORM authz.refuse_repeatable_read();
  SELECT code.* INTO registration FROM public.app_registration_codes code
    WHERE code.code_hash = sha256(secret) FOR UPDATE;
  IF NOT FOUND OR clock_timestamp() > registration.expires_at + interval '5 minutes'
    OR EXISTS (
      SELECT 1 FROM public.app_blocks block
      WHERE block.app_namespace_id = registration.app_namespace_id AND block.app_id = registration.app_id
        AND (block.expires_at IS NULL OR block.expires_at > now())
    )
    OR NOT authz_private.may_issue_codes(registration.created_by_id,
      registration.organization_namespace_id, registration.organization_id) THEN
    RAISE EXCEPTION 'invalid registration code' USING ERRCODE = 'invalid_authorization_specification';
  END IF;
  IF public_key IS NULL OR octet_length(public_key) <> 32 THEN
    RAISE EXCEPTION 'public key must contain 32 bytes' USING ERRCODE = 'check_violation';
  END IF;
  PERFORM authz_private.check_app_list(entries);

  app_namespace_id := registration.app_namespace_id;
  app_id := registration.app_id;
  SELECT application.public_key INTO stored_key FROM public.apps application
    WHERE application.namespace_id = registration.app_namespace_id AND application.id = registration.app_id FOR UPDATE;
  key_registration := CASE WHEN stored_key IS NULL THEN 'registered'::authz.key_registration
    WHEN stored_key = redeem_registration_code.public_key THEN 'unchanged'::authz.key_registration
    ELSE 'rotated'::authz.key_registration END;
  IF key_registration <> 'unchanged'::authz.key_registration THEN
    UPDATE public.apps application SET public_key = redeem_registration_code.public_key
      WHERE application.namespace_id = registration.app_namespace_id AND application.id = registration.app_id;
  END IF;

  SELECT max(published.version) INTO latest_version FROM public.app_list_versions published
    WHERE published.app_namespace_id = registration.app_namespace_id AND published.app_id = registration.app_id;
  IF latest_version IS NULL OR EXISTS (
    WITH presented AS (
      SELECT entry.table_name, entry.verb, entry.optional
      FROM jsonb_to_recordset(entries) AS entry(table_name TEXT, verb authz.list_verb, optional BOOLEAN)
    ), latest AS (
      SELECT entry.table_name, entry.verb, entry.optional FROM public.app_list_entries entry
      WHERE entry.app_namespace_id = registration.app_namespace_id AND entry.app_id = registration.app_id
        AND entry.version = latest_version
    )
    (SELECT * FROM presented EXCEPT SELECT * FROM latest)
    UNION ALL
    (SELECT * FROM latest EXCEPT SELECT * FROM presented)
  ) THEN
    published_version := coalesce(latest_version, 0) + 1;
    PERFORM authz_private.insert_app_list(registration.app_namespace_id, registration.app_id, published_version, entries);
  END IF;
  DELETE FROM public.app_registration_codes code
    WHERE code.namespace_id = registration.namespace_id AND code.id = registration.id;
  RETURN NEXT;
END
$$;

-- Lets the app registrar publish an increasing list version for the identified registered app.
CREATE FUNCTION authz.publish_list_version(app_namespace UUID, app_id UUID, version BIGINT, entries JSONB) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz.refuse_repeatable_read();
  IF app_namespace IS DISTINCT FROM authz.acting_app_namespace_id()
    OR app_id IS DISTINCT FROM authz.acting_app_id() THEN
    RAISE EXCEPTION 'registered app identity required' USING ERRCODE = 'invalid_authorization_specification';
  END IF;
  PERFORM application.id FROM public.apps application
    WHERE application.namespace_id = app_namespace AND application.id = publish_list_version.app_id
      AND application.public_key IS NOT NULL FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'registered app identity required' USING ERRCODE = 'invalid_authorization_specification';
  END IF;
  IF version IS NULL OR version <= coalesce((SELECT max(published.version) FROM public.app_list_versions published
    WHERE published.app_namespace_id = app_namespace AND published.app_id = publish_list_version.app_id), 0) THEN
    RAISE EXCEPTION 'list version must increase' USING ERRCODE = 'check_violation';
  END IF;
  PERFORM authz_private.check_app_list(entries);
  PERFORM authz_private.insert_app_list(app_namespace, app_id, version, entries);
END
$$;
ALTER FUNCTION authz.redeem_registration_code(BYTEA, BYTEA, JSONB) OWNER TO authz_owner;
ALTER FUNCTION authz.publish_list_version(UUID, UUID, BIGINT, JSONB) OWNER TO authz_owner;
REVOKE EXECUTE ON FUNCTION authz.redeem_registration_code(BYTEA, BYTEA, JSONB),
  authz.publish_list_version(UUID, UUID, BIGINT, JSONB)
  FROM PUBLIC, anon, authenticated, bot_installation, bot, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
GRANT EXECUTE ON FUNCTION authz.redeem_registration_code(BYTEA, BYTEA, JSONB),
  authz.publish_list_version(UUID, UUID, BIGINT, JSONB) TO app_registrar;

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
  UPDATE (parent_namespace_id, parent_id, archived_at, writers_can_share), DELETE
  ON resources TO authenticated;
CREATE POLICY resources_select ON resources FOR SELECT TO authenticated, anon, bot_installation, delegated
  USING ((kind = 'ownable'::authz.resource_kind
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organization_resources_with('ownable', 'reader')))
    OR (kind IN ('organization'::authz.resource_kind, 'folder'::authz.resource_kind, 'project'::authz.resource_kind)
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('reader'))
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.capped_kinds('reader'))))
    OR EXISTS (SELECT 1 FROM authz.residual_reader_resources reached
      WHERE reached.namespace_id = resources.namespace_id AND reached.id = resources.id)
    OR ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.founded_organizations())
      AND (SELECT authz.acting_installation_id()) IS NULL));
CREATE POLICY resources_insert ON resources FOR INSERT TO authenticated, delegated
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
    AND ((kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind)
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_reaching('admin'))
      AND ((organization_namespace_id, organization_id, parent_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
        OR EXISTS (SELECT 1 FROM authz.residual_admin_resources reached
          WHERE reached.namespace_id = resources.parent_namespace_id AND reached.id = resources.parent_id))
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.capped_kinds('admin'))))
    OR (kind = 'ownable'::authz.resource_kind
      AND archived_at IS NULL AND writers_can_share = FALSE
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_reaching('writer'))
      AND ((organization_namespace_id, organization_id, parent_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
        OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
          WHERE reached.namespace_id = resources.parent_namespace_id AND reached.id = resources.parent_id))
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
    OR EXISTS (SELECT 1 FROM authz.residual_admin_resources reached
      WHERE reached.namespace_id = resources.namespace_id AND reached.id = resources.id))
  WITH CHECK ((organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
    OR EXISTS (SELECT 1 FROM authz.residual_admin_resources reached
      WHERE reached.namespace_id = resources.namespace_id AND reached.id = resources.id));
CREATE POLICY resources_delete ON resources FOR DELETE TO authenticated, bot_installation, delegated
  USING (((organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
      OR EXISTS (SELECT 1 FROM authz.residual_admin_resources reached
        WHERE reached.namespace_id = resources.namespace_id AND reached.id = resources.id))
    AND (kind IN ('organization'::authz.resource_kind, 'ownable'::authz.resource_kind, 'fork'::authz.resource_kind)
      OR (kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind)
        AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')))));

-- A copy record shows with the resource of its copy.
GRANT SELECT ON savepoints, proposals, revisions, submission_decisions TO authenticated;
CREATE POLICY savepoints_select ON savepoints FOR SELECT TO authenticated, anon, bot_installation, delegated
  USING (EXISTS (SELECT 1 FROM authz.residual_reader_resources reached
    WHERE reached.namespace_id = savepoints.namespace_id AND reached.id = savepoints.id));
CREATE POLICY proposals_select ON proposals FOR SELECT TO authenticated, anon, bot_installation, delegated
  USING (EXISTS (SELECT 1 FROM authz.residual_reader_resources reached
    WHERE reached.namespace_id = proposals.namespace_id AND reached.id = proposals.id));
CREATE POLICY revisions_select ON revisions FOR SELECT TO authenticated, anon, bot_installation, delegated
  USING (EXISTS (SELECT 1 FROM authz.residual_reader_resources reached
    WHERE reached.namespace_id = revisions.namespace_id AND reached.id = revisions.id));
CREATE POLICY submission_decisions_select ON submission_decisions FOR SELECT TO authenticated, anon, bot_installation, delegated
  USING (EXISTS (SELECT 1 FROM authz.residual_reader_resources reached
    WHERE reached.namespace_id = submission_decisions.namespace_id AND reached.id = submission_decisions.id));

GRANT SELECT,
  INSERT (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, grantee_namespace_id, grantee_id,
    grantee_kind, role, expires_at),
  UPDATE (role, expires_at), DELETE
  ON grants TO authenticated;
-- The organization arm comes last, so a refused row costs no more than an admitted one.
CREATE POLICY grants_select ON grants FOR SELECT TO authenticated, anon, bot_installation, delegated
  USING (EXISTS (SELECT 1 FROM authz.residual_admin_resources reached
    WHERE reached.namespace_id = grants.resource_namespace_id AND reached.id = grants.resource_id)
    OR (resource_namespace_id, resource_id) IN (SELECT * FROM authz.writer_sharable_resources())
    OR ((grantee_namespace_id, grantee_id) IN (SELECT * FROM authz.caller_grantees())
      AND (resource_kind IN ('organization'::authz.resource_kind, 'folder'::authz.resource_kind, 'project'::authz.resource_kind,
          'ownable'::authz.resource_kind)
        OR EXISTS (SELECT 1 FROM authz.residual_reader_resources reached
          WHERE reached.namespace_id = grants.resource_namespace_id AND reached.id = grants.resource_id))
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz.capped_kinds('reader'))))
    OR (organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin')));
CREATE POLICY grants_insert ON grants FOR INSERT TO authenticated, bot_installation, delegated
  WITH CHECK ((grantee_namespace_id, grantee_id) IN (SELECT grantee.namespace_id, grantee.id FROM grantees grantee)
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
      OR EXISTS (SELECT 1 FROM authz.residual_admin_resources reached
        WHERE reached.namespace_id = grants.resource_namespace_id AND reached.id = grants.resource_id)
      OR (role IN ('reader'::authz.role, 'writer'::authz.role)
        AND (resource_namespace_id, resource_id) IN (SELECT * FROM authz.writer_sharable_resources()))));
CREATE POLICY grants_update ON grants FOR UPDATE TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
    OR EXISTS (SELECT 1 FROM authz.residual_admin_resources reached
      WHERE reached.namespace_id = grants.resource_namespace_id AND reached.id = grants.resource_id)
    OR (role IN ('reader'::authz.role, 'writer'::authz.role)
      AND (resource_namespace_id, resource_id) IN (SELECT * FROM authz.writer_sharable_resources())))
  WITH CHECK ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
    OR EXISTS (SELECT 1 FROM authz.residual_admin_resources reached
      WHERE reached.namespace_id = grants.resource_namespace_id AND reached.id = grants.resource_id)
    OR (role IN ('reader'::authz.role, 'writer'::authz.role)
      AND (resource_namespace_id, resource_id) IN (SELECT * FROM authz.writer_sharable_resources())));
CREATE POLICY grants_delete ON grants FOR DELETE TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
    OR EXISTS (SELECT 1 FROM authz.residual_admin_resources reached
      WHERE reached.namespace_id = grants.resource_namespace_id AND reached.id = grants.resource_id)
    OR (role IN ('reader'::authz.role, 'writer'::authz.role)
      AND (resource_namespace_id, resource_id) IN (SELECT * FROM authz.writer_sharable_resources())));

GRANT SELECT,
  INSERT (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role,
    expires_at),
  UPDATE (role, expires_at), DELETE
  ON user_grants TO authenticated;
-- The organization arm comes last, so a refused row costs no more than an admitted one.
CREATE POLICY user_grants_select ON user_grants FOR SELECT TO authenticated, bot_installation
  USING (EXISTS (SELECT 1 FROM authz.residual_admin_resources reached
    WHERE reached.namespace_id = user_grants.resource_namespace_id AND reached.id = user_grants.resource_id)
    OR (resource_namespace_id, resource_id) IN (SELECT * FROM authz.writer_sharable_resources())
    OR (user_id = (SELECT authz.user_id())
      AND (resource_kind IN ('organization'::authz.resource_kind, 'folder'::authz.resource_kind, 'project'::authz.resource_kind,
          'ownable'::authz.resource_kind)
        OR EXISTS (SELECT 1 FROM authz.residual_reader_resources reached
          WHERE reached.namespace_id = user_grants.resource_namespace_id AND reached.id = user_grants.resource_id))
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz.capped_kinds('reader'))))
    OR (organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin')));
-- A sharer grants others, never itself, so access held through a team or an audience ends with it.
CREATE POLICY user_grants_insert ON user_grants FOR INSERT TO authenticated, bot_installation, delegated
  WITH CHECK (user_id IN (SELECT person.id FROM users person)
    AND user_id IS DISTINCT FROM (SELECT authz.user_id())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
      OR EXISTS (SELECT 1 FROM authz.residual_admin_resources reached
        WHERE reached.namespace_id = user_grants.resource_namespace_id AND reached.id = user_grants.resource_id)
      OR (role IN ('reader'::authz.role, 'writer'::authz.role)
        AND (resource_namespace_id, resource_id) IN (SELECT * FROM authz.writer_sharable_resources()))));
CREATE POLICY user_grants_update ON user_grants FOR UPDATE TO authenticated, bot_installation, delegated
  USING (user_id IS DISTINCT FROM (SELECT authz.user_id())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
      OR EXISTS (SELECT 1 FROM authz.residual_admin_resources reached
        WHERE reached.namespace_id = user_grants.resource_namespace_id AND reached.id = user_grants.resource_id)
      OR (role IN ('reader'::authz.role, 'writer'::authz.role)
        AND (resource_namespace_id, resource_id) IN (SELECT * FROM authz.writer_sharable_resources()))))
  WITH CHECK (user_id IS DISTINCT FROM (SELECT authz.user_id())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
      OR EXISTS (SELECT 1 FROM authz.residual_admin_resources reached
        WHERE reached.namespace_id = user_grants.resource_namespace_id AND reached.id = user_grants.resource_id)
      OR (role IN ('reader'::authz.role, 'writer'::authz.role)
        AND (resource_namespace_id, resource_id) IN (SELECT * FROM authz.writer_sharable_resources()))));
CREATE POLICY user_grants_delete ON user_grants FOR DELETE TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
    OR EXISTS (SELECT 1 FROM authz.residual_admin_resources reached
      WHERE reached.namespace_id = user_grants.resource_namespace_id AND reached.id = user_grants.resource_id)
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
    OR EXISTS (SELECT 1 FROM authz.residual_reader_resources reached
      WHERE reached.namespace_id = audit_events.resource_namespace_id AND reached.id = audit_events.resource_id));
CREATE POLICY installation_permissions_blocked ON installation_permissions AS RESTRICTIVE FOR ALL TO authenticated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));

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
  UPDATE (parent_namespace_id, parent_id, archived_at, writers_can_share), DELETE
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
CREATE POLICY share_links_select_bot_installation ON share_links FOR SELECT TO bot_installation
  USING ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_with('admin')));

CREATE POLICY resources_insert_bot_installation ON resources FOR INSERT TO bot_installation
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
    AND ((kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind)
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_reaching('admin'))
      AND ((organization_namespace_id, organization_id, parent_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))
        OR EXISTS (SELECT 1 FROM authz.residual_admin_resources reached
          WHERE reached.namespace_id = resources.parent_namespace_id AND reached.id = resources.parent_id))
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.capped_kinds('admin'))))
    OR (kind = 'ownable'::authz.resource_kind
      AND archived_at IS NULL AND writers_can_share = FALSE
      AND (organization_namespace_id, organization_id) IN (SELECT * FROM authz.organizations_reaching('writer'))
      AND ((organization_namespace_id, organization_id, parent_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
        OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
          WHERE reached.namespace_id = resources.parent_namespace_id AND reached.id = resources.parent_id))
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
  UPDATE (parent_namespace_id, parent_id, archived_at, writers_can_share), DELETE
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

CREATE POLICY namespaces_bot_block ON namespaces AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY namespaces_delegated_consent ON namespaces AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY namespaces_bot_read ON namespaces AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('namespaces', 'read'::authz.list_verb)) OR id = (SELECT authz.caller_namespace()) OR reserved);

CREATE POLICY namespaces_bot_insert ON namespaces AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('namespaces', 'insert'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('grantees', 'insert'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('users', 'insert'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('platform_operators', 'insert'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('organizations', 'insert'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('invitations', 'insert'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('memberships', 'insert'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('teams', 'insert'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('team_members', 'insert'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('resources', 'insert'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('grants', 'insert'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('user_grants', 'insert'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('share_links', 'insert'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('user_blocks', 'insert'::authz.list_verb)));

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

-- The read caps of the registry tables leave out `bot`, whose permissive policies show it its own app's rows alone.
CREATE POLICY apps_bot_read ON apps AS RESTRICTIVE FOR SELECT TO bot_installation, delegated
  USING ((SELECT authz.list_allows('apps', 'read'::authz.list_verb)));

CREATE POLICY apps_bot_insert ON apps AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('apps', 'insert'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('app_registration_codes', 'insert'::authz.list_verb)));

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

CREATE POLICY app_list_versions_bot_read ON app_list_versions AS RESTRICTIVE FOR SELECT TO bot_installation, delegated
  USING ((SELECT authz.list_allows('app_list_versions', 'read'::authz.list_verb)));

CREATE POLICY app_list_versions_bot_insert ON app_list_versions AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('app_list_versions', 'insert'::authz.list_verb)));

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

CREATE POLICY app_list_entries_bot_read ON app_list_entries AS RESTRICTIVE FOR SELECT TO bot_installation, delegated
  USING ((SELECT authz.list_allows('app_list_entries', 'read'::authz.list_verb)));

CREATE POLICY app_list_entries_bot_insert ON app_list_entries AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('app_list_entries', 'insert'::authz.list_verb)));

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

CREATE POLICY app_installations_bot_read ON app_installations AS RESTRICTIVE FOR SELECT TO bot_installation, delegated
  USING ((SELECT authz.list_allows('app_installations', 'read'::authz.list_verb))
    OR ((SELECT authz.caller_kind()) = 'bot_installation'
      AND namespace_id = (SELECT NULLIF(current_setting('app.installation_namespace_id', true), '')::UUID)
      AND id = (SELECT NULLIF(current_setting('app.installation_id', true), '')::UUID)));

CREATE POLICY app_installations_bot_insert ON app_installations AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('app_installations', 'insert'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('installation_blocks', 'insert'::authz.list_verb)));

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

CREATE POLICY installation_optional_tables_bot_read ON installation_optional_tables AS RESTRICTIVE FOR SELECT TO bot_installation, delegated
  USING ((SELECT authz.list_allows('installation_optional_tables', 'read'::authz.list_verb)));

CREATE POLICY installation_optional_tables_bot_insert ON installation_optional_tables AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('installation_optional_tables', 'insert'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('audit_events', 'insert'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('platform_audit_events', 'insert'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('app_wake_endpoints', 'insert'::authz.list_verb)));

CREATE POLICY app_wake_endpoints_bot_update ON app_wake_endpoints AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('app_wake_endpoints', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('app_wake_endpoints', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('app_wake_endpoints', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('app_wake_endpoints', 'read'::authz.list_verb)));

CREATE POLICY app_wake_endpoints_bot_delete ON app_wake_endpoints AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('app_wake_endpoints', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('app_wake_endpoints', 'read'::authz.list_verb)));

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

CREATE SCHEMA authz_write;
REVOKE ALL ON SCHEMA authz_write FROM PUBLIC;
ALTER DEFAULT PRIVILEGES REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
ALTER DEFAULT PRIVILEGES FOR ROLE authz_writer REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
GRANT USAGE ON SCHEMA authz_write TO authz_writer;
GRANT USAGE ON SCHEMA authz TO authz_writer;
GRANT EXECUTE ON FUNCTION authz.administered_teams(),
  authz.caller_id(), authz.acting_installation_id(), authz.acting_installation_namespace_id(),
  authz.max_tree_depth() TO authz_writer;

GRANT INSERT, DELETE ON grantees TO authz_writer;
GRANT INSERT ON namespaces TO authz_writer;
GRANT SELECT ON grantees, users, platform_operators TO authz_writer;
GRANT UPDATE (id) ON users TO authz_writer;
GRANT SELECT ON organizations, teams, resources, grants, user_grants TO authz_writer;
GRANT SELECT (namespace_id, id) ON share_links, app_installations TO authz_writer;
GRANT UPDATE (founded_at) ON organizations TO authz_writer;
GRANT SELECT ON memberships, invitations TO authz_writer;
GRANT UPDATE (accepted_by_id) ON invitations TO authz_writer;
GRANT INSERT ON audit_events, platform_audit_events TO authz_writer;
GRANT SELECT ON audit_events TO authz_writer;
GRANT DELETE ON user_grants TO authz_writer;
GRANT INSERT (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, role)
  ON user_grants TO authz_writer;
GRANT INSERT (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, grantee_namespace_id,
    grantee_id, grantee_kind, role)
  ON grants TO authz_writer;
GRANT DELETE ON resources TO authz_writer;

-- Serializes operator grant checks and requires finite support expiry for grant and operator triggers.
CREATE FUNCTION authz_write.require_support_expiry(target_user UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  -- A row version change makes stale snapshots fail serialization.
  UPDATE public.users SET id = id WHERE id = target_user;
  IF EXISTS (
    SELECT 1 FROM public.platform_operators operator
    JOIN public.user_grants permission
      ON permission.user_id = operator.id
    WHERE operator.id = target_user
      AND (permission.expires_at IS NULL OR NOT pg_catalog.isfinite(permission.expires_at))
  ) THEN
    RAISE EXCEPTION 'support grants require a finite expiry' USING ERRCODE = 'check_violation';
  END IF;
END
$$;

-- Checks the recipient's support grant expiry after user grant writes.
CREATE FUNCTION authz_write.check_grant_support_expiry() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz_write.require_support_expiry(NEW.user_id);
  RETURN NEW;
END
$$;

-- Checks existing support grants when a platform operator identity is added or changed.
CREATE FUNCTION authz_write.check_operator_support_expiry() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz_write.require_support_expiry(NEW.id);
  RETURN NEW;
END
$$;

-- After grant insertion, rejects unbounded support access for platform operators.
CREATE TRIGGER user_grants_support_expiry AFTER INSERT ON user_grants
  FOR EACH ROW WHEN ((NEW.expires_at IS NULL OR NOT isfinite(NEW.expires_at)))
  EXECUTE FUNCTION authz_write.check_grant_support_expiry();
-- After recipient or expiry updates, rechecks unbounded support access for platform operators.
CREATE TRIGGER user_grants_update_support_expiry AFTER UPDATE ON user_grants
  FOR EACH ROW WHEN ((NEW.expires_at IS NULL OR NOT isfinite(NEW.expires_at))
    AND (OLD.user_id, OLD.expires_at)
      IS DISTINCT FROM (NEW.user_id, NEW.expires_at))
  EXECUTE FUNCTION authz_write.check_grant_support_expiry();
-- After operator insertion, requires finite expiry on that user's grants.
CREATE TRIGGER platform_operators_support_expiry AFTER INSERT ON platform_operators
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_operator_support_expiry();
-- After operator identity updates, requires finite expiry on the replacement user's grants.
CREATE TRIGGER platform_operators_update_support_expiry AFTER UPDATE ON platform_operators
  FOR EACH ROW WHEN (OLD.id IS DISTINCT FROM NEW.id)
  EXECUTE FUNCTION authz_write.check_operator_support_expiry();

GRANT SELECT ON namespaces TO authz_writer;

-- Subtype kinds conflict only on the primary key and the unique namespace, id and kind key.
CREATE FUNCTION authz_write.insert_grantee() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF TG_WHEN = 'BEFORE' THEN
    INSERT INTO public.grantees (namespace_id, id, kind)
      SELECT NEW.namespace_id, NEW.id, NEW.kind FROM public.namespaces namespace
      WHERE namespace.id = NEW.namespace_id AND NOT namespace.reserved
      ON CONFLICT DO NOTHING;
  ELSE
    INSERT INTO public.grantees (namespace_id, id, kind) VALUES (NEW.namespace_id, NEW.id, NEW.kind)
      ON CONFLICT (namespace_id, id, kind) DO NOTHING;
  END IF;
  RETURN NEW;
END
$$;

-- Removes the former grantee when its subtype row is deleted or rekeyed.
CREATE FUNCTION authz_write.delete_grantee() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  DELETE FROM public.grantees WHERE namespace_id = OLD.namespace_id AND id = OLD.id;
  RETURN NULL;
END
$$;

-- Runs after the row passed its insert policy, so a refused or skipped row writes no namespace.
CREATE FUNCTION authz_write.insert_namespace() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  INSERT INTO public.namespaces (id) VALUES (NEW.owned_namespace_id);
  RETURN NULL;
END
$$;

-- After user insertion, creates the user's owned namespace.
CREATE TRIGGER users_namespace AFTER INSERT ON users
  FOR EACH ROW EXECUTE FUNCTION authz_write.insert_namespace();
-- After installation insertion, creates the installation's owned namespace.
CREATE TRIGGER app_installations_namespace AFTER INSERT ON app_installations
  FOR EACH ROW EXECUTE FUNCTION authz_write.insert_namespace();

-- Before organization insertion, creates its grantee so the grantee foreign key holds.
CREATE TRIGGER organizations_grantee BEFORE INSERT ON organizations FOR EACH ROW EXECUTE FUNCTION authz_write.insert_grantee();
-- Before organization key updates, creates the replacement grantee the new key references.
CREATE TRIGGER organizations_grantee_key_changed BEFORE UPDATE ON organizations
  FOR EACH ROW WHEN ((OLD.namespace_id, OLD.id) IS DISTINCT FROM (NEW.namespace_id, NEW.id))
  EXECUTE FUNCTION authz_write.insert_grantee();
-- After organization deletion, removes its grantee.
CREATE TRIGGER organizations_grantee_removed AFTER DELETE ON organizations FOR EACH ROW EXECUTE FUNCTION authz_write.delete_grantee();
-- After organization key updates, removes the former grantee.
CREATE TRIGGER organizations_grantee_rekeyed AFTER UPDATE ON organizations
  FOR EACH ROW WHEN ((OLD.namespace_id, OLD.id) IS DISTINCT FROM (NEW.namespace_id, NEW.id))
  EXECUTE FUNCTION authz_write.delete_grantee();
-- Before team insertion, creates its grantee so the grantee foreign key holds.
CREATE TRIGGER teams_grantee BEFORE INSERT ON teams FOR EACH ROW EXECUTE FUNCTION authz_write.insert_grantee();
-- Before team key updates, creates the replacement grantee the new key references.
CREATE TRIGGER teams_grantee_key_changed BEFORE UPDATE ON teams
  FOR EACH ROW WHEN ((OLD.namespace_id, OLD.id) IS DISTINCT FROM (NEW.namespace_id, NEW.id))
  EXECUTE FUNCTION authz_write.insert_grantee();
-- After team deletion, removes its grantee.
CREATE TRIGGER teams_grantee_removed AFTER DELETE ON teams FOR EACH ROW EXECUTE FUNCTION authz_write.delete_grantee();
-- After team key updates, removes the former grantee.
CREATE TRIGGER teams_grantee_rekeyed AFTER UPDATE ON teams
  FOR EACH ROW WHEN ((OLD.namespace_id, OLD.id) IS DISTINCT FROM (NEW.namespace_id, NEW.id))
  EXECUTE FUNCTION authz_write.delete_grantee();
-- After share link insertion, creates its matching grantee.
CREATE TRIGGER share_links_grantee AFTER INSERT ON share_links FOR EACH ROW EXECUTE FUNCTION authz_write.insert_grantee();
-- After share link key updates, creates the replacement grantee.
CREATE TRIGGER share_links_grantee_key_changed AFTER UPDATE ON share_links
  FOR EACH ROW WHEN ((OLD.namespace_id, OLD.id) IS DISTINCT FROM (NEW.namespace_id, NEW.id))
  EXECUTE FUNCTION authz_write.insert_grantee();
-- After share link deletion, removes its grantee.
CREATE TRIGGER share_links_grantee_removed AFTER DELETE ON share_links FOR EACH ROW EXECUTE FUNCTION authz_write.delete_grantee();
-- After share link key updates, removes the former grantee.
CREATE TRIGGER share_links_grantee_rekeyed AFTER UPDATE ON share_links
  FOR EACH ROW WHEN ((OLD.namespace_id, OLD.id) IS DISTINCT FROM (NEW.namespace_id, NEW.id))
  EXECUTE FUNCTION authz_write.delete_grantee();
-- After installation insertion, creates its matching grantee.
CREATE TRIGGER app_installations_grantee AFTER INSERT ON app_installations
  FOR EACH ROW EXECUTE FUNCTION authz_write.insert_grantee();
-- After installation key updates, creates the replacement grantee.
CREATE TRIGGER app_installations_grantee_key_changed AFTER UPDATE ON app_installations
  FOR EACH ROW WHEN ((OLD.namespace_id, OLD.id) IS DISTINCT FROM (NEW.namespace_id, NEW.id))
  EXECUTE FUNCTION authz_write.insert_grantee();
-- After installation deletion, removes its grantee.
CREATE TRIGGER app_installations_grantee_removed AFTER DELETE ON app_installations
  FOR EACH ROW EXECUTE FUNCTION authz_write.delete_grantee();
-- After installation key updates, removes the former grantee.
CREATE TRIGGER app_installations_grantee_rekeyed AFTER UPDATE ON app_installations
  FOR EACH ROW WHEN ((OLD.namespace_id, OLD.id) IS DISTINCT FROM (NEW.namespace_id, NEW.id))
  EXECUTE FUNCTION authz_write.delete_grantee();

-- Rejects surviving grantees without matching subtype rows during deferred grantee checks.
CREATE FUNCTION authz_write.check_grantee_subtype() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.grantees grantee
    WHERE grantee.namespace_id = NEW.namespace_id AND grantee.id = NEW.id AND grantee.kind = NEW.kind
  ) AND NOT (CASE NEW.kind
    WHEN 'organization'::authz.grantee_kind THEN EXISTS (SELECT 1 FROM public.organizations organization
      WHERE organization.namespace_id = NEW.namespace_id AND organization.id = NEW.id)
    WHEN 'team'::authz.grantee_kind THEN EXISTS (SELECT 1 FROM public.teams team
      WHERE team.namespace_id = NEW.namespace_id AND team.id = NEW.id)
    WHEN 'link'::authz.grantee_kind THEN EXISTS (SELECT 1 FROM public.share_links link
      WHERE link.namespace_id = NEW.namespace_id AND link.id = NEW.id)
    WHEN 'installation'::authz.grantee_kind THEN EXISTS (SELECT 1 FROM public.app_installations installation
      WHERE installation.namespace_id = NEW.namespace_id AND installation.id = NEW.id)
  END) THEN
    RAISE EXCEPTION 'grantee % requires its % row', NEW.id, NEW.kind USING ERRCODE = 'check_violation';
  END IF;
  RETURN NULL;
END
$$;

-- After grantee insertion or updates, defers checking that the matching subtype exists.
CREATE CONSTRAINT TRIGGER grantees_subtype_required AFTER INSERT OR UPDATE ON grantees
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW WHEN (NEW.kind IN ('organization', 'team', 'link', 'installation'))
  EXECUTE FUNCTION authz_write.check_grantee_subtype();

-- Sets initial archive timestamps and preserves existing ones during resource writes.
CREATE FUNCTION authz.stamp_archived_at() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF NEW.archived_at IS NOT NULL THEN
    IF TG_OP = 'UPDATE' AND OLD.archived_at IS NOT NULL THEN
      NEW.archived_at := OLD.archived_at;
    ELSE
      NEW.archived_at := now();
    END IF;
  END IF;
  RETURN NEW;
END
$$;

-- Sets initial revocation timestamps and preserves existing ones during share link writes.
CREATE FUNCTION authz.stamp_revoked_at() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF NEW.revoked_at IS NOT NULL THEN
    IF TG_OP = 'UPDATE' AND OLD.revoked_at IS NOT NULL THEN
      NEW.revoked_at := OLD.revoked_at;
    ELSE
      NEW.revoked_at := now();
    END IF;
  END IF;
  RETURN NEW;
END
$$;

-- Before resource insertion or archive timestamp updates, stamps the first archive time.
CREATE TRIGGER resources_stamp_archived_at BEFORE INSERT OR UPDATE OF archived_at ON resources
  FOR EACH ROW EXECUTE FUNCTION authz.stamp_archived_at();
-- Before share link insertion or revocation timestamp updates, stamps the first revocation time.
CREATE TRIGGER share_links_stamp_revoked_at BEFORE INSERT OR UPDATE OF revoked_at ON share_links
  FOR EACH ROW EXECUTE FUNCTION authz.stamp_revoked_at();
REVOKE EXECUTE ON FUNCTION authz.stamp_archived_at(), authz.stamp_revoked_at() FROM PUBLIC, authenticated;

-- Copies parent kind and archive state during resource insertion or reparenting.
CREATE FUNCTION authz_write.copy_resource_archive() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  SELECT parent.kind, parent.archived INTO NEW.parent_kind, NEW.parent_archived
    FROM public.resources parent WHERE parent.namespace_id = NEW.parent_namespace_id AND parent.id = NEW.parent_id;
  NEW.parent_archived := coalesce(NEW.parent_archived, FALSE);
  NEW.inherits_archive := NEW.parent_archived;
  RETURN NEW;
END
$$;

-- Copies resource archive state during grant insertion or resource reassignment.
CREATE FUNCTION authz_write.copy_grant_archive() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  NEW.resource_archived := coalesce((SELECT resource.archived FROM public.resources resource
    WHERE resource.namespace_id = NEW.resource_namespace_id AND resource.id = NEW.resource_id), FALSE);
  RETURN NEW;
END
$$;

-- Refuses a grant or an edit claim whose resource the writer cannot read in the row's organization under its kind,
-- before any key of the row is checked. It reads with the writer's rights, so a hidden resource and a missing one fail alike.
CREATE FUNCTION authz_write.check_grant_resource() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.resources resource
    WHERE resource.namespace_id = NEW.resource_namespace_id AND resource.id = NEW.resource_id
      AND resource.organization_namespace_id = NEW.organization_namespace_id AND resource.organization_id = NEW.organization_id
      AND resource.kind = NEW.resource_kind) THEN
    RAISE EXCEPTION 'the row names no resource of its organization and kind' USING ERRCODE = 'foreign_key_violation';
  END IF;
  RETURN NEW;
END
$$;

-- Mirrors parent archive state into inherited archive state during resource updates.
CREATE FUNCTION authz_write.inherit_resource_archive() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  NEW.inherits_archive := NEW.parent_archived;
  RETURN NEW;
END
$$;

-- Before resource insertion, copies the parent's kind and archive state.
CREATE TRIGGER resources_copy_archive BEFORE INSERT ON resources
  FOR EACH ROW EXECUTE FUNCTION authz_write.copy_resource_archive();
-- Before resource reparenting, refreshes the parent's kind and archive state.
CREATE TRIGGER resources_move_copy_archive BEFORE UPDATE ON resources
  FOR EACH ROW WHEN ((OLD.parent_namespace_id, OLD.parent_id) IS DISTINCT FROM (NEW.parent_namespace_id, NEW.parent_id))
  EXECUTE FUNCTION authz_write.copy_resource_archive();
-- Refuses a move the writer may not make. A folder or project needs the admin role on its old and new parent, an ownable
-- the writer role on both, and other kinds stay where they are. A resource archived before and after the update stays too.
-- It reads both parents with the writer's rights, and the server's own roles move freely.
CREATE FUNCTION authz_write.check_resource_move() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  needed authz.role := CASE WHEN NEW.kind = 'ownable'::authz.resource_kind THEN 'writer'::authz.role ELSE 'admin'::authz.role END;
BEGIN
  IF current_user IN ('authenticated', 'bot_installation', 'delegated') AND (
    NEW.kind NOT IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind, 'ownable'::authz.resource_kind)
    OR (OLD.archived_at IS NOT NULL AND NEW.archived_at IS NOT NULL)
    OR (SELECT count(*) FROM public.resources parent
      WHERE ((parent.namespace_id = OLD.parent_namespace_id AND parent.id = OLD.parent_id)
          OR (parent.namespace_id = NEW.parent_namespace_id AND parent.id = NEW.parent_id))
        AND ((parent.organization_namespace_id, parent.organization_id, parent.kind) IN (SELECT * FROM authz.organization_kinds_with(needed))
          OR (needed = 'writer'::authz.role AND EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
            WHERE reached.namespace_id = parent.namespace_id AND reached.id = parent.id))
          OR (needed = 'admin'::authz.role AND EXISTS (SELECT 1 FROM authz.residual_admin_resources reached
            WHERE reached.namespace_id = parent.namespace_id AND reached.id = parent.id)))) < 2
  ) THEN
    RAISE EXCEPTION 'resource % may not move to that parent', NEW.id USING ERRCODE = 'insufficient_privilege';
  END IF;
  RETURN NEW;
END
$$;
-- Before resource reparenting, checks the writer may move it from its old parent to the new one.
CREATE TRIGGER resources_check_move BEFORE UPDATE ON resources
  FOR EACH ROW WHEN ((OLD.parent_namespace_id, OLD.parent_id) IS DISTINCT FROM (NEW.parent_namespace_id, NEW.parent_id))
  EXECUTE FUNCTION authz_write.check_resource_move();
-- Before parent archive state updates, refreshes the resource's inherited archive state.
CREATE TRIGGER resources_update_inherit_archive BEFORE UPDATE OF parent_archived ON resources
  FOR EACH ROW WHEN (OLD.parent_archived IS DISTINCT FROM NEW.parent_archived)
  EXECUTE FUNCTION authz_write.inherit_resource_archive();
-- Before grant insertion, checks the resource belongs to the grant's organization and kind.
CREATE TRIGGER grants_check_resource BEFORE INSERT ON grants
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_grant_resource();
-- Before grant insertion, copies the resource's archive state.
CREATE TRIGGER grants_copy_archive BEFORE INSERT ON grants
  FOR EACH ROW EXECUTE FUNCTION authz_write.copy_grant_archive();
-- Before grant resource reassignment, refreshes the resource's archive state.
CREATE TRIGGER grants_move_copy_archive BEFORE UPDATE ON grants
  FOR EACH ROW WHEN ((OLD.resource_namespace_id, OLD.resource_id) IS DISTINCT FROM (NEW.resource_namespace_id, NEW.resource_id))
  EXECUTE FUNCTION authz_write.copy_grant_archive();

-- Before user grant insertion, checks the resource belongs to the grant's organization and kind.
CREATE TRIGGER user_grants_check_resource BEFORE INSERT ON user_grants
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_grant_resource();
-- Before user grant insertion, copies the resource's archive state.
CREATE TRIGGER user_grants_copy_archive BEFORE INSERT ON user_grants
  FOR EACH ROW EXECUTE FUNCTION authz_write.copy_grant_archive();
-- Before user grant resource reassignment, refreshes the resource's archive state.
CREATE TRIGGER user_grants_move_copy_archive BEFORE UPDATE ON user_grants
  FOR EACH ROW WHEN ((OLD.resource_namespace_id, OLD.resource_id) IS DISTINCT FROM (NEW.resource_namespace_id, NEW.resource_id))
  EXECUTE FUNCTION authz_write.copy_grant_archive();

-- Refuses a team member whose team the writer cannot read in the member's organization, before any key of the member is
-- checked. It reads with the writer's rights, so a hidden team and a missing one fail alike.
CREATE FUNCTION authz_write.check_team_member_organization() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.teams team
    WHERE team.namespace_id = NEW.team_namespace_id AND team.id = NEW.team_id
      AND team.organization_namespace_id = NEW.organization_namespace_id AND team.organization_id = NEW.organization_id) THEN
    RAISE EXCEPTION 'a team member names no team of its organization' USING ERRCODE = 'foreign_key_violation';
  END IF;
  RETURN NEW;
END
$$;
-- Before team member insertion, checks the team belongs to the member's organization.
CREATE TRIGGER team_members_check_organization BEFORE INSERT ON team_members
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_team_member_organization();

-- Locks an existing organization to serialize tree and administrator checks.
CREATE FUNCTION authz_write.lock_organization(target_namespace UUID, target_organization UUID) RETURNS BOOLEAN
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz.refuse_repeatable_read();
  PERFORM organization.id FROM public.organizations organization
    WHERE organization.namespace_id = target_namespace AND organization.id = target_organization FOR NO KEY UPDATE;
  RETURN FOUND;
END
$$;

-- Rejects cycles and excessive depth during team insertion or hierarchy updates.
CREATE FUNCTION authz_write.check_team_parent() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  ancestor_depth INTEGER;
  descendant_depth INTEGER;
  contains_cycle BOOLEAN;
BEGIN
  PERFORM authz_write.lock_organization(NEW.organization_namespace_id, NEW.organization_id);
  WITH RECURSIVE ancestors (namespace_id, id, depth) AS (
    SELECT NEW.parent_namespace_id, NEW.parent_id, 1 WHERE NEW.parent_id IS NOT NULL
    UNION
    SELECT team.parent_namespace_id, team.parent_id, ancestors.depth + 1 FROM public.teams team
    JOIN ancestors ON team.namespace_id = ancestors.namespace_id AND team.id = ancestors.id
    WHERE team.parent_id IS NOT NULL
      AND ancestors.depth <= authz.max_tree_depth()
      AND (ancestors.namespace_id, ancestors.id) <> (NEW.namespace_id, NEW.id)
  )
  SELECT max(ancestors.depth), bool_or(ancestors.namespace_id = NEW.namespace_id AND ancestors.id = NEW.id)
    INTO ancestor_depth, contains_cycle FROM ancestors;
  IF contains_cycle THEN
    RAISE EXCEPTION 'team % would become its own ancestor', NEW.id USING ERRCODE = 'check_violation';
  END IF;
  WITH RECURSIVE descendants (namespace_id, id, depth) AS (
    SELECT NEW.namespace_id, NEW.id, 1
    UNION
    SELECT team.namespace_id, team.id, descendants.depth + 1 FROM public.teams team
    JOIN descendants ON team.parent_namespace_id = descendants.namespace_id AND team.parent_id = descendants.id
    WHERE descendants.depth <= authz.max_tree_depth()
  )
  SELECT max(descendants.depth) INTO descendant_depth FROM descendants;
  IF coalesce(ancestor_depth, 0) + descendant_depth > authz.max_tree_depth() THEN
    RAISE EXCEPTION 'team % would exceed depth %', NEW.id, authz.max_tree_depth() USING ERRCODE = 'check_violation';
  END IF;
  RETURN NEW;
END
$$;

-- Rejects cycles and excessive container depth during folder and project hierarchy writes.
CREATE FUNCTION authz_write.check_resource_parent() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  ancestor_depth INTEGER;
  descendant_depth INTEGER;
  contains_cycle BOOLEAN;
BEGIN
  PERFORM authz_write.lock_organization(NEW.organization_namespace_id, NEW.organization_id);
  WITH RECURSIVE ancestors (namespace_id, id, depth) AS (
    SELECT NEW.parent_namespace_id, NEW.parent_id, 1
    UNION
    SELECT resource.parent_namespace_id, resource.parent_id, ancestors.depth + 1 FROM public.resources resource
    JOIN ancestors ON resource.namespace_id = ancestors.namespace_id AND resource.id = ancestors.id
    WHERE resource.parent_id IS NOT NULL
      AND ancestors.depth <= authz.max_tree_depth() AND (ancestors.namespace_id, ancestors.id) <> (NEW.namespace_id, NEW.id)
  )
  SELECT max(ancestors.depth) FILTER (WHERE (ancestors.namespace_id, ancestors.id) <> (NEW.organization_namespace_id, NEW.organization_id)),
    bool_or(ancestors.namespace_id = NEW.namespace_id AND ancestors.id = NEW.id)
    INTO ancestor_depth, contains_cycle FROM ancestors;
  IF contains_cycle THEN
    RAISE EXCEPTION 'resource % would become its own ancestor', NEW.id USING ERRCODE = 'check_violation';
  END IF;
  WITH RECURSIVE descendants (namespace_id, id, depth) AS (
    SELECT NEW.namespace_id, NEW.id, 1
    UNION
    SELECT resource.namespace_id, resource.id, descendants.depth + 1 FROM public.resources resource
    JOIN descendants ON resource.parent_namespace_id = descendants.namespace_id AND resource.parent_id = descendants.id
    WHERE resource.kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind) AND descendants.depth <= authz.max_tree_depth()
  )
  SELECT max(descendants.depth) INTO descendant_depth FROM descendants;
  IF coalesce(ancestor_depth, 0) + descendant_depth > authz.max_tree_depth() THEN
    RAISE EXCEPTION 'resource % would exceed depth %', NEW.id, authz.max_tree_depth() USING ERRCODE = 'check_violation';
  END IF;
  RETURN NEW;
END
$$;

-- Before team insertion, locks its organization and checks hierarchy cycles and depth.
CREATE TRIGGER teams_shape BEFORE INSERT ON teams
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_team_parent();
-- Before team key or parent updates, rechecks hierarchy cycles and depth under an organization lock.
CREATE TRIGGER teams_update_shape BEFORE UPDATE ON teams
  FOR EACH ROW WHEN ((OLD.namespace_id, OLD.id, OLD.organization_namespace_id, OLD.organization_id,
      OLD.parent_namespace_id, OLD.parent_id)
    IS DISTINCT FROM (NEW.namespace_id, NEW.id, NEW.organization_namespace_id, NEW.organization_id,
      NEW.parent_namespace_id, NEW.parent_id))
  EXECUTE FUNCTION authz_write.check_team_parent();
-- Before folder or project insertion, checks container cycles and depth under an organization lock.
CREATE TRIGGER resources_shape BEFORE INSERT ON resources
  FOR EACH ROW WHEN (NEW.kind IN ('folder', 'project'))
  EXECUTE FUNCTION authz_write.check_resource_parent();
-- Before folder or project hierarchy updates, rechecks container cycles and depth.
CREATE TRIGGER resources_update_shape BEFORE UPDATE ON resources
  FOR EACH ROW WHEN (NEW.kind IN ('folder', 'project')
    AND (OLD.namespace_id, OLD.id, OLD.organization_namespace_id, OLD.organization_id, OLD.kind, OLD.parent_namespace_id, OLD.parent_id)
      IS DISTINCT FROM (NEW.namespace_id, NEW.id, NEW.organization_namespace_id, NEW.organization_id, NEW.kind, NEW.parent_namespace_id, NEW.parent_id))
  EXECUTE FUNCTION authz_write.check_resource_parent();

-- Detects active members with permanent organization administrator grants for founding and retention checks.
CREATE FUNCTION authz_write.has_active_admin(target_namespace UUID, target_organization UUID) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.user_grants permission
    JOIN public.memberships membership
      ON membership.organization_namespace_id = permission.organization_namespace_id
        AND membership.organization_id = permission.organization_id
        AND membership.user_id = permission.user_id
    WHERE permission.resource_namespace_id = target_namespace AND permission.resource_id = target_organization
      AND permission.organization_namespace_id = target_namespace AND permission.organization_id = target_organization
      AND permission.role = 'admin'::authz.role AND permission.expires_at IS NULL
      AND membership.state = 'active'::authz.membership_state
  )
$$;

-- Requires a surviving organization to retain an active permanent administrator during deferred checks.
CREATE FUNCTION authz_write.require_organization_admin(target_namespace UUID, target_organization UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF NOT authz_write.lock_organization(target_namespace, target_organization) THEN
    RETURN;
  END IF;
  IF NOT authz_write.has_active_admin(target_namespace, target_organization) THEN
    RAISE EXCEPTION 'organization % would lose its last admin', target_organization USING ERRCODE = 'check_violation';
  END IF;
END
$$;

-- Checks administrator retention after a permanent organization administrator grant changes or disappears.
CREATE FUNCTION authz_write.check_last_admin() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz_write.require_organization_admin(OLD.organization_namespace_id, OLD.organization_id);
  RETURN NULL;
END
$$;

-- After permanent administrator grant updates or deletion, defers checking administrator retention.
CREATE CONSTRAINT TRIGGER user_grants_last_admin AFTER UPDATE OR DELETE ON user_grants
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
  WHEN (OLD.role = 'admin' AND OLD.expires_at IS NULL
    AND (OLD.resource_namespace_id, OLD.resource_id) = (OLD.organization_namespace_id, OLD.organization_id))
  EXECUTE FUNCTION authz_write.check_last_admin();

-- Checks administrator retention after an active membership changes or disappears.
CREATE FUNCTION authz_write.check_membership_admin() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz_write.require_organization_admin(OLD.organization_namespace_id, OLD.organization_id);
  RETURN NULL;
END
$$;

-- After active membership updates or deletion, defers checking that an organization administrator remains.
CREATE CONSTRAINT TRIGGER memberships_last_admin AFTER UPDATE OR DELETE ON memberships
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW WHEN (OLD.state = 'active')
  EXECUTE FUNCTION authz_write.check_membership_admin();

-- Requires an inserted organization that still exists to have an active permanent administrator.
CREATE FUNCTION authz_write.check_founded() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM ONLY public.organizations organization
    WHERE organization.namespace_id = NEW.namespace_id AND organization.id = NEW.id
  ) THEN
    RETURN NULL;
  END IF;
  IF NOT authz_write.has_active_admin(NEW.namespace_id, NEW.id) THEN
    RAISE EXCEPTION 'organization % requires an active admin', NEW.id USING ERRCODE = 'check_violation';
  END IF;
  RETURN NULL;
END
$$;

-- After organization insertion, defers checking that an active permanent administrator exists.
CREATE CONSTRAINT TRIGGER organizations_admin_required AFTER INSERT ON organizations
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION authz_write.check_founded();

-- Rejects organization insertion when its identity already appears in organization audit history.
CREATE FUNCTION authz_write.check_organization_identifier() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.audit_events event
    WHERE event.organization_namespace_id = NEW.namespace_id AND event.organization_id = NEW.id
  ) THEN
    RAISE EXCEPTION 'organization % was deleted and its identifier is retired', NEW.id USING ERRCODE = 'unique_violation';
  END IF;
  RETURN NULL;
END
$$;

-- After organization insertion, rejects identifiers retained in organization audit history.
CREATE CONSTRAINT TRIGGER organizations_identifier_retired AFTER INSERT ON organizations
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_organization_identifier();

-- Stamps an organization's founding time on its first inserted organization administrator grant.
CREATE FUNCTION authz_write.stamp_founded_at() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  UPDATE public.organizations SET founded_at = now()
    WHERE namespace_id = NEW.organization_namespace_id AND id = NEW.organization_id AND founded_at IS NULL;
  RETURN NULL;
END
$$;

-- After organization administrator grant insertion, stamps the organization's founding time.
CREATE TRIGGER user_grants_founded AFTER INSERT ON user_grants
  FOR EACH ROW WHEN ((NEW.resource_namespace_id, NEW.resource_id) = (NEW.organization_namespace_id, NEW.organization_id) AND NEW.role = 'admin')
  EXECUTE FUNCTION authz_write.stamp_founded_at();

-- Grants organization administration when its founder joins an unfounded organization without an invitation.
CREATE FUNCTION authz_write.grant_founder_admin() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  INSERT INTO public.user_grants
    (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, role)
    SELECT organization.namespace_id, organization.id, organization.namespace_id, organization.id, 'organization'::authz.resource_kind,
      NEW.user_id, 'admin'::authz.role
    FROM public.organizations organization
    WHERE organization.namespace_id = NEW.organization_namespace_id AND organization.id = NEW.organization_id
      AND organization.created_by_id = NEW.user_id
      AND organization.founded_at IS NULL;
  RETURN NULL;
END
$$;

-- After membership insertion without an invitation, grants administration to an eligible founder.
CREATE TRIGGER memberships_founder_admin AFTER INSERT ON memberships
  FOR EACH ROW WHEN (NEW.invitation_id IS NULL) EXECUTE FUNCTION authz_write.grant_founder_admin();

-- Grants a fork's creator administration of it, the user when one is named and the installation acting alone otherwise.
CREATE FUNCTION authz_write.grant_fork_creator_admin() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF NEW.created_by_id IS NOT NULL THEN
    INSERT INTO public.user_grants
      (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, role)
      VALUES (NEW.organization_namespace_id, NEW.organization_id, NEW.namespace_id, NEW.id, NEW.kind, NEW.created_by_id,
        'admin'::authz.role);
  ELSE
    INSERT INTO public.grants
      (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, grantee_namespace_id,
        grantee_id, grantee_kind, role)
      VALUES (NEW.organization_namespace_id, NEW.organization_id, NEW.namespace_id, NEW.id, NEW.kind,
        NEW.created_by_installation_namespace_id, NEW.created_by_installation_id, 'installation'::authz.grantee_kind,
        'admin'::authz.role);
  END IF;
  RETURN NULL;
END
$$;

-- After fork insertion, grants its creator administration of it.
CREATE TRIGGER resources_fork_creator_admin AFTER INSERT ON resources
  FOR EACH ROW WHEN (NEW.kind = 'fork') EXECUTE FUNCTION authz_write.grant_fork_creator_admin();

-- Removes a user's organization grants after membership deletion.
CREATE FUNCTION authz_write.delete_membership_grants() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  DELETE FROM public.user_grants
    WHERE organization_namespace_id = OLD.organization_namespace_id AND organization_id = OLD.organization_id
      AND user_id = OLD.user_id;
  RETURN NULL;
END
$$;

-- After membership deletion, removes the departing user's grants in that organization.
CREATE TRIGGER memberships_grants_removed AFTER DELETE ON memberships
  FOR EACH ROW EXECUTE FUNCTION authz_write.delete_membership_grants();

-- Rejects invitation insertion when an existing membership still references its identity.
CREATE FUNCTION authz_write.check_invitation_reissue() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.memberships membership
    WHERE membership.invitation_namespace_id = NEW.namespace_id
      AND membership.invitation_id = NEW.id
  ) THEN
    RAISE EXCEPTION 'invitation key still belongs to a membership' USING ERRCODE = '23514';
  END IF;
  RETURN NULL;
END
$$;

-- After invitation insertion, rejects an identity still referenced by a membership.
CREATE TRIGGER invitations_reissue AFTER INSERT ON invitations
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_invitation_reissue();

-- Claims an unaccepted invitation for the user after an invited membership is inserted.
CREATE FUNCTION authz_write.accept_invitation() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  UPDATE public.invitations SET accepted_by_id = NEW.user_id
    WHERE namespace_id = NEW.invitation_namespace_id AND id = NEW.invitation_id
      AND accepted_by_id IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'invitation is no longer available' USING ERRCODE = '40001';
  END IF;
  RETURN NULL;
END
$$;

-- After invited membership insertion, records acceptance or rejects an unavailable invitation.
CREATE TRIGGER memberships_invitation_accepted AFTER INSERT ON memberships
  FOR EACH ROW WHEN (NEW.invitation_id IS NOT NULL) EXECUTE FUNCTION authz_write.accept_invitation();

-- Records actor, installation and row images for organization-scoped audit triggers.
CREATE FUNCTION authz_write.record_audit_event() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  changed RECORD;
BEGIN
  IF TG_OP = 'DELETE' THEN
    changed := OLD;
  ELSE
    changed := NEW;
  END IF;
  INSERT INTO public.audit_events
    (at, organization_namespace_id, organization_id, actor_id,
      installation_namespace_id, installation_id,
      table_name, operation, old_row, new_row)
  VALUES (
    now(), changed.organization_namespace_id, changed.organization_id,
    authz.caller_id(),
    authz.acting_installation_namespace_id(), authz.acting_installation_id(),
    TG_TABLE_NAME::text, TG_OP::authz.audit_operation,
    CASE WHEN TG_OP = 'INSERT' THEN NULL ELSE to_jsonb(OLD) END,
    CASE WHEN TG_OP = 'DELETE' THEN NULL ELSE to_jsonb(NEW) END
  );
  RETURN NULL;
END
$$;

-- Records actor, installation, the resource row's own key and row images for resource audit triggers.
CREATE FUNCTION authz_write.record_resource_audit_event() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  changed RECORD;
BEGIN
  IF TG_OP = 'DELETE' THEN
    changed := OLD;
  ELSE
    changed := NEW;
  END IF;
  INSERT INTO public.audit_events
    (at, organization_namespace_id, organization_id, actor_id,
      installation_namespace_id, installation_id, resource_namespace_id, resource_id, resource_kind,
      table_name, operation, old_row, new_row)
  VALUES (
    now(), changed.organization_namespace_id, changed.organization_id,
    authz.caller_id(),
    authz.acting_installation_namespace_id(), authz.acting_installation_id(),
    changed.namespace_id, changed.id, changed.kind,
    TG_TABLE_NAME::text, TG_OP::authz.audit_operation,
    CASE WHEN TG_OP = 'INSERT' THEN NULL ELSE to_jsonb(OLD) END,
    CASE WHEN TG_OP = 'DELETE' THEN NULL ELSE to_jsonb(NEW) END
  );
  RETURN NULL;
END
$$;

-- Records actor, installation, the granted resource and row images for grant audit triggers.
CREATE FUNCTION authz_write.record_grant_audit_event() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  changed RECORD;
BEGIN
  IF TG_OP = 'DELETE' THEN
    changed := OLD;
  ELSE
    changed := NEW;
  END IF;
  INSERT INTO public.audit_events
    (at, organization_namespace_id, organization_id, actor_id,
      installation_namespace_id, installation_id, resource_namespace_id, resource_id, resource_kind,
      table_name, operation, old_row, new_row)
  VALUES (
    now(), changed.organization_namespace_id, changed.organization_id,
    authz.caller_id(),
    authz.acting_installation_namespace_id(), authz.acting_installation_id(),
    changed.resource_namespace_id, changed.resource_id, changed.resource_kind,
    TG_TABLE_NAME::text, TG_OP::authz.audit_operation,
    CASE WHEN TG_OP = 'INSERT' THEN NULL ELSE to_jsonb(OLD) END,
    CASE WHEN TG_OP = 'DELETE' THEN NULL ELSE to_jsonb(NEW) END
  );
  RETURN NULL;
END
$$;

-- Records actor, installation, the key and kind of the root a row belongs to and row images for the audit triggers of versioned tables.
-- The arguments are the two columns holding the root key and the column holding the root's kind.
-- A row of no organization has no organization history.
CREATE FUNCTION authz_write.record_owned_audit_event() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  changed JSONB;
  root_namespace_id UUID;
  root_id UUID;
  root_kind authz.resource_kind;
BEGIN
  IF TG_OP = 'DELETE' THEN
    changed := to_jsonb(OLD);
  ELSE
    changed := to_jsonb(NEW);
  END IF;
  IF (changed ->> 'organization_id') IS NULL THEN
    RETURN NULL;
  END IF;
  root_namespace_id := (changed ->> TG_ARGV[0])::UUID;
  root_id := (changed ->> TG_ARGV[1])::UUID;
  root_kind := (changed ->> TG_ARGV[2])::authz.resource_kind;
  INSERT INTO public.audit_events
    (at, organization_namespace_id, organization_id, actor_id,
      installation_namespace_id, installation_id, resource_namespace_id, resource_id, resource_kind,
      table_name, operation, old_row, new_row)
  VALUES (
    now(), (changed ->> 'organization_namespace_id')::UUID, (changed ->> 'organization_id')::UUID,
    authz.caller_id(),
    authz.acting_installation_namespace_id(), authz.acting_installation_id(),
    root_namespace_id, root_id, root_kind,
    TG_TABLE_NAME::TEXT, TG_OP::authz.audit_operation,
    CASE WHEN TG_OP = 'INSERT' THEN NULL ELSE to_jsonb(OLD) END,
    CASE WHEN TG_OP = 'DELETE' THEN NULL ELSE to_jsonb(NEW) END
  );
  RETURN NULL;
END
$$;

-- Records actor, installation and row images for platform-scoped audit triggers.
CREATE FUNCTION authz_write.record_platform_audit_event() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  INSERT INTO public.platform_audit_events
    (at, actor_id,
      installation_namespace_id, installation_id, table_name, operation, old_row, new_row)
  VALUES (
    now(),
    authz.caller_id(),
    authz.acting_installation_namespace_id(), authz.acting_installation_id(),
    TG_TABLE_NAME::text, TG_OP::authz.audit_operation,
    CASE WHEN TG_OP = 'INSERT' THEN NULL ELSE to_jsonb(OLD) END,
    CASE WHEN TG_OP = 'DELETE' THEN NULL ELSE to_jsonb(NEW) END
  );
  RETURN NULL;
END
$$;

-- After membership insertion or deletion, records an organization audit event.
CREATE TRIGGER memberships_audit AFTER INSERT OR DELETE ON memberships
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
-- After membership updates that change the row, records an organization audit event.
CREATE TRIGGER memberships_update_audit AFTER UPDATE ON memberships
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
-- After invitation insertion or deletion, records an organization audit event.
CREATE TRIGGER invitations_audit AFTER INSERT OR DELETE ON invitations
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
-- After invitation updates that change the row, records an organization audit event.
CREATE TRIGGER invitations_update_audit AFTER UPDATE ON invitations
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
-- After team member insertion or deletion, records an organization audit event.
CREATE TRIGGER team_members_audit AFTER INSERT OR DELETE ON team_members
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
-- After team member updates that change the row, records an organization audit event.
CREATE TRIGGER team_members_update_audit AFTER UPDATE ON team_members
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
-- After grant insertion or deletion, records an organization audit event.
CREATE TRIGGER grants_audit AFTER INSERT OR DELETE ON grants
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_grant_audit_event();
-- After grant updates beyond resource archive propagation, records an organization audit event.
CREATE TRIGGER grants_update_audit AFTER UPDATE ON grants
  FOR EACH ROW WHEN (to_jsonb(OLD) - 'resource_archived' IS DISTINCT FROM to_jsonb(NEW) - 'resource_archived')
  EXECUTE FUNCTION authz_write.record_grant_audit_event();
-- After user grant insertion or deletion, records an organization audit event.
CREATE TRIGGER user_grants_audit AFTER INSERT OR DELETE ON user_grants
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_grant_audit_event();
-- After user grant updates beyond resource archive propagation, records an organization audit event.
CREATE TRIGGER user_grants_update_audit AFTER UPDATE ON user_grants
  FOR EACH ROW WHEN (to_jsonb(OLD) - 'resource_archived' IS DISTINCT FROM to_jsonb(NEW) - 'resource_archived')
  EXECUTE FUNCTION authz_write.record_grant_audit_event();
-- After share link insertion or deletion, records an organization audit event.
CREATE TRIGGER share_links_audit AFTER INSERT OR DELETE ON share_links
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
-- After share link updates that change the row, records an organization audit event.
CREATE TRIGGER share_links_update_audit AFTER UPDATE ON share_links
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
-- After user block insertion or deletion, records an organization audit event.
CREATE TRIGGER user_blocks_audit AFTER INSERT OR DELETE ON user_blocks
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
-- After user block updates that change the row, records an organization audit event.
CREATE TRIGGER user_blocks_update_audit AFTER UPDATE ON user_blocks
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
-- After installation block insertion or deletion, records an organization audit event.
CREATE TRIGGER installation_blocks_audit AFTER INSERT OR DELETE ON installation_blocks
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
-- After installation block updates that change the row, records an organization audit event.
CREATE TRIGGER installation_blocks_update_audit AFTER UPDATE ON installation_blocks
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
-- After installation insertion or deletion, records an organization audit event.
CREATE TRIGGER app_installations_audit AFTER INSERT OR DELETE ON app_installations
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
-- After installation updates that change the row, records an organization audit event.
CREATE TRIGGER app_installations_update_audit AFTER UPDATE ON app_installations
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
-- After installation permission insertion or deletion, records an organization audit event.
CREATE TRIGGER installation_permissions_audit AFTER INSERT OR DELETE ON installation_permissions
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
-- After installation permission updates that change the row, records an organization audit event.
CREATE TRIGGER installation_permissions_update_audit AFTER UPDATE ON installation_permissions
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
-- After team insertion or deletion, records an organization audit event.
CREATE TRIGGER teams_audit AFTER INSERT OR DELETE ON teams
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
-- After team updates that change the row, records an organization audit event.
CREATE TRIGGER teams_update_audit AFTER UPDATE ON teams
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
-- After resource insertion or deletion, records an organization audit event.
CREATE TRIGGER resources_audit AFTER INSERT OR DELETE ON resources
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_resource_audit_event();
-- Records one organization audit event per resource row a statement changes beyond its derived archive state.
-- Nested loops are off since the plan cached from a session's first, possibly one-row, statement would rescan one transition table per row of the other.
CREATE FUNCTION authz_write.record_resource_update_audit_events() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp SET enable_nestloop = off AS $$
BEGIN
  INSERT INTO public.audit_events
    (at, organization_namespace_id, organization_id, actor_id,
      installation_namespace_id, installation_id, resource_namespace_id, resource_id, resource_kind,
      table_name, operation, old_row, new_row)
  SELECT now(), changed.organization_namespace_id, changed.organization_id, caller.actor_id,
    caller.installation_namespace_id, caller.installation_id, changed.namespace_id, changed.id, changed.kind,
    TG_TABLE_NAME::text, 'UPDATE'::authz.audit_operation, to_jsonb(previous), to_jsonb(changed)
  FROM old_rows previous JOIN new_rows changed USING (namespace_id, id)
  CROSS JOIN (SELECT authz.caller_id() AS actor_id,
    authz.acting_installation_namespace_id() AS installation_namespace_id,
    authz.acting_installation_id() AS installation_id) caller
  WHERE (previous.namespace_id, previous.id, previous.kind, previous.organization_namespace_id, previous.organization_id,
      previous.parent_namespace_id, previous.parent_id, previous.parent_kind, previous.created_by_id,
      previous.created_by_installation_namespace_id, previous.created_by_installation_id,
      previous.archived_at, previous.writers_can_share)
    IS DISTINCT FROM (changed.namespace_id, changed.id, changed.kind, changed.organization_namespace_id, changed.organization_id,
      changed.parent_namespace_id, changed.parent_id, changed.parent_kind, changed.created_by_id,
      changed.created_by_installation_namespace_id, changed.created_by_installation_id,
      changed.archived_at, changed.writers_can_share);
  RETURN NULL;
END
$$;
-- After resource updates, records the rows changed beyond derived archive state in one statement.
CREATE TRIGGER resources_update_audit AFTER UPDATE ON resources
  REFERENCING OLD TABLE AS old_rows NEW TABLE AS new_rows
  FOR EACH STATEMENT EXECUTE FUNCTION authz_write.record_resource_update_audit_events();
-- Records a submission decision in the organization of its submission, which the decision row does not carry.
CREATE FUNCTION authz_write.record_submission_decision_audit_event() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  INSERT INTO public.audit_events
    (at, organization_namespace_id, organization_id, actor_id,
      installation_namespace_id, installation_id, resource_namespace_id, resource_id, resource_kind,
      table_name, operation, old_row, new_row)
  SELECT now(), submission.organization_namespace_id, submission.organization_id, authz.caller_id(),
    authz.acting_installation_namespace_id(), authz.acting_installation_id(), submission.namespace_id, submission.id, submission.kind,
    TG_TABLE_NAME::text, 'INSERT'::authz.audit_operation, NULL, to_jsonb(NEW)
  FROM public.resources submission
  WHERE submission.namespace_id = NEW.namespace_id AND submission.id = NEW.id;
  RETURN NULL;
END
$$;
-- After a submission is decided, records an organization audit event. Deleting the decision with its fork is audited through the submission's resource.
CREATE TRIGGER submission_decisions_audit AFTER INSERT ON submission_decisions
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_submission_decision_audit_event();
-- After app insertion or deletion, records an organization audit event.
CREATE TRIGGER apps_audit AFTER INSERT OR DELETE ON apps
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
-- After app updates that change the row, records an organization audit event.
CREATE TRIGGER apps_update_audit AFTER UPDATE ON apps
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
-- After app wake endpoint insertion or deletion, records an organization audit event.
CREATE TRIGGER app_wake_endpoints_audit AFTER INSERT OR DELETE ON app_wake_endpoints
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
-- After app wake endpoint updates that change the row, records an organization audit event.
CREATE TRIGGER app_wake_endpoints_update_audit AFTER UPDATE ON app_wake_endpoints
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
-- After user insertion or deletion, records a platform audit event.
CREATE TRIGGER users_audit AFTER INSERT OR DELETE ON users
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_platform_audit_event();
-- After user updates that change the row, records a platform audit event.
CREATE TRIGGER users_update_audit AFTER UPDATE ON users
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_platform_audit_event();
-- After namespace insertion or deletion, records a platform audit event.
CREATE TRIGGER namespaces_audit AFTER INSERT OR DELETE ON namespaces
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_platform_audit_event();
-- After namespace updates that change the row, records a platform audit event.
CREATE TRIGGER namespaces_update_audit AFTER UPDATE ON namespaces
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_platform_audit_event();
-- After platform operator insertion or deletion, records a platform audit event.
CREATE TRIGGER platform_operators_audit AFTER INSERT OR DELETE ON platform_operators
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_platform_audit_event();
-- After platform operator updates that change the row, records a platform audit event.
CREATE TRIGGER platform_operators_update_audit AFTER UPDATE ON platform_operators
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_platform_audit_event();
-- After organization insertion or deletion, records a platform audit event.
CREATE TRIGGER organizations_audit AFTER INSERT OR DELETE ON organizations
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_platform_audit_event();
-- After organization updates that change the row, records a platform audit event.
CREATE TRIGGER organizations_update_audit AFTER UPDATE ON organizations
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_platform_audit_event();

ALTER FUNCTION authz_write.require_support_expiry(UUID) OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_grant_support_expiry() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_operator_support_expiry() OWNER TO authz_writer;
ALTER FUNCTION authz_write.insert_grantee() OWNER TO authz_writer;
ALTER FUNCTION authz_write.delete_grantee() OWNER TO authz_writer;
ALTER FUNCTION authz_write.insert_namespace() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_grantee_subtype() OWNER TO authz_writer;
ALTER FUNCTION authz.stamp_archived_at() OWNER TO authz_writer;
ALTER FUNCTION authz.stamp_revoked_at() OWNER TO authz_writer;
ALTER FUNCTION authz_write.copy_resource_archive() OWNER TO authz_writer;
ALTER FUNCTION authz_write.copy_grant_archive() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_grant_resource() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_resource_move() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_team_member_organization() OWNER TO authz_writer;
ALTER FUNCTION authz_write.inherit_resource_archive() OWNER TO authz_writer;
ALTER FUNCTION authz_write.lock_organization(UUID, UUID) OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_team_parent() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_resource_parent() OWNER TO authz_writer;
ALTER FUNCTION authz_write.has_active_admin(UUID, UUID) OWNER TO authz_writer;
ALTER FUNCTION authz_write.require_organization_admin(UUID, UUID) OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_last_admin() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_membership_admin() OWNER TO authz_writer;
ALTER FUNCTION authz_write.delete_membership_grants() OWNER TO authz_writer;
ALTER FUNCTION authz_write.accept_invitation() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_invitation_reissue() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_founded() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_organization_identifier() OWNER TO authz_writer;
ALTER FUNCTION authz_write.stamp_founded_at() OWNER TO authz_writer;
ALTER FUNCTION authz_write.grant_founder_admin() OWNER TO authz_writer;
ALTER FUNCTION authz_write.grant_fork_creator_admin() OWNER TO authz_writer;
ALTER FUNCTION authz_write.record_audit_event() OWNER TO authz_writer;
ALTER FUNCTION authz_write.record_resource_audit_event() OWNER TO authz_writer;
ALTER FUNCTION authz_write.record_grant_audit_event() OWNER TO authz_writer;
ALTER FUNCTION authz_write.record_owned_audit_event() OWNER TO authz_writer;
ALTER FUNCTION authz_write.record_platform_audit_event() OWNER TO authz_writer;
ALTER FUNCTION authz_write.record_resource_update_audit_events() OWNER TO authz_writer;
ALTER FUNCTION authz_write.record_submission_decision_audit_event() OWNER TO authz_writer;

REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA authz_write FROM PUBLIC, authenticated;

GRANT SELECT ON agent_consents, app_registration_codes, apps, app_list_entries, installation_optional_tables TO authz_writer;
GRANT SELECT ON app_installations TO authz_writer;
GRANT UPDATE (name) ON apps TO authz_writer;
GRANT UPDATE (id) ON app_installations TO authz_writer;

-- Serializes deferred consent checks and rejects live allowance shares totaling above one hundred percent.
CREATE FUNCTION authz_write.check_consent_allocation() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  UPDATE public.users SET id = id WHERE id = NEW.user_id;
  IF (
    SELECT coalesce(sum(consent.allowance_percent), 0)
    FROM public.agent_consents consent
    WHERE consent.user_id = NEW.user_id
      AND (consent.expires_at IS NULL OR consent.expires_at > now())
  ) > 100 THEN
    RAISE EXCEPTION 'live consent shares exceed the agent allowance' USING ERRCODE = 'check_violation';
  END IF;
  RETURN NULL;
END
$$;
-- After consent insertion, defers checking the user's total live allowance allocation.
CREATE CONSTRAINT TRIGGER agent_consents_allocation AFTER INSERT ON agent_consents
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION authz_write.check_consent_allocation();
-- After consent updates that change the row, defers rechecking the user's live allowance allocation.
CREATE CONSTRAINT TRIGGER agent_consents_allocation_update AFTER UPDATE ON agent_consents
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
  WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.check_consent_allocation();

-- Checks registration code writes for expiry within one hour and at most one live code per app.
-- The issuing client's clock may be five minutes off, and redemption takes a code until five minutes past its expiry.
CREATE FUNCTION authz_write.check_registration_code() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  UPDATE public.apps SET name = name WHERE namespace_id = NEW.app_namespace_id AND id = NEW.app_id;
  IF NEW.expires_at < now() - interval '5 minutes' OR NEW.expires_at > now() + interval '1 hour 5 minutes' THEN
    RAISE EXCEPTION 'registration codes expire within one hour' USING ERRCODE = 'check_violation';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.app_registration_codes code
    WHERE code.app_namespace_id = NEW.app_namespace_id AND code.app_id = NEW.app_id
      AND (code.namespace_id, code.id) <> (NEW.namespace_id, NEW.id)
      AND code.expires_at >= now() - interval '5 minutes'
  ) THEN
    RAISE EXCEPTION 'an app has at most one live registration code' USING ERRCODE = 'check_violation';
  END IF;
  RETURN NULL;
END
$$;
-- After registration code insertion, defers checking expiry and uniqueness among the app's live codes.
CREATE CONSTRAINT TRIGGER app_registration_codes_live AFTER INSERT ON app_registration_codes
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION authz_write.check_registration_code();
-- After registration code updates, defers rechecking expiry and uniqueness among the app's live codes.
CREATE CONSTRAINT TRIGGER app_registration_codes_live_update AFTER UPDATE ON app_registration_codes
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
  WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.check_registration_code();

-- Serializes optional table checks against the installation's accepted app list version.
CREATE FUNCTION authz_write.check_optional_acceptance(target_namespace UUID, target_installation UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  UPDATE public.app_installations SET id = id
    WHERE namespace_id = target_namespace AND id = target_installation;
  IF EXISTS (
    SELECT 1 FROM public.installation_optional_tables acceptance
    JOIN public.app_installations installation
      ON installation.namespace_id = acceptance.installation_namespace_id
      AND installation.id = acceptance.installation_id
    WHERE acceptance.installation_namespace_id = target_namespace AND acceptance.installation_id = target_installation
      AND NOT EXISTS (
        SELECT 1 FROM public.app_list_entries entry
        WHERE entry.app_namespace_id = installation.app_namespace_id AND entry.app_id = installation.app_id
          AND entry.version = installation.accepted_version
          AND entry.table_name = acceptance.table_name AND entry.optional
      )
  ) THEN
    RAISE EXCEPTION 'optional acceptance requires an optional table in the accepted version' USING ERRCODE = 'check_violation';
  END IF;
END
$$;

-- Checks accepted list entries after optional table acceptance is inserted or updated.
CREATE FUNCTION authz_write.check_optional_table_acceptance() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz_write.check_optional_acceptance(NEW.installation_namespace_id, NEW.installation_id);
  RETURN NULL;
END
$$;

-- Rechecks optional table acceptances after the installation's app or accepted version changes.
CREATE FUNCTION authz_write.check_installation_optional_acceptance() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz_write.check_optional_acceptance(NEW.namespace_id, NEW.id);
  RETURN NULL;
END
$$;
-- After optional table acceptance insertion, defers checking the accepted list contains that optional table.
CREATE CONSTRAINT TRIGGER installation_optional_tables_valid AFTER INSERT ON installation_optional_tables
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION authz_write.check_optional_table_acceptance();
-- After optional table acceptance updates, defers rechecking the accepted list's optional table.
CREATE CONSTRAINT TRIGGER installation_optional_tables_valid_update AFTER UPDATE ON installation_optional_tables
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
  WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.check_optional_table_acceptance();
-- After installation app or version updates, defers rechecking all optional table acceptances.
CREATE CONSTRAINT TRIGGER app_installations_optional_acceptance AFTER UPDATE ON app_installations
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
  WHEN ((OLD.app_namespace_id, OLD.app_id, OLD.accepted_version) IS DISTINCT FROM (NEW.app_namespace_id, NEW.app_id, NEW.accepted_version))
  EXECUTE FUNCTION authz_write.check_installation_optional_acceptance();

-- After registration code insertion or deletion, records an organization audit event.
CREATE TRIGGER app_registration_codes_audit AFTER INSERT OR DELETE ON app_registration_codes
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
-- After registration code updates that change the row, records an organization audit event.
CREATE TRIGGER app_registration_codes_update_audit AFTER UPDATE ON app_registration_codes
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
-- After app list version insertion, records an organization audit event.
CREATE TRIGGER app_list_versions_audit AFTER INSERT ON app_list_versions
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
-- After app list entry insertion, records an organization audit event.
CREATE TRIGGER app_list_entries_audit AFTER INSERT ON app_list_entries
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
-- After optional table acceptance insertion or deletion, records an organization audit event.
CREATE TRIGGER installation_optional_tables_audit AFTER INSERT OR DELETE ON installation_optional_tables
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
-- After optional table acceptance updates that change the row, records an organization audit event.
CREATE TRIGGER installation_optional_tables_update_audit AFTER UPDATE ON installation_optional_tables
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
-- After agent consent insertion or deletion, records an organization audit event.
CREATE TRIGGER agent_consents_audit AFTER INSERT OR DELETE ON agent_consents
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
-- After agent consent updates that change the row, records an organization audit event.
CREATE TRIGGER agent_consents_update_audit AFTER UPDATE ON agent_consents
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
-- After app block insertion or deletion, records a platform audit event.
CREATE TRIGGER app_blocks_audit AFTER INSERT OR DELETE ON app_blocks
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_platform_audit_event();
-- After app block updates that change the row, records a platform audit event.
CREATE TRIGGER app_blocks_update_audit AFTER UPDATE ON app_blocks
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_platform_audit_event();

ALTER FUNCTION authz_write.check_consent_allocation() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_registration_code() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_optional_acceptance(UUID, UUID) OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_optional_table_acceptance() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_installation_optional_acceptance() OWNER TO authz_writer;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA authz_write FROM PUBLIC, anon, authenticated, bot_installation, bot, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;

CREATE TABLE platform_user_blocks (
  id UUID PRIMARY KEY,
  expires_at TIMESTAMPTZ,
  reason TEXT NOT NULL CHECK (reason <> '' AND length(reason) <= 255),
  session_id UUID
);
COMMENT ON TABLE platform_user_blocks IS 'Platform-wide user blocks imposed by operators or the abuse service.';
COMMENT ON COLUMN platform_user_blocks.id IS 'Identifier of the blocked user.';
COMMENT ON COLUMN platform_user_blocks.expires_at IS 'Time the block ends, or `NULL` for an indefinite block.';
COMMENT ON COLUMN platform_user_blocks.reason IS 'Why the block was imposed, a nonempty label of at most 255 characters.';
COMMENT ON COLUMN platform_user_blocks.session_id IS 'Login session the blocked behaviour happened on, or `NULL` when none.';
ALTER TABLE platform_user_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE platform_user_blocks FORCE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE platform_user_blocks
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
GRANT SELECT, INSERT, UPDATE (expires_at), DELETE ON platform_user_blocks TO authenticated;
GRANT SELECT ON platform_user_blocks TO delegated, authz_owner;
CREATE POLICY platform_user_blocks_operator_select ON platform_user_blocks FOR SELECT TO authenticated
  USING (id = (SELECT authz.caller_id()) OR (SELECT authz.is_platform_operator()));
CREATE POLICY platform_user_blocks_operator_insert ON platform_user_blocks FOR INSERT TO authenticated
  WITH CHECK ((SELECT authz.is_platform_operator()));
CREATE POLICY platform_user_blocks_operator_update ON platform_user_blocks FOR UPDATE TO authenticated
  USING ((SELECT authz.is_platform_operator())) WITH CHECK ((SELECT authz.is_platform_operator()));
CREATE POLICY platform_user_blocks_operator_delete ON platform_user_blocks FOR DELETE TO authenticated
  USING ((SELECT authz.is_platform_operator()));
CREATE POLICY platform_user_blocks_own_select ON platform_user_blocks FOR SELECT TO delegated
  USING (id = (SELECT authz.caller_id()));

-- Reports whether the acting user has no active platform block for restrictive access policies.
CREATE FUNCTION authz.user_unblocked() RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT NOT EXISTS (
    SELECT 1 FROM public.platform_user_blocks block
    WHERE block.id = (SELECT authz.user_id())
      AND (block.expires_at IS NULL OR block.expires_at > now())
  )
$$;
ALTER FUNCTION authz.user_unblocked() OWNER TO authz_owner;
REVOKE ALL ON FUNCTION authz.user_unblocked()
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
GRANT EXECUTE ON FUNCTION authz.user_unblocked() TO authenticated, bot_installation, delegated;

-- Inserting or deleting a platform user block records its row image in the platform audit log.
CREATE TRIGGER platform_user_blocks_audit AFTER INSERT OR DELETE ON platform_user_blocks
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_platform_audit_event();
-- Changing a platform user block records both row images in the platform audit log.
CREATE TRIGGER platform_user_blocks_update_audit AFTER UPDATE ON platform_user_blocks
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_platform_audit_event();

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

GRANT USAGE ON SCHEMA authz TO account_service, enrolment_service, account_auditor, abuse_service;
-- Attestation assurance levels recorded for enrolled device public keys.
CREATE TYPE authz.device_attestation AS ENUM ('chip-proven', 'app-attested', 'unproven');
-- Account lifecycle, permission and application operations recorded in account events.
CREATE TYPE authz.account_operation AS ENUM (
  'logged_in', 'logged_out', 'session_revoked', 'token_replayed',
  'ended_by_owner', 'ended_all', 'ended_others', 'ended_by_ban',
  'capability_minted', 'permission_change', 'banned', 'ban_lifted',
  'bot_registered', 'bot_list_registered', 'bot_key_rotated', 'bot_removed', 'bot_login_refused'
);

CREATE TABLE login_sessions (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  current_refresh_hash BYTEA NOT NULL CHECK (octet_length(current_refresh_hash) = 32),
  idle_deadline TIMESTAMPTZ NOT NULL,
  absolute_deadline TIMESTAMPTZ NOT NULL,
  revoked_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  refreshed_at TIMESTAMPTZ,
  provider TEXT NOT NULL CHECK (provider ~ '^[a-z][a-z0-9_]{0,62}$'),
  issuer TEXT NOT NULL CHECK (issuer LIKE 'https://%' AND length(issuer) <= 2048),
  verified_email TEXT CHECK (verified_email <> '' AND length(verified_email) <= 320),
  CHECK (created_at <= idle_deadline AND idle_deadline <= absolute_deadline),
  CHECK (refreshed_at >= created_at),
  CHECK (revoked_at >= created_at)
);
COMMENT ON TABLE login_sessions IS 'User login sessions with refresh credentials and expiration deadlines.';
COMMENT ON COLUMN login_sessions.id IS 'Session identifier supplied by the account service.';
COMMENT ON COLUMN login_sessions.user_id IS 'User who owns the login session.';
COMMENT ON COLUMN login_sessions.current_refresh_hash IS 'Current 32-byte refresh credential hash checked during rotation.';
COMMENT ON COLUMN login_sessions.idle_deadline IS 'Idle expiration time extended by successful refreshes within the absolute deadline.';
COMMENT ON COLUMN login_sessions.absolute_deadline IS 'Final expiration time that session refreshes cannot extend.';
COMMENT ON COLUMN login_sessions.revoked_at IS 'Time the session was revoked, or `NULL` while unrevoked.';
COMMENT ON COLUMN login_sessions.created_at IS 'Session creation time, defaulting to the current transaction time.';
COMMENT ON COLUMN login_sessions.refreshed_at IS 'Time of the last successful refresh, or `NULL` before the first refresh.';
COMMENT ON COLUMN login_sessions.provider IS 'Login provider name using lowercase letters, digits and underscores.';
COMMENT ON COLUMN login_sessions.issuer IS 'HTTPS issuer address recorded when the session is created.';
COMMENT ON COLUMN login_sessions.verified_email IS 'Email address the login provider verified, in the provider''s case and at most 320 characters, or `NULL` when it gave none.';
-- Supports session visibility and bulk revocation by user, plus cascading user deletion.
CREATE INDEX ON login_sessions(user_id);
ALTER TABLE login_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE login_sessions FORCE ROW LEVEL SECURITY;

CREATE TABLE login_provider_tokens (
  id UUID PRIMARY KEY REFERENCES login_sessions(id) ON DELETE CASCADE,
  token_issuer TEXT NOT NULL CHECK (token_issuer LIKE 'https://%' AND length(token_issuer) <= 2048),
  access_token TEXT NOT NULL CHECK (access_token <> '' AND octet_length(access_token) <= 16384),
  refresh_token TEXT CHECK (refresh_token <> '' AND octet_length(refresh_token) <= 16384),
  expires_at TIMESTAMPTZ
);
COMMENT ON TABLE login_provider_tokens IS 'Provider tokens stored for individual login sessions.';
COMMENT ON COLUMN login_provider_tokens.id IS 'Login session whose provider tokens are stored.';
COMMENT ON COLUMN login_provider_tokens.token_issuer IS 'HTTPS address of the token issuer.';
COMMENT ON COLUMN login_provider_tokens.access_token IS 'Nonempty provider access token of at most 16384 bytes.';
COMMENT ON COLUMN login_provider_tokens.refresh_token IS 'Optional provider refresh token of at most 16384 bytes.';
COMMENT ON COLUMN login_provider_tokens.expires_at IS 'Provider token expiration time supplied by the account service, if known.';
ALTER TABLE login_provider_tokens ENABLE ROW LEVEL SECURITY;
ALTER TABLE login_provider_tokens FORCE ROW LEVEL SECURITY;

CREATE TABLE device_enrolments (
  id BYTEA PRIMARY KEY CHECK (octet_length(id) = 32),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  session_id UUID NOT NULL,
  enrolled_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  last_seen TIMESTAMPTZ NOT NULL DEFAULT now(),
  revoked_at TIMESTAMPTZ,
  public_key BYTEA NOT NULL CHECK (octet_length(public_key) BETWEEN 1 AND 4096),
  attestation authz.device_attestation NOT NULL,
  unrestricted BOOLEAN NOT NULL DEFAULT false,
  UNIQUE (id, unrestricted),
  CHECK (last_seen >= enrolled_at),
  CHECK (revoked_at >= enrolled_at)
);
COMMENT ON TABLE device_enrolments IS 'Device public keys enrolled by users through active login sessions.';
COMMENT ON COLUMN device_enrolments.id IS 'SHA-256 digest of the enrolled public key.';
COMMENT ON COLUMN device_enrolments.user_id IS 'User who owns the enrolled device.';
COMMENT ON COLUMN device_enrolments.session_id IS 'Login session used for enrolment or the latest renewal.';
COMMENT ON COLUMN device_enrolments.enrolled_at IS 'Time the device was enrolled, defaulting to the current transaction time.';
COMMENT ON COLUMN device_enrolments.last_seen IS 'Time of enrolment or the most recent device renewal.';
COMMENT ON COLUMN device_enrolments.revoked_at IS 'Time the enrolment was revoked, or `NULL` while unrevoked.';
COMMENT ON COLUMN device_enrolments.public_key IS 'Enrolled public key bytes, between 1 and 4096 bytes long.';
COMMENT ON COLUMN device_enrolments.attestation IS 'Attestation level of `chip-proven`, `app-attested` or `unproven`.';
COMMENT ON COLUMN device_enrolments.unrestricted IS 'Whether the device scope permits every table and verb.';
-- Supports device listings and visibility by owner, plus cascading user deletion.
CREATE INDEX ON device_enrolments(user_id);
ALTER TABLE device_enrolments ENABLE ROW LEVEL SECURITY;
ALTER TABLE device_enrolments FORCE ROW LEVEL SECURITY;

CREATE TABLE device_enrolment_scopes (
  enrolment_id BYTEA NOT NULL,
  table_name TEXT NOT NULL CHECK ((table_name ~ '^[a-z_][a-z0-9_]*$') AND length(table_name) <= 63),
  verb authz.list_verb NOT NULL,
  enrolment_unrestricted BOOLEAN NOT NULL GENERATED ALWAYS AS (false) STORED,
  PRIMARY KEY (enrolment_id, table_name, verb),
  FOREIGN KEY (enrolment_id, enrolment_unrestricted)
    REFERENCES device_enrolments(id, unrestricted) ON DELETE CASCADE ON UPDATE RESTRICT
);
COMMENT ON TABLE device_enrolment_scopes IS 'Explicit table and verb permissions for restricted device enrolments.';
COMMENT ON COLUMN device_enrolment_scopes.enrolment_id IS 'Restricted device enrolment receiving this permission.';
COMMENT ON COLUMN device_enrolment_scopes.table_name IS 'Table name covered by the device permission.';
COMMENT ON COLUMN device_enrolment_scopes.verb IS 'Operation permitted on the named table.';
COMMENT ON COLUMN device_enrolment_scopes.enrolment_unrestricted IS 'Constant `false` linking the permission only to a restricted enrolment.';
ALTER TABLE device_enrolment_scopes ENABLE ROW LEVEL SECURITY;
ALTER TABLE device_enrolment_scopes FORCE ROW LEVEL SECURITY;

CREATE TABLE device_certificates (
  id BYTEA PRIMARY KEY CHECK (octet_length(id) = 16),
  enrolment_id BYTEA NOT NULL REFERENCES device_enrolments(id) ON DELETE CASCADE,
  issuer BYTEA NOT NULL CHECK (octet_length(issuer) = 32),
  expires_at TIMESTAMPTZ NOT NULL
);
COMMENT ON TABLE device_certificates IS 'Issued device certificates linked to their enrolled public keys.';
COMMENT ON COLUMN device_certificates.id IS 'Certificate serial encoded in 16 bytes.';
COMMENT ON COLUMN device_certificates.enrolment_id IS 'Device enrolment certified by this certificate.';
COMMENT ON COLUMN device_certificates.issuer IS '32-byte identifier of the certificate issuer.';
COMMENT ON COLUMN device_certificates.expires_at IS 'Time the issued certificate expires.';
-- Supports device certificate listings, revocation retention and cascading enrolment deletion.
CREATE INDEX ON device_certificates(enrolment_id);
-- Supports certificate expiration queries within an issuer.
CREATE INDEX ON device_certificates(issuer, expires_at);
ALTER TABLE device_certificates ENABLE ROW LEVEL SECURITY;
ALTER TABLE device_certificates FORCE ROW LEVEL SECURITY;

CREATE TABLE device_certificate_numbers (
  id BYTEA PRIMARY KEY CHECK (octet_length(id) = 32),
  last_number BIGINT NOT NULL CHECK (last_number > 0)
);
COMMENT ON TABLE device_certificate_numbers IS 'Per-issuer counters used to allocate device certificate numbers.';
COMMENT ON COLUMN device_certificate_numbers.id IS '32-byte identifier of the issuer whose counter is stored.';
COMMENT ON COLUMN device_certificate_numbers.last_number IS 'Most recently allocated positive certificate number for the issuer.';
ALTER TABLE device_certificate_numbers ENABLE ROW LEVEL SECURITY;
ALTER TABLE device_certificate_numbers FORCE ROW LEVEL SECURITY;

CREATE TABLE revoked_device_certificates (
  issuer BYTEA NOT NULL CHECK (octet_length(issuer) = 32),
  serial BYTEA NOT NULL CHECK (octet_length(serial) = 16),
  revoked_at TIMESTAMPTZ NOT NULL,
  expires_at TIMESTAMPTZ NOT NULL,
  PRIMARY KEY (issuer, serial)
);
COMMENT ON TABLE revoked_device_certificates IS 'Revoked device certificates retained through expiration and acceptance skew.';
COMMENT ON COLUMN revoked_device_certificates.issuer IS '32-byte identifier of the revoked certificate''s issuer.';
COMMENT ON COLUMN revoked_device_certificates.serial IS 'Revoked certificate serial encoded in 16 bytes.';
COMMENT ON COLUMN revoked_device_certificates.revoked_at IS 'Time certificate revocation was recorded.';
COMMENT ON COLUMN revoked_device_certificates.expires_at IS 'Certificate expiration time used with acceptance skew to determine retention.';
-- Supports purging certificate revocations past expiration and acceptance skew.
CREATE INDEX ON revoked_device_certificates(expires_at);
ALTER TABLE revoked_device_certificates ENABLE ROW LEVEL SECURITY;
ALTER TABLE revoked_device_certificates FORCE ROW LEVEL SECURITY;

CREATE TABLE account_events (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  at TIMESTAMPTZ NOT NULL DEFAULT now(),
  operation authz.account_operation NOT NULL,
  session_id UUID,
  user_id UUID,
  app_namespace_id UUID,
  app_id UUID,
  installation_namespace_id UUID,
  installation_id UUID,
  operator_id UUID,
  table_name TEXT CHECK (table_name <> '' AND length(table_name) <= 63),
  row_namespace_id UUID,
  row_id UUID,
  subject_namespace_id UUID,
  subject_id UUID,
  provider TEXT CHECK (provider ~ '^[a-z][a-z0-9_]{0,62}$'),
  issuer TEXT CHECK (issuer LIKE 'https://%' AND length(issuer) <= 2048),
  reason TEXT CHECK (reason <> '' AND length(reason) <= 255),
  CHECK ((app_namespace_id IS NULL) = (app_id IS NULL)),
  CHECK ((installation_namespace_id IS NULL) = (installation_id IS NULL)),
  CHECK (user_id IS NULL OR app_id IS NULL),
  CHECK (user_id IS NULL OR installation_id IS NULL),
  CHECK (app_id IS NULL OR installation_id IS NULL),
  CHECK (row_namespace_id IS NULL OR row_id IS NOT NULL),
  CHECK ((subject_namespace_id IS NULL) = (subject_id IS NULL)),
  CHECK (row_id IS NULL OR table_name IS NOT NULL)
);
COMMENT ON TABLE account_events IS 'Account lifecycle and permission events recorded for auditing.';
COMMENT ON COLUMN account_events.id IS 'Database-generated account event identifier.';
COMMENT ON COLUMN account_events.at IS 'Event time, defaulting to the current transaction time.';
COMMENT ON COLUMN account_events.operation IS 'Account operation classified by the `authz.account_operation` enumeration.';
COMMENT ON COLUMN account_events.session_id IS 'Login session associated with the event, if present.';
COMMENT ON COLUMN account_events.user_id IS 'User associated with the event, mutually exclusive with an app or installation.';
COMMENT ON COLUMN account_events.app_namespace_id IS 'Namespace of the app associated with the event.';
COMMENT ON COLUMN account_events.app_id IS 'Identifier of the app within its recorded namespace.';
COMMENT ON COLUMN account_events.installation_namespace_id IS 'Namespace of the installation associated with the event.';
COMMENT ON COLUMN account_events.installation_id IS 'Identifier of the installation within its recorded namespace.';
COMMENT ON COLUMN account_events.operator_id IS 'Operator identifier supplied for the audited action, if present.';
COMMENT ON COLUMN account_events.table_name IS 'Name of the affected table, required when a row identifier is recorded.';
COMMENT ON COLUMN account_events.row_namespace_id IS 'Namespace of the affected row, when the row has a namespace.';
COMMENT ON COLUMN account_events.row_id IS 'Identifier of the affected row in the named table.';
COMMENT ON COLUMN account_events.subject_namespace_id IS 'Namespace of the subject associated with the event.';
COMMENT ON COLUMN account_events.subject_id IS 'Identifier of the subject within its recorded namespace.';
COMMENT ON COLUMN account_events.provider IS 'Login provider name attached to the event, if present.';
COMMENT ON COLUMN account_events.issuer IS 'HTTPS login issuer address attached to the event, if present.';
COMMENT ON COLUMN account_events.reason IS 'Why the event happened, a nonempty label of at most 255 characters, if present.';
-- Supports chronological account event queries and visibility by user.
CREATE INDEX ON account_events(user_id, at);
-- Supports account event lookups by login session and operation.
CREATE INDEX ON account_events(session_id, operation);
ALTER TABLE account_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE account_events FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE login_sessions, login_provider_tokens, device_enrolments, device_enrolment_scopes, device_certificates,
  device_certificate_numbers, revoked_device_certificates, account_events
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service;
REVOKE UPDATE, DELETE, TRUNCATE ON account_events FROM authz_owner, authz_writer;
REVOKE ALL ON SEQUENCE account_events_id_seq
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service;
GRANT SELECT, INSERT, UPDATE, DELETE ON login_sessions, login_provider_tokens, device_enrolments, device_enrolment_scopes, device_certificates,
  revoked_device_certificates TO authz_owner;
GRANT SELECT, INSERT, UPDATE ON device_certificate_numbers TO authz_owner;
GRANT SELECT, INSERT ON account_events TO authz_owner;
GRANT USAGE ON SEQUENCE account_events_id_seq TO authz_owner;
GRANT SELECT (id, user_id, idle_deadline, absolute_deadline, revoked_at, created_at, refreshed_at, provider, issuer)
  ON login_sessions TO authenticated;
GRANT SELECT (id, user_id, session_id, enrolled_at, last_seen, revoked_at, public_key, attestation, unrestricted)
  ON device_enrolments TO authenticated;
GRANT SELECT ON device_certificates, device_enrolment_scopes, account_events TO authenticated;
CREATE POLICY login_sessions_own_select ON login_sessions FOR SELECT TO authenticated
  USING (user_id = (SELECT authz.caller_id()));
CREATE POLICY device_enrolments_own_select ON device_enrolments FOR SELECT TO authenticated
  USING (user_id = (SELECT authz.caller_id()));
CREATE POLICY device_certificates_own_select ON device_certificates FOR SELECT TO authenticated
  USING (enrolment_id IN (SELECT enrolment.id FROM device_enrolments enrolment WHERE enrolment.user_id = (SELECT authz.caller_id())));
CREATE POLICY device_enrolment_scopes_own_select ON device_enrolment_scopes FOR SELECT TO authenticated
  USING (enrolment_id IN (SELECT enrolment.id FROM device_enrolments enrolment WHERE enrolment.user_id = (SELECT authz.caller_id())));
CREATE POLICY account_events_own_select ON account_events FOR SELECT TO authenticated
  USING (user_id = (SELECT authz.caller_id()) OR (SELECT authz.is_platform_operator()));

-- The case a refresh met. `unknown` names no stored session, `replayed` presented a rotated-out hash and revoked the session.
CREATE TYPE authz.login_refresh AS ENUM ('rotated', 'unknown', 'revoked', 'lapsed', 'blocked', 'replayed');

-- The account operations that end a login session, recorded as the cause of its revocation.
CREATE DOMAIN authz.session_end AS authz.account_operation
  CHECK (VALUE IS NOT NULL AND VALUE IN ('logged_out'::authz.account_operation, 'session_revoked'::authz.account_operation,
    'token_replayed'::authz.account_operation, 'ended_by_owner'::authz.account_operation,
    'ended_all'::authz.account_operation, 'ended_others'::authz.account_operation,
    'ended_by_ban'::authz.account_operation));

-- Creates a login session for `account_service` after locking the user and rejecting active blocks.
CREATE FUNCTION authz.create_login_session(target_session UUID, target_user UUID, refresh_hash BYTEA, idle_until TIMESTAMPTZ, absolute_until TIMESTAMPTZ, login_provider TEXT, login_issuer TEXT, login_email TEXT) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz.refuse_repeatable_read();
  PERFORM person.id FROM public.users person WHERE person.id = target_user FOR UPDATE;
  IF NOT FOUND OR EXISTS (SELECT 1 FROM public.platform_user_blocks block WHERE block.id = target_user AND (block.expires_at IS NULL OR block.expires_at > now())) THEN
    RAISE EXCEPTION 'account is unavailable' USING ERRCODE = 'check_violation';
  END IF;
  INSERT INTO public.login_sessions(id,user_id,current_refresh_hash,idle_deadline,absolute_deadline,provider,issuer,verified_email)
    VALUES (target_session,target_user,refresh_hash,idle_until,absolute_until,login_provider,login_issuer,login_email);
END
$$;

-- Returns the requested login session, including its refresh hash, to `account_service`.
CREATE FUNCTION authz.login_session(target_session UUID) RETURNS SETOF public.login_sessions
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT session.* FROM public.login_sessions session WHERE session.id = target_session
$$;

-- Returns a user's unrevoked sessions with both deadlines ahead, oldest first, to `account_service`.
CREATE FUNCTION authz.login_sessions_of(target_user UUID) RETURNS SETOF public.login_sessions
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT session.* FROM public.login_sessions session
    WHERE session.user_id = target_user AND session.revoked_at IS NULL
      AND session.idle_deadline > now() AND session.absolute_deadline > now()
    ORDER BY session.created_at, session.id
$$;

-- Locks a session's user, and the session when it is live, until the transaction ends, so every revocation of the session
-- waits for that end, and answers `account_service` whether the session is unrevoked with both deadlines ahead.
CREATE FUNCTION authz.lock_login_session(target_session UUID) RETURNS BOOLEAN
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  target_user UUID;
BEGIN
  PERFORM authz.refuse_repeatable_read();
  SELECT stored.user_id INTO target_user FROM public.login_sessions stored WHERE stored.id = target_session;
  PERFORM person.id FROM public.users person WHERE person.id = target_user FOR UPDATE;
  PERFORM stored.id FROM public.login_sessions stored
    WHERE stored.id = target_session AND stored.revoked_at IS NULL
      AND stored.idle_deadline > now() AND stored.absolute_deadline > now() FOR UPDATE;
  RETURN FOUND;
END
$$;

-- Rotates a live session's refresh hash for `account_service`, revoking it on a hash mismatch, and answers the case it met.
CREATE FUNCTION authz.refresh_login_session(target_session UUID, expected_hash BYTEA, next_hash BYTEA, idle_until TIMESTAMPTZ) RETURNS authz.login_refresh
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  target_user UUID;
  session public.login_sessions%ROWTYPE;
BEGIN
  PERFORM authz.refuse_repeatable_read();
  SELECT stored.user_id INTO target_user FROM public.login_sessions stored WHERE stored.id = target_session;
  PERFORM person.id FROM public.users person WHERE person.id = target_user FOR UPDATE;
  SELECT stored.* INTO session FROM public.login_sessions stored WHERE stored.id = target_session FOR UPDATE;
  IF NOT FOUND THEN
    RETURN 'unknown'::authz.login_refresh;
  END IF;
  IF session.revoked_at IS NOT NULL THEN
    RETURN 'revoked'::authz.login_refresh;
  END IF;
  IF session.idle_deadline <= now() OR session.absolute_deadline <= now() THEN
    RETURN 'lapsed'::authz.login_refresh;
  END IF;
  IF EXISTS (SELECT 1 FROM public.platform_user_blocks block WHERE block.id = target_user AND (block.expires_at IS NULL OR block.expires_at > now())) THEN
    RETURN 'blocked'::authz.login_refresh;
  END IF;
  IF session.current_refresh_hash IS DISTINCT FROM expected_hash THEN
    UPDATE public.login_sessions SET revoked_at = now() WHERE id = target_session;
    INSERT INTO public.account_events(operation,session_id,user_id)
      VALUES ('token_replayed'::authz.account_operation,target_session,target_user);
    DELETE FROM public.login_provider_tokens WHERE id = target_session;
    RETURN 'replayed'::authz.login_refresh;
  END IF;
  UPDATE public.login_sessions SET current_refresh_hash = next_hash,
    idle_deadline = least(idle_until, absolute_deadline), refreshed_at = now() WHERE id = target_session;
  RETURN 'rotated'::authz.login_refresh;
END
$$;

-- Revokes one session, records the cause as its account event and deletes its provider tokens for `account_service` and
-- device revocation.
CREATE FUNCTION authz.revoke_login_session(target_session UUID, cause authz.session_end) RETURNS BOOLEAN
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  target_user UUID;
  changed BOOLEAN;
BEGIN
  PERFORM authz.refuse_repeatable_read();
  SELECT session.user_id INTO target_user FROM public.login_sessions session WHERE session.id = target_session;
  PERFORM person.id FROM public.users person WHERE person.id = target_user FOR UPDATE;
  UPDATE public.login_sessions SET revoked_at = now() WHERE id = target_session AND revoked_at IS NULL;
  changed := FOUND;
  IF changed THEN
    INSERT INTO public.account_events(operation,session_id,user_id) VALUES (cause,target_session,target_user);
  END IF;
  DELETE FROM public.login_provider_tokens WHERE id = target_session;
  RETURN changed;
END
$$;

-- Revokes a user's sessions except an optional exemption, records the cause as an account event of each, clears their
-- tokens and answers the revoked sessions for account service calls and platform block triggers.
CREATE FUNCTION authz.revoke_login_sessions(target_user UUID, cause authz.session_end, except_session UUID DEFAULT NULL) RETURNS SETOF UUID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz.refuse_repeatable_read();
  PERFORM person.id FROM public.users person WHERE person.id = target_user FOR UPDATE;
  RETURN QUERY WITH ended AS (
      UPDATE public.login_sessions SET revoked_at = now()
        WHERE user_id = target_user AND id IS DISTINCT FROM except_session AND revoked_at IS NULL
        RETURNING id
    )
    INSERT INTO public.account_events AS event (operation,session_id,user_id)
      SELECT cause,ended.id,target_user FROM ended
      RETURNING event.session_id;
  DELETE FROM public.login_provider_tokens token USING public.login_sessions session
    WHERE token.id = session.id AND session.user_id = target_user AND session.id IS DISTINCT FROM except_session;
END
$$;

-- Revokes every unrevoked session of every user, records a `session_revoked` account event of each, deletes every provider
-- token and answers each revoked session with its user, for `account_service` on a database whose restore revived rotated
-- refresh hashes.
CREATE FUNCTION authz.revoke_every_login_session() RETURNS TABLE(user_id UUID, session_id UUID)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz.refuse_repeatable_read();
  PERFORM person.id FROM public.users person
    WHERE EXISTS (SELECT 1 FROM public.login_sessions session WHERE session.user_id = person.id AND session.revoked_at IS NULL)
    ORDER BY person.id FOR UPDATE;
  RETURN QUERY WITH ended AS (
      UPDATE public.login_sessions session SET revoked_at = now() WHERE session.revoked_at IS NULL
        RETURNING session.id, session.user_id
    )
    INSERT INTO public.account_events AS event (operation,session_id,user_id)
      SELECT 'session_revoked'::authz.account_operation,ended.id,ended.user_id FROM ended
      RETURNING event.user_id, event.session_id;
  DELETE FROM public.login_provider_tokens;
END
$$;

-- Stores or replaces provider tokens for `account_service` only while the session is live.
CREATE FUNCTION authz.store_provider_tokens(target_session UUID, token_issuer TEXT, access_value TEXT, refresh_value TEXT, expires TIMESTAMPTZ) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz.refuse_repeatable_read();
  PERFORM session.id FROM public.login_sessions session
    WHERE session.id = target_session AND session.revoked_at IS NULL
      AND session.idle_deadline > now() AND session.absolute_deadline > now() FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'session is unavailable' USING ERRCODE = 'check_violation';
  END IF;
  INSERT INTO public.login_provider_tokens(id,token_issuer,access_token,refresh_token,expires_at)
    VALUES (target_session,store_provider_tokens.token_issuer,access_value,refresh_value,expires)
    ON CONFLICT (id) DO UPDATE SET token_issuer=excluded.token_issuer,access_token=excluded.access_token,
      refresh_token=excluded.refresh_token,expires_at=excluded.expires_at;
END
$$;

-- Returns a session's stored provider tokens to `account_service`.
CREATE FUNCTION authz.provider_tokens(target_session UUID) RETURNS SETOF public.login_provider_tokens
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT token.* FROM public.login_provider_tokens token WHERE token.id = target_session
$$;

-- Deletes a session's stored provider tokens at the request of `account_service`.
CREATE FUNCTION authz.delete_provider_tokens(target_session UUID) RETURNS VOID
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  DELETE FROM public.login_provider_tokens WHERE id = target_session
$$;

-- Appends an account event for `account_auditor` and returns its generated identifier.
CREATE FUNCTION authz.record_account_event(event_operation authz.account_operation, event_session UUID, event_user UUID,
  event_app_namespace UUID, event_app UUID, event_installation_namespace UUID, event_installation UUID,
  event_operator UUID, event_table TEXT, event_row_namespace UUID, event_row UUID, event_subject_namespace UUID,
  event_subject UUID, event_provider TEXT, event_issuer TEXT, event_reason TEXT) RETURNS BIGINT
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  INSERT INTO public.account_events(operation,session_id,user_id,app_namespace_id,app_id,installation_namespace_id,installation_id,
    operator_id,table_name,row_namespace_id,row_id,subject_namespace_id,subject_id,provider,issuer,reason)
  VALUES (event_operation,event_session,event_user,event_app_namespace,event_app,event_installation_namespace,event_installation,
    event_operator,event_table,event_row_namespace,event_row,event_subject_namespace,event_subject,event_provider,event_issuer,event_reason)
  RETURNING id
$$;

-- Returns a session's account events to `account_auditor` and `account_service`.
CREATE FUNCTION authz.account_events_for_session(target_session UUID) RETURNS SETOF public.account_events
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT event.* FROM public.account_events event WHERE event.session_id = target_session
$$;

ALTER FUNCTION authz.create_login_session(UUID,UUID,BYTEA,TIMESTAMPTZ,TIMESTAMPTZ,TEXT,TEXT,TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz.login_session(UUID) OWNER TO authz_owner;
ALTER FUNCTION authz.login_sessions_of(UUID) OWNER TO authz_owner;
ALTER FUNCTION authz.lock_login_session(UUID) OWNER TO authz_owner;
ALTER FUNCTION authz.refresh_login_session(UUID,BYTEA,BYTEA,TIMESTAMPTZ) OWNER TO authz_owner;
ALTER FUNCTION authz.revoke_login_session(UUID,authz.session_end) OWNER TO authz_owner;
ALTER FUNCTION authz.revoke_login_sessions(UUID,authz.session_end,UUID) OWNER TO authz_owner;
ALTER FUNCTION authz.revoke_every_login_session() OWNER TO authz_owner;
ALTER FUNCTION authz.store_provider_tokens(UUID,TEXT,TEXT,TEXT,TIMESTAMPTZ) OWNER TO authz_owner;
ALTER FUNCTION authz.provider_tokens(UUID) OWNER TO authz_owner;
ALTER FUNCTION authz.delete_provider_tokens(UUID) OWNER TO authz_owner;
ALTER FUNCTION authz.record_account_event(authz.account_operation,UUID,UUID,UUID,UUID,UUID,UUID,UUID,TEXT,UUID,UUID,UUID,UUID,TEXT,TEXT,TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz.account_events_for_session(UUID) OWNER TO authz_owner;
REVOKE ALL ON FUNCTION authz.create_login_session(UUID,UUID,BYTEA,TIMESTAMPTZ,TIMESTAMPTZ,TEXT,TEXT,TEXT),
  authz.login_session(UUID), authz.login_sessions_of(UUID), authz.lock_login_session(UUID),
  authz.refresh_login_session(UUID,BYTEA,BYTEA,TIMESTAMPTZ),
  authz.revoke_login_session(UUID,authz.session_end), authz.revoke_login_sessions(UUID,authz.session_end,UUID),
  authz.revoke_every_login_session(),
  authz.store_provider_tokens(UUID,TEXT,TEXT,TEXT,TIMESTAMPTZ),
  authz.provider_tokens(UUID), authz.delete_provider_tokens(UUID),
  authz.record_account_event(authz.account_operation,UUID,UUID,UUID,UUID,UUID,UUID,UUID,TEXT,UUID,UUID,UUID,UUID,TEXT,TEXT,TEXT),
  authz.account_events_for_session(UUID)
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service;
GRANT EXECUTE ON FUNCTION authz.create_login_session(UUID,UUID,BYTEA,TIMESTAMPTZ,TIMESTAMPTZ,TEXT,TEXT,TEXT),
  authz.login_session(UUID), authz.login_sessions_of(UUID), authz.lock_login_session(UUID),
  authz.refresh_login_session(UUID,BYTEA,BYTEA,TIMESTAMPTZ),
  authz.revoke_login_session(UUID,authz.session_end), authz.revoke_login_sessions(UUID,authz.session_end,UUID),
  authz.revoke_every_login_session(),
  authz.store_provider_tokens(UUID,TEXT,TEXT,TEXT,TIMESTAMPTZ),
  authz.provider_tokens(UUID), authz.delete_provider_tokens(UUID) TO account_service;
GRANT EXECUTE ON FUNCTION authz.record_account_event(authz.account_operation,UUID,UUID,UUID,UUID,UUID,UUID,UUID,TEXT,UUID,UUID,UUID,UUID,TEXT,TEXT,TEXT),
  authz.account_events_for_session(UUID) TO account_auditor;
GRANT EXECUTE ON FUNCTION authz.account_events_for_session(UUID) TO account_service;

GRANT UPDATE (id) ON users TO authz_owner;

-- Nonnegative elapsed-time intervals without calendar components for certificate acceptance skew.
CREATE DOMAIN authz.clock_duration AS INTERVAL
  CHECK (VALUE >= INTERVAL '0' AND date_trunc('month', VALUE) = INTERVAL '0' AND date_trunc('day', VALUE) = INTERVAL '0');

-- Validates scope syntax and requires read access for each update and delete permission during device
-- enrolment and renewal.
CREATE FUNCTION authz_private.check_device_scope(device_scope TEXT) RETURNS VOID
LANGUAGE plpgsql IMMUTABLE SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF device_scope IS NULL OR (device_scope NOT IN ('', '*') AND
    (device_scope !~ '^[a-z_][a-z0-9_]*:(read|insert|update|delete)(,[a-z_][a-z0-9_]*:(read|insert|update|delete))*$')) THEN
    RAISE EXCEPTION 'invalid device scope' USING ERRCODE = 'check_violation';
  END IF;
  IF EXISTS (SELECT 1 FROM unnest(string_to_array(device_scope, ',')) AS entries(entry)
    WHERE split_part(entry, ':', 2) IN ('update', 'delete')
      AND (NOT ((split_part(entry, ':', 1) || ':read') = ANY(string_to_array(device_scope, ','))))) THEN
    RAISE EXCEPTION 'update and delete entries require a read entry on the same table' USING ERRCODE = 'check_violation';
  END IF;
END
$$;

-- Replaces a device's explicit permissions and unrestricted flag during enrolment and renewal.
CREATE FUNCTION authz_private.replace_device_scope(target_key BYTEA, device_scope TEXT) RETURNS VOID
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  DELETE FROM public.device_enrolment_scopes WHERE enrolment_id=target_key;
  UPDATE public.device_enrolments SET unrestricted=(device_scope='*') WHERE id=target_key;
  IF device_scope NOT IN ('', '*') THEN
    INSERT INTO public.device_enrolment_scopes(enrolment_id,table_name,verb)
      SELECT target_key,split_part(entry,':',1),split_part(entry,':',2)::authz.list_verb
      FROM unnest(string_to_array(device_scope,',')) AS entries(entry);
  END IF;
END
$$;

-- Enrols a public key through a live user session for `enrolment_service`, returning whether it was
-- inserted.
CREATE FUNCTION authz.enrol_device(target_user UUID, target_session UUID, key_bytes BYTEA, level authz.device_attestation, device_scope TEXT) RETURNS BOOLEAN
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  existing public.device_enrolments%ROWTYPE;
  target_key BYTEA := sha256(key_bytes);
BEGIN
  PERFORM authz.refuse_repeatable_read();
  PERFORM authz_private.check_device_scope(device_scope);
  PERFORM person.id FROM public.users person WHERE person.id = target_user FOR UPDATE;
  PERFORM session.id FROM public.login_sessions session WHERE session.id = target_session
    AND session.user_id = target_user AND session.revoked_at IS NULL
    AND session.idle_deadline > now() AND session.absolute_deadline > now() FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'session is unavailable' USING ERRCODE = 'check_violation';
  END IF;
  INSERT INTO public.device_enrolments(id,user_id,session_id,public_key,attestation)
    VALUES (target_key,target_user,target_session,key_bytes,level) ON CONFLICT (id) DO NOTHING;
  IF FOUND THEN
    PERFORM authz_private.replace_device_scope(target_key,device_scope);
    RETURN true;
  END IF;
  SELECT enrolment.* INTO existing FROM public.device_enrolments enrolment WHERE enrolment.id = target_key FOR UPDATE;
  IF existing.user_id IS DISTINCT FROM target_user OR existing.revoked_at IS NOT NULL THEN
    RAISE EXCEPTION 'device is unavailable' USING ERRCODE = 'check_violation';
  END IF;
  RETURN false;
END
$$;

-- Renews an unrevoked device's session, last-seen time and scope for `enrolment_service`.
CREATE FUNCTION authz.renew_device(target_key BYTEA, target_user UUID, target_session UUID, device_scope TEXT) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz.refuse_repeatable_read();
  PERFORM authz_private.check_device_scope(device_scope);
  PERFORM person.id FROM public.users person WHERE person.id = target_user FOR UPDATE;
  PERFORM session.id FROM public.login_sessions session WHERE session.id = target_session
    AND session.user_id = target_user AND session.revoked_at IS NULL
    AND session.idle_deadline > now() AND session.absolute_deadline > now() FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'session is unavailable' USING ERRCODE = 'check_violation';
  END IF;
  UPDATE public.device_enrolments SET session_id=target_session,last_seen=now()
    WHERE id=target_key AND user_id=target_user AND revoked_at IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'device is unavailable' USING ERRCODE = 'check_violation';
  END IF;
  PERFORM authz_private.replace_device_scope(target_key,device_scope);
END
$$;

-- Records an unexpired certificate for an unrevoked device at the request of `enrolment_service`.
CREATE FUNCTION authz.issue_device_certificate(certificate_serial BYTEA, target_key BYTEA, certificate_issuer BYTEA, expires TIMESTAMPTZ) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  target_user UUID;
BEGIN
  PERFORM authz.refuse_repeatable_read();
  SELECT enrolment.user_id INTO target_user FROM public.device_enrolments enrolment WHERE enrolment.id=target_key;
  PERFORM person.id FROM public.users person WHERE person.id=target_user FOR UPDATE;
  PERFORM enrolment.id FROM public.device_enrolments enrolment WHERE enrolment.id=target_key AND enrolment.revoked_at IS NULL FOR UPDATE;
  IF NOT FOUND OR expires IS NULL OR expires <= now() THEN
    RAISE EXCEPTION 'device or certificate is unavailable' USING ERRCODE = 'check_violation';
  END IF;
  INSERT INTO public.device_certificates(id,enrolment_id,issuer,expires_at) VALUES (certificate_serial,target_key,certificate_issuer,expires);
END
$$;

-- Revokes a device, retains its certificate revocations and ends its login session for `enrolment_service`, answering
-- whether the device was newly revoked and the session this call newly ended, or `NULL` when it ended none.
CREATE FUNCTION authz.revoke_device(target_key BYTEA, OUT device_revoked BOOLEAN, OUT ended_session UUID) RETURNS RECORD
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  target_user UUID;
  enrolment public.device_enrolments%ROWTYPE;
BEGIN
  PERFORM authz.refuse_repeatable_read();
  device_revoked := false;
  SELECT stored.user_id INTO target_user FROM public.device_enrolments stored WHERE stored.id=target_key;
  PERFORM person.id FROM public.users person WHERE person.id=target_user FOR UPDATE;
  SELECT stored.* INTO enrolment FROM public.device_enrolments stored WHERE stored.id=target_key FOR UPDATE;
  IF NOT FOUND THEN RETURN; END IF;
  device_revoked := enrolment.revoked_at IS NULL;
  UPDATE public.device_enrolments SET revoked_at=coalesce(revoked_at,now()) WHERE id=target_key;
  INSERT INTO public.revoked_device_certificates(issuer,serial,revoked_at,expires_at)
    SELECT certificate.issuer,certificate.id,coalesce(enrolment.revoked_at,now()),certificate.expires_at
    FROM public.device_certificates certificate WHERE certificate.enrolment_id=target_key
    ON CONFLICT (issuer,serial) DO NOTHING;
  IF authz.revoke_login_session(enrolment.session_id,'session_revoked'::authz.session_end) THEN
    ended_session := enrolment.session_id;
  END IF;
END
$$;

-- Allocates the next per-issuer certificate number for `enrolment_service`.
CREATE FUNCTION authz.next_device_certificate_number(target_issuer BYTEA) RETURNS BIGINT
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  INSERT INTO public.device_certificate_numbers(id,last_number) VALUES (target_issuer,1)
    ON CONFLICT (id) DO UPDATE SET last_number=public.device_certificate_numbers.last_number+1
    RETURNING last_number
$$;

-- Returns an issuer's retained certificate revocations within acceptance skew to `enrolment_service`.
CREATE FUNCTION authz.revoked_device_certificates(target_issuer BYTEA, acceptance_skew authz.clock_duration)
RETURNS SETOF public.revoked_device_certificates
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  RETURN QUERY SELECT certificate.* FROM public.revoked_device_certificates certificate
    WHERE certificate.issuer=target_issuer AND certificate.expires_at > now()-acceptance_skew;
END
$$;

-- Deletes certificate revocations past expiration and acceptance skew for `enrolment_service`.
CREATE FUNCTION authz.purge_revoked_device_certificates(acceptance_skew authz.clock_duration) RETURNS BIGINT
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  removed BIGINT;
BEGIN
  DELETE FROM public.revoked_device_certificates WHERE expires_at <= now()-acceptance_skew;
  GET DIAGNOSTICS removed = ROW_COUNT;
  RETURN removed;
END
$$;

-- Lists all device enrolments belonging to a user for `enrolment_service`.
CREATE FUNCTION authz.devices_for_user(target_user UUID) RETURNS SETOF public.device_enrolments
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT enrolment.* FROM public.device_enrolments enrolment WHERE enrolment.user_id=target_user
$$;

-- Returns the enrolment matching a public key digest to `enrolment_service`.
CREATE FUNCTION authz.device_enrolment(target_key BYTEA) RETURNS SETOF public.device_enrolments
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT enrolment.* FROM public.device_enrolments enrolment WHERE enrolment.id=target_key
$$;

-- Returns a device's explicit table and verb permissions to `enrolment_service`.
CREATE FUNCTION authz.device_enrolment_scopes(target_key BYTEA) RETURNS SETOF public.device_enrolment_scopes
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT scope.* FROM public.device_enrolment_scopes scope WHERE scope.enrolment_id=target_key
$$;

-- Lists certificates issued for a device's public key digest for `enrolment_service`.
CREATE FUNCTION authz.device_certificates_for_key(target_key BYTEA) RETURNS SETOF public.device_certificates
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT certificate.* FROM public.device_certificates certificate WHERE certificate.enrolment_id=target_key
$$;

-- Retains certificate revocations before the device deletion trigger allows cascading removal.
CREATE FUNCTION authz_private.retain_deleted_device_certificates() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  INSERT INTO public.revoked_device_certificates(issuer,serial,revoked_at,expires_at)
    SELECT certificate.issuer,certificate.id,coalesce(OLD.revoked_at,now()),certificate.expires_at
    FROM public.device_certificates certificate WHERE certificate.enrolment_id=OLD.id
    ON CONFLICT (issuer,serial) DO NOTHING;
  RETURN OLD;
END
$$;
-- Deleting a device enrolment retains its certificates as revoked before they are cascade-deleted.
CREATE TRIGGER device_enrolments_retain_certificates BEFORE DELETE ON device_enrolments
  FOR EACH ROW EXECUTE FUNCTION authz_private.retain_deleted_device_certificates();

ALTER FUNCTION authz_private.check_device_scope(TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz_private.replace_device_scope(BYTEA,TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz.enrol_device(UUID,UUID,BYTEA,authz.device_attestation,TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz.renew_device(BYTEA,UUID,UUID,TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz.issue_device_certificate(BYTEA,BYTEA,BYTEA,TIMESTAMPTZ) OWNER TO authz_owner;
ALTER FUNCTION authz.revoke_device(BYTEA) OWNER TO authz_owner;
ALTER FUNCTION authz.next_device_certificate_number(BYTEA) OWNER TO authz_owner;
ALTER FUNCTION authz.revoked_device_certificates(BYTEA,authz.clock_duration) OWNER TO authz_owner;
ALTER FUNCTION authz.purge_revoked_device_certificates(authz.clock_duration) OWNER TO authz_owner;
ALTER FUNCTION authz.devices_for_user(UUID) OWNER TO authz_owner;
ALTER FUNCTION authz.device_enrolment(BYTEA) OWNER TO authz_owner;
ALTER FUNCTION authz.device_enrolment_scopes(BYTEA) OWNER TO authz_owner;
ALTER FUNCTION authz.device_certificates_for_key(BYTEA) OWNER TO authz_owner;
ALTER FUNCTION authz_private.retain_deleted_device_certificates() OWNER TO authz_owner;
REVOKE ALL ON FUNCTION authz_private.check_device_scope(TEXT), authz_private.replace_device_scope(BYTEA,TEXT),
  authz.enrol_device(UUID,UUID,BYTEA,authz.device_attestation,TEXT), authz.renew_device(BYTEA,UUID,UUID,TEXT),
  authz.issue_device_certificate(BYTEA,BYTEA,BYTEA,TIMESTAMPTZ), authz.revoke_device(BYTEA),
  authz.next_device_certificate_number(BYTEA), authz.revoked_device_certificates(BYTEA,authz.clock_duration),
  authz.purge_revoked_device_certificates(authz.clock_duration), authz.devices_for_user(UUID), authz.device_enrolment(BYTEA),
  authz.device_certificates_for_key(BYTEA), authz.device_enrolment_scopes(BYTEA), authz_private.retain_deleted_device_certificates()
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service;
GRANT EXECUTE ON FUNCTION authz.enrol_device(UUID,UUID,BYTEA,authz.device_attestation,TEXT), authz.renew_device(BYTEA,UUID,UUID,TEXT),
  authz.issue_device_certificate(BYTEA,BYTEA,BYTEA,TIMESTAMPTZ), authz.revoke_device(BYTEA),
  authz.next_device_certificate_number(BYTEA), authz.revoked_device_certificates(BYTEA,authz.clock_duration),
  authz.purge_revoked_device_certificates(authz.clock_duration), authz.devices_for_user(UUID), authz.device_enrolment(BYTEA),
  authz.device_certificates_for_key(BYTEA), authz.device_enrolment_scopes(BYTEA) TO enrolment_service;

CREATE POLICY login_sessions_platform_user_block ON login_sessions AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY login_sessions_bot_read ON login_sessions AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('login_sessions', 'read'::authz.list_verb)));

CREATE POLICY login_sessions_bot_insert ON login_sessions AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('login_sessions', 'insert'::authz.list_verb)));

CREATE POLICY login_sessions_bot_update ON login_sessions AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('login_sessions', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('login_sessions', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('login_sessions', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('login_sessions', 'read'::authz.list_verb)));

CREATE POLICY login_sessions_bot_delete ON login_sessions AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('login_sessions', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('login_sessions', 'read'::authz.list_verb)));

CREATE POLICY login_sessions_bot_block ON login_sessions AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY login_sessions_delegated_consent ON login_sessions AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY login_provider_tokens_platform_user_block ON login_provider_tokens AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY login_provider_tokens_bot_read ON login_provider_tokens AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('login_provider_tokens', 'read'::authz.list_verb)));

CREATE POLICY login_provider_tokens_bot_insert ON login_provider_tokens AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('login_provider_tokens', 'insert'::authz.list_verb)));

CREATE POLICY login_provider_tokens_bot_update ON login_provider_tokens AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('login_provider_tokens', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('login_provider_tokens', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('login_provider_tokens', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('login_provider_tokens', 'read'::authz.list_verb)));

CREATE POLICY login_provider_tokens_bot_delete ON login_provider_tokens AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('login_provider_tokens', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('login_provider_tokens', 'read'::authz.list_verb)));

CREATE POLICY login_provider_tokens_bot_block ON login_provider_tokens AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY login_provider_tokens_delegated_consent ON login_provider_tokens AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY device_enrolments_platform_user_block ON device_enrolments AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY device_enrolments_bot_read ON device_enrolments AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_enrolments', 'read'::authz.list_verb)));

CREATE POLICY device_enrolments_bot_insert ON device_enrolments AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('device_enrolments', 'insert'::authz.list_verb)));

CREATE POLICY device_enrolments_bot_update ON device_enrolments AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_enrolments', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('device_enrolments', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('device_enrolments', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('device_enrolments', 'read'::authz.list_verb)));

CREATE POLICY device_enrolments_bot_delete ON device_enrolments AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_enrolments', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('device_enrolments', 'read'::authz.list_verb)));

CREATE POLICY device_enrolments_bot_block ON device_enrolments AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY device_enrolments_delegated_consent ON device_enrolments AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY device_certificates_platform_user_block ON device_certificates AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY device_certificates_bot_read ON device_certificates AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_certificates', 'read'::authz.list_verb)));

CREATE POLICY device_certificates_bot_insert ON device_certificates AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('device_certificates', 'insert'::authz.list_verb)));

CREATE POLICY device_certificates_bot_update ON device_certificates AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_certificates', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('device_certificates', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('device_certificates', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('device_certificates', 'read'::authz.list_verb)));

CREATE POLICY device_certificates_bot_delete ON device_certificates AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_certificates', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('device_certificates', 'read'::authz.list_verb)));

CREATE POLICY device_certificates_bot_block ON device_certificates AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY device_certificates_delegated_consent ON device_certificates AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY device_certificate_numbers_platform_user_block ON device_certificate_numbers AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY device_certificate_numbers_bot_read ON device_certificate_numbers AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_certificate_numbers', 'read'::authz.list_verb)));

CREATE POLICY device_certificate_numbers_bot_insert ON device_certificate_numbers AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('device_certificate_numbers', 'insert'::authz.list_verb)));

CREATE POLICY device_certificate_numbers_bot_update ON device_certificate_numbers AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_certificate_numbers', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('device_certificate_numbers', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('device_certificate_numbers', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('device_certificate_numbers', 'read'::authz.list_verb)));

CREATE POLICY device_certificate_numbers_bot_delete ON device_certificate_numbers AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_certificate_numbers', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('device_certificate_numbers', 'read'::authz.list_verb)));

CREATE POLICY device_certificate_numbers_bot_block ON device_certificate_numbers AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY device_certificate_numbers_delegated_consent ON device_certificate_numbers AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY revoked_device_certificates_platform_user_block ON revoked_device_certificates AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY revoked_device_certificates_bot_read ON revoked_device_certificates AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('revoked_device_certificates', 'read'::authz.list_verb)));

CREATE POLICY revoked_device_certificates_bot_insert ON revoked_device_certificates AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('revoked_device_certificates', 'insert'::authz.list_verb)));

CREATE POLICY revoked_device_certificates_bot_update ON revoked_device_certificates AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('revoked_device_certificates', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('revoked_device_certificates', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('revoked_device_certificates', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('revoked_device_certificates', 'read'::authz.list_verb)));

CREATE POLICY revoked_device_certificates_bot_delete ON revoked_device_certificates AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('revoked_device_certificates', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('revoked_device_certificates', 'read'::authz.list_verb)));

CREATE POLICY revoked_device_certificates_bot_block ON revoked_device_certificates AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY revoked_device_certificates_delegated_consent ON revoked_device_certificates AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY account_events_platform_user_block ON account_events AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY account_events_bot_read ON account_events AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('account_events', 'read'::authz.list_verb)));

CREATE POLICY account_events_bot_insert ON account_events AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('account_events', 'insert'::authz.list_verb)));

CREATE POLICY account_events_bot_update ON account_events AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('account_events', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('account_events', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('account_events', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('account_events', 'read'::authz.list_verb)));

CREATE POLICY account_events_bot_delete ON account_events AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('account_events', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('account_events', 'read'::authz.list_verb)));

CREATE POLICY account_events_bot_block ON account_events AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY account_events_delegated_consent ON account_events AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY platform_user_blocks_bot_read ON platform_user_blocks AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('platform_user_blocks', 'read'::authz.list_verb)) OR id = (SELECT authz.caller_id()));

CREATE POLICY platform_user_blocks_bot_insert ON platform_user_blocks AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('platform_user_blocks', 'insert'::authz.list_verb)));

CREATE POLICY platform_user_blocks_bot_update ON platform_user_blocks AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('platform_user_blocks', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('platform_user_blocks', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('platform_user_blocks', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('platform_user_blocks', 'read'::authz.list_verb)));

CREATE POLICY platform_user_blocks_bot_delete ON platform_user_blocks AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('platform_user_blocks', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('platform_user_blocks', 'read'::authz.list_verb)));

CREATE POLICY platform_user_blocks_bot_block_insert ON platform_user_blocks AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY platform_user_blocks_delegated_consent_insert ON platform_user_blocks AS RESTRICTIVE FOR INSERT TO delegated
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY platform_user_blocks_bot_block_update ON platform_user_blocks AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY platform_user_blocks_delegated_consent_update ON platform_user_blocks AS RESTRICTIVE FOR UPDATE TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY platform_user_blocks_bot_block_delete ON platform_user_blocks AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()));

CREATE POLICY platform_user_blocks_delegated_consent_delete ON platform_user_blocks AS RESTRICTIVE FOR DELETE TO delegated
  USING ((SELECT authz.has_live_consent()));

CREATE POLICY device_enrolment_scopes_platform_user_block ON device_enrolment_scopes AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));
CREATE POLICY device_enrolment_scopes_bot_read ON device_enrolment_scopes AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_enrolment_scopes','read'::authz.list_verb)));
CREATE POLICY device_enrolment_scopes_bot_insert ON device_enrolment_scopes AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('device_enrolment_scopes','insert'::authz.list_verb)));
CREATE POLICY device_enrolment_scopes_bot_update ON device_enrolment_scopes AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_enrolment_scopes','update'::authz.list_verb)) AND (SELECT authz.list_allows('device_enrolment_scopes','read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('device_enrolment_scopes','update'::authz.list_verb)) AND (SELECT authz.list_allows('device_enrolment_scopes','read'::authz.list_verb)));
CREATE POLICY device_enrolment_scopes_bot_delete ON device_enrolment_scopes AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('device_enrolment_scopes','delete'::authz.list_verb)) AND (SELECT authz.list_allows('device_enrolment_scopes','read'::authz.list_verb)));
CREATE POLICY device_enrolment_scopes_bot_block ON device_enrolment_scopes AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));
CREATE POLICY device_enrolment_scopes_delegated_consent ON device_enrolment_scopes AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

GRANT INSERT, UPDATE, DELETE ON platform_user_blocks TO authz_owner;

-- Inserts or replaces a user's platform block with its expiration, reason and session for `abuse_service`.
CREATE FUNCTION authz.impose_platform_user_block(target_user UUID, expires TIMESTAMPTZ, block_reason TEXT, block_session UUID) RETURNS VOID
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  INSERT INTO public.platform_user_blocks(id,expires_at,reason,session_id) VALUES (target_user,expires,block_reason,block_session)
    ON CONFLICT (id) DO UPDATE SET expires_at=excluded.expires_at,reason=excluded.reason,session_id=excluded.session_id
$$;
-- Removes a user's platform block for `abuse_service` and reports whether a block existed.
CREATE FUNCTION authz.lift_platform_user_block(target_user UUID) RETURNS BOOLEAN
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  WITH removed AS (DELETE FROM public.platform_user_blocks WHERE id=target_user RETURNING id)
  SELECT EXISTS (SELECT 1 FROM removed)
$$;
-- Returns a user's stored platform block to `abuse_service` and `account_service`.
CREATE FUNCTION authz.platform_user_block(target_user UUID) RETURNS SETOF public.platform_user_blocks
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT block.* FROM public.platform_user_blocks block WHERE block.id=target_user
$$;

-- Locks the affected user before platform block writes to serialize them with session operations.
CREATE FUNCTION authz_private.lock_platform_user_block() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz.refuse_repeatable_read();
  PERFORM person.id FROM public.users person WHERE person.id=NEW.id FOR UPDATE;
  RETURN NEW;
END
$$;
-- Inserting or updating a platform user block locks its user before session operations can proceed.
CREATE TRIGGER platform_user_blocks_lock BEFORE INSERT OR UPDATE ON platform_user_blocks
  FOR EACH ROW EXECUTE FUNCTION authz_private.lock_platform_user_block();

-- Revokes all of a user's sessions, each recorded as `ended_by_ban`, when platform block triggers receive an active block.
CREATE FUNCTION authz_private.end_blocked_sessions() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF NEW.expires_at IS NULL OR NEW.expires_at > now() THEN
    PERFORM authz.revoke_login_sessions(NEW.id,'ended_by_ban'::authz.session_end);
  END IF;
  RETURN NULL;
END
$$;
-- Inserting an active platform user block revokes all of the user's sessions and clears their tokens.
CREATE TRIGGER platform_user_blocks_end_sessions AFTER INSERT ON platform_user_blocks
  FOR EACH ROW EXECUTE FUNCTION authz_private.end_blocked_sessions();
-- Changing a platform block's expiration revokes the user's sessions and clears tokens if it is active.
CREATE TRIGGER platform_user_blocks_update_sessions AFTER UPDATE ON platform_user_blocks
  FOR EACH ROW WHEN (OLD.expires_at IS DISTINCT FROM NEW.expires_at)
  EXECUTE FUNCTION authz_private.end_blocked_sessions();

-- Records a platform block's reason and session as a `banned` account event, or its removal as `ban_lifted`.
CREATE FUNCTION authz_private.record_platform_user_block_event() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    INSERT INTO public.account_events(operation,session_id,user_id) VALUES ('ban_lifted'::authz.account_operation,OLD.session_id,OLD.id);
  ELSE
    INSERT INTO public.account_events(operation,session_id,user_id,reason)
      VALUES ('banned'::authz.account_operation,NEW.session_id,NEW.id,NEW.reason);
  END IF;
  RETURN NULL;
END
$$;
-- Inserting a platform user block appends a banned event, and deleting one appends a ban lifted event.
CREATE TRIGGER platform_user_blocks_account_event AFTER INSERT OR DELETE ON platform_user_blocks
  FOR EACH ROW EXECUTE FUNCTION authz_private.record_platform_user_block_event();
-- Changing a platform user block appends a banned event with its current reason and session.
CREATE TRIGGER platform_user_blocks_update_account_event AFTER UPDATE ON platform_user_blocks
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_private.record_platform_user_block_event();

-- Records a login session's creation as a `logged_in` account event with its provider and issuer.
CREATE FUNCTION authz_private.record_login_event() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  INSERT INTO public.account_events(operation,session_id,user_id,provider,issuer)
    VALUES ('logged_in'::authz.account_operation,NEW.id,NEW.user_id,NEW.provider,NEW.issuer);
  RETURN NULL;
END
$$;
-- Inserting a login session appends a login event with its provider and issuer.
CREATE TRIGGER login_sessions_account_event AFTER INSERT ON login_sessions
  FOR EACH ROW EXECUTE FUNCTION authz_private.record_login_event();

-- The platform audit row images of a login session, without the refresh hash and verified email operators may not read.
CREATE FUNCTION authz_write.record_login_session_audit_event() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  INSERT INTO public.platform_audit_events
    (at, actor_id,
      installation_namespace_id, installation_id, table_name, operation, old_row, new_row)
  VALUES (
    now(),
    authz.caller_id(),
    authz.acting_installation_namespace_id(), authz.acting_installation_id(),
    TG_TABLE_NAME::text, TG_OP::authz.audit_operation,
    CASE WHEN TG_OP = 'INSERT' THEN NULL ELSE to_jsonb(OLD) - 'current_refresh_hash' - 'verified_email' END,
    CASE WHEN TG_OP = 'DELETE' THEN NULL ELSE to_jsonb(NEW) - 'current_refresh_hash' - 'verified_email' END
  );
  RETURN NULL;
END
$$;
ALTER FUNCTION authz_write.record_login_session_audit_event() OWNER TO authz_writer;
REVOKE ALL ON FUNCTION authz_write.record_login_session_audit_event()
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service;

-- Inserting or deleting a login session audits its row image without its refresh hash and verified email.
CREATE TRIGGER login_sessions_row_audit AFTER INSERT OR DELETE ON login_sessions
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_login_session_audit_event();
-- Changing a login session audits both row images without their refresh hashes and verified emails.
CREATE TRIGGER login_sessions_update_audit AFTER UPDATE ON login_sessions
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW)
  EXECUTE FUNCTION authz_write.record_login_session_audit_event();
-- Inserting or deleting a device enrolment records its row image in the platform audit log.
CREATE TRIGGER device_enrolments_row_audit AFTER INSERT OR DELETE ON device_enrolments
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_platform_audit_event();
-- Changing a device enrolment records both row images in the platform audit log.
CREATE TRIGGER device_enrolments_update_audit AFTER UPDATE ON device_enrolments
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW)
  EXECUTE FUNCTION authz_write.record_platform_audit_event();

ALTER FUNCTION authz.impose_platform_user_block(UUID,TIMESTAMPTZ,TEXT,UUID) OWNER TO authz_owner;
ALTER FUNCTION authz.lift_platform_user_block(UUID) OWNER TO authz_owner;
ALTER FUNCTION authz.platform_user_block(UUID) OWNER TO authz_owner;
ALTER FUNCTION authz_private.lock_platform_user_block() OWNER TO authz_owner;
ALTER FUNCTION authz_private.end_blocked_sessions() OWNER TO authz_owner;
ALTER FUNCTION authz_private.record_platform_user_block_event() OWNER TO authz_owner;
ALTER FUNCTION authz_private.record_login_event() OWNER TO authz_owner;
REVOKE ALL ON FUNCTION authz.impose_platform_user_block(UUID,TIMESTAMPTZ,TEXT,UUID), authz.lift_platform_user_block(UUID),
  authz.platform_user_block(UUID), authz_private.lock_platform_user_block(), authz_private.end_blocked_sessions(),
  authz_private.record_platform_user_block_event(), authz_private.record_login_event()
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service;
GRANT EXECUTE ON FUNCTION authz.impose_platform_user_block(UUID,TIMESTAMPTZ,TEXT,UUID),authz.lift_platform_user_block(UUID),
  authz.platform_user_block(UUID) TO abuse_service;
GRANT EXECUTE ON FUNCTION authz.platform_user_block(UUID) TO account_service;

GRANT USAGE ON SCHEMA authz, authz_private TO authz_freezer;
GRANT SELECT, INSERT, DELETE ON resources TO authz_freezer;
-- A row lock asks for UPDATE on one column.
GRANT UPDATE (writers_can_share) ON resources TO authz_freezer;
GRANT SELECT, INSERT ON savepoints, proposals, revisions, submission_decisions TO authz_freezer;
GRANT SELECT ON grantees, authz.residual_reader_resources, authz.residual_writer_resources, authz.residual_admin_resources TO authz_freezer;
GRANT INSERT ON grants, user_grants TO authz_freezer;
GRANT EXECUTE ON FUNCTION authz.organization_kinds_with(authz.role), authz.residual_reach(authz.role, BOOLEAN),
  authz.granted_resources(authz.role, BOOLEAN), authz.scope_allows(TEXT, authz.list_verb), authz.caller_namespace(), authz.user_id(),
  authz.acting_installation_namespace_id(), authz.acting_installation_id() TO authz_freezer;

-- Whether the caller holds the role on a resource, as its row security decides.
CREATE FUNCTION authz_private.caller_holds(held public.resources, min_role authz.role) RETURNS BOOLEAN
LANGUAGE sql STABLE SET search_path = pg_catalog, pg_temp AS $$
  SELECT (held.organization_namespace_id, held.organization_id, held.kind) IN (SELECT * FROM authz.organization_kinds_with(min_role))
    OR (min_role = 'reader'::authz.role AND EXISTS (SELECT 1 FROM authz.residual_reader_resources reached
      WHERE reached.namespace_id = held.namespace_id AND reached.id = held.id))
    OR (min_role = 'writer'::authz.role AND EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
      WHERE reached.namespace_id = held.namespace_id AND reached.id = held.id))
    OR (min_role = 'admin'::authz.role AND EXISTS (SELECT 1 FROM authz.residual_admin_resources reached
      WHERE reached.namespace_id = held.namespace_id AND reached.id = held.id))
$$;

-- Locks the resource a request names until the transaction ends, so requests on it run one after another.
-- A resource the caller cannot read fails like a missing one.
CREATE FUNCTION authz_private.lock_resource(
  target_namespace_id UUID, target_id UUID, target_kind authz.resource_kind, min_role authz.role, admits_archived BOOLEAN
) RETURNS public.resources
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  held public.resources;
BEGIN
  PERFORM authz.refuse_repeatable_read();
  SELECT * INTO held FROM public.resources resource
  WHERE resource.namespace_id = target_namespace_id AND resource.id = target_id AND resource.kind = target_kind
  FOR NO KEY UPDATE;
  IF NOT FOUND OR NOT authz_private.caller_holds(held, 'reader'::authz.role) THEN
    RAISE EXCEPTION 'no % % is readable', target_kind, target_id USING ERRCODE = 'no_data_found';
  END IF;
  IF NOT authz_private.caller_holds(held, min_role) THEN
    RAISE EXCEPTION '% % asks for the role %', target_kind, target_id, min_role USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF held.archived AND NOT admits_archived THEN
    RAISE EXCEPTION '% % is archived', target_kind, target_id USING ERRCODE = 'object_not_in_prerequisite_state';
  END IF;
  RETURN held;
END
$$;

-- Creates the resource of a copy under its parent, in the caller's namespace.
CREATE FUNCTION authz_private.create_copy(parent public.resources, copy_kind authz.resource_kind) RETURNS public.resources
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  is_fork BOOLEAN := copy_kind = 'fork'::authz.resource_kind;
  created public.resources;
BEGIN
  INSERT INTO public.resources (namespace_id, id, kind, organization_namespace_id, organization_id,
    parent_namespace_id, parent_id, parent_kind, created_by_id, created_by_installation_namespace_id, created_by_installation_id)
  VALUES ((SELECT authz.caller_namespace()), gen_random_uuid(), copy_kind, parent.organization_namespace_id, parent.organization_id,
    parent.namespace_id, parent.id, parent.kind, CASE WHEN is_fork THEN authz.user_id() END,
    CASE WHEN is_fork THEN authz.acting_installation_namespace_id() END, CASE WHEN is_fork THEN authz.acting_installation_id() END)
  RETURNING * INTO created;
  RETURN created;
END
$$;

-- Creates a fork unless its creator holds the given number of forks without a decided submission, archived ones included.
-- The creator is the user, or the installation acting without one. The lock on the creator makes concurrent forks count each other.
CREATE FUNCTION authz_private.create_fork(live public.resources, open_fork_cap BIGINT) RETURNS public.resources
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  creator_id UUID := authz.user_id();
  installation_namespace_id UUID := authz.acting_installation_namespace_id();
  installation_id UUID := authz.acting_installation_id();
  open_forks BIGINT;
BEGIN
  PERFORM authz.refuse_repeatable_read();
  PERFORM pg_advisory_xact_lock(hashtextextended(
    'open forks of ' || coalesce(creator_id::TEXT, installation_namespace_id::TEXT || ' ' || installation_id::TEXT), 0));
  SELECT count(*) INTO open_forks FROM public.resources fork
  WHERE fork.kind = 'fork'::authz.resource_kind
    AND (fork.created_by_id = creator_id
      OR (creator_id IS NULL AND fork.created_by_id IS NULL
        AND fork.created_by_installation_namespace_id = installation_namespace_id
        AND fork.created_by_installation_id = installation_id))
    AND NOT EXISTS (
      SELECT 1 FROM public.resources submission
      JOIN public.submission_decisions decision ON decision.namespace_id = submission.namespace_id AND decision.id = submission.id
      WHERE submission.kind = 'submission'::authz.resource_kind
        AND submission.parent_namespace_id = fork.namespace_id AND submission.parent_id = fork.id
    );
  IF open_fork_cap IS NULL OR open_forks >= open_fork_cap THEN
    RAISE EXCEPTION 'the caller holds % open forks of the % admitted', open_forks, coalesce(open_fork_cap, 0)
      USING ERRCODE = 'configuration_limit_exceeded';
  END IF;
  RETURN authz_private.create_copy(live, 'fork'::authz.resource_kind);
END
$$;

-- Creates the next savepoint of a fork locked by its request.
CREATE FUNCTION authz_private.create_savepoint(fork public.resources) RETURNS public.resources
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  created public.resources := authz_private.create_copy(fork, 'savepoint'::authz.resource_kind);
BEGIN
  INSERT INTO public.savepoints (namespace_id, id, fork_namespace_id, fork_id, number)
  SELECT created.namespace_id, created.id, fork.namespace_id, fork.id, coalesce(max(earlier.number), 0) + 1
  FROM public.savepoints earlier WHERE earlier.fork_namespace_id = fork.namespace_id AND earlier.fork_id = fork.id;
  RETURN created;
END
$$;

-- Creates the next revision of a live root locked by its request.
CREATE FUNCTION authz_private.create_revision(live public.resources) RETURNS public.resources
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  created public.resources := authz_private.create_copy(live, 'revision'::authz.resource_kind);
BEGIN
  INSERT INTO public.revisions (namespace_id, id, root_namespace_id, root_id, number)
  SELECT created.namespace_id, created.id, live.namespace_id, live.id, coalesce(max(earlier.number), 0) + 1
  FROM public.revisions earlier WHERE earlier.root_namespace_id = live.namespace_id AND earlier.root_id = live.id;
  RETURN created;
END
$$;

-- The newest revision of a live root the caller reads.
CREATE FUNCTION authz.newest_revision_of(live_namespace_id UUID, live_id UUID) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 1 SET search_path = pg_catalog, pg_temp AS $$
  SELECT newest.namespace_id, newest.id FROM public.resources live
  JOIN public.revisions newest ON newest.root_namespace_id = live.namespace_id AND newest.root_id = live.id
  WHERE live.namespace_id = live_namespace_id AND live.id = live_id
    AND ((live.organization_namespace_id, live.organization_id, live.kind) IN (SELECT * FROM authz.organization_kinds_with('reader'))
      OR EXISTS (SELECT 1 FROM authz.residual_reader_resources reached
        WHERE reached.namespace_id = live.namespace_id AND reached.id = live.id))
  ORDER BY newest.number DESC LIMIT 1
$$;

-- The live root of each named revision and the newest revision of that root, none when the root is archived or the caller
-- cannot read it. One call answers for every revision a request names, since it computes what the caller reads.
CREATE FUNCTION authz.newest_revisions(named_namespace_ids UUID[], named_ids UUID[])
RETURNS TABLE (named_namespace_id UUID, named_id UUID, root_namespace_id UUID, root_id UUID, namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT named.namespace_id, named.id, live.namespace_id, live.id, newest.namespace_id, newest.id
  FROM (SELECT DISTINCT * FROM unnest(named_namespace_ids, named_ids)) asked (namespace_id, id)
  JOIN public.revisions named ON named.namespace_id = asked.namespace_id AND named.id = asked.id
  JOIN public.resources live ON live.namespace_id = named.root_namespace_id AND live.id = named.root_id
  CROSS JOIN LATERAL (
    SELECT later.namespace_id, later.id FROM public.revisions later
    WHERE later.root_namespace_id = live.namespace_id AND later.root_id = live.id
    ORDER BY later.number DESC LIMIT 1
  ) newest
  WHERE NOT live.archived
    AND ((live.organization_namespace_id, live.organization_id, live.kind) IN (SELECT * FROM authz.organization_kinds_with('reader'))
      OR EXISTS (SELECT 1 FROM authz.residual_reader_resources reached
        WHERE reached.namespace_id = live.namespace_id AND reached.id = live.id))
$$;
ALTER FUNCTION authz.newest_revision_of(UUID, UUID) OWNER TO authz_freezer;
ALTER FUNCTION authz.newest_revisions(UUID[], UUID[]) OWNER TO authz_freezer;
REVOKE EXECUTE ON FUNCTION authz.newest_revision_of(UUID, UUID), authz.newest_revisions(UUID[], UUID[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION authz.newest_revision_of(UUID, UUID), authz.newest_revisions(UUID[], UUID[])
  TO authenticated, bot_installation, delegated;

-- Refuses recipients the caller cannot see, reading with the caller's rights.
CREATE FUNCTION authz.require_visible_recipients(user_ids UUID[], grantee_namespace_ids UUID[], grantee_ids UUID[]) RETURNS VOID
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM unnest(user_ids) named (id)
    WHERE NOT EXISTS (SELECT 1 FROM public.users person WHERE person.id = named.id)
  ) OR EXISTS (
    SELECT 1 FROM unnest(grantee_namespace_ids, grantee_ids) named (namespace_id, id)
    WHERE NOT EXISTS (SELECT 1 FROM public.grantees grantee WHERE grantee.namespace_id = named.namespace_id AND grantee.id = named.id)
  ) THEN
    RAISE EXCEPTION 'a recipient is unknown to the caller' USING ERRCODE = 'foreign_key_violation';
  END IF;
END
$$;
ALTER FUNCTION authz.require_visible_recipients(UUID[], UUID[], UUID[]) OWNER TO authz_owner;
REVOKE EXECUTE ON FUNCTION authz.require_visible_recipients(UUID[], UUID[], UUID[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION authz.require_visible_recipients(UUID[], UUID[], UUID[]) TO authenticated, bot_installation, delegated;

-- Opens the submission of a fork and grants its recipients read on it. A team, an organization or an installation may
-- receive a submission, an audience may not, since every recipient may decide it.
CREATE FUNCTION authz_private.open_submission(fork public.resources, user_ids UUID[], grantee_namespace_ids UUID[], grantee_ids UUID[])
RETURNS public.resources
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  created public.resources := authz_private.create_copy(fork, 'submission'::authz.resource_kind);
BEGIN
  IF EXISTS (
    SELECT 1 FROM unnest(grantee_namespace_ids, grantee_ids) named (namespace_id, id)
    WHERE NOT EXISTS (SELECT 1 FROM public.grantees grantee
      WHERE grantee.namespace_id = named.namespace_id AND grantee.id = named.id
        AND grantee.kind IN ('team'::authz.grantee_kind, 'organization'::authz.grantee_kind, 'installation'::authz.grantee_kind))
  ) THEN
    RAISE EXCEPTION 'only a user, a team, an organization or an installation receives a submission' USING ERRCODE = 'invalid_parameter_value';
  END IF;
  INSERT INTO public.user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
  SELECT DISTINCT created.namespace_id, created.id, created.kind, created.organization_namespace_id, created.organization_id, named.id, 'reader'::authz.role
  FROM unnest(user_ids) named (id);
  INSERT INTO public.grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id,
    grantee_namespace_id, grantee_id, grantee_kind, role)
  SELECT DISTINCT created.namespace_id, created.id, created.kind, created.organization_namespace_id, created.organization_id,
    grantee.namespace_id, grantee.id, grantee.kind, 'reader'::authz.role
  FROM unnest(grantee_namespace_ids, grantee_ids) named (namespace_id, id)
  JOIN public.grantees grantee ON grantee.namespace_id = named.namespace_id AND grantee.id = named.id;
  RETURN created;
END
$$;

-- Creates the next proposal of a fork locked by its request, naming the fork's newest savepoint. The first proposal
-- opens the submission and names its recipients, which afterwards change through the grants on the submission.
CREATE FUNCTION authz_private.create_proposal(fork public.resources, user_ids UUID[], grantee_namespace_ids UUID[], grantee_ids UUID[])
RETURNS public.resources
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  names_recipients BOOLEAN := cardinality(user_ids) > 0 OR cardinality(grantee_ids) > 0;
  submission public.resources;
  created public.resources;
BEGIN
  SELECT * INTO submission FROM public.resources held
  WHERE held.kind = 'submission'::authz.resource_kind AND held.parent_namespace_id = fork.namespace_id AND held.parent_id = fork.id;
  IF NOT FOUND THEN
    IF names_recipients IS NOT TRUE THEN
      RAISE EXCEPTION 'the first proposal of a fork names a recipient' USING ERRCODE = 'invalid_parameter_value';
    END IF;
    submission := authz_private.open_submission(fork, user_ids, grantee_namespace_ids, grantee_ids);
  ELSIF EXISTS (SELECT 1 FROM public.submission_decisions decision
    WHERE decision.namespace_id = submission.namespace_id AND decision.id = submission.id) THEN
    RAISE EXCEPTION 'the submission of fork % is decided', fork.id USING ERRCODE = 'object_not_in_prerequisite_state';
  ELSIF names_recipients THEN
    RAISE EXCEPTION 'the submission of fork % already has its recipients', fork.id USING ERRCODE = 'invalid_parameter_value';
  END IF;
  created := authz_private.create_copy(submission, 'proposal'::authz.resource_kind);
  INSERT INTO public.proposals (namespace_id, id, submission_namespace_id, submission_id, fork_namespace_id, fork_id, number,
    savepoint_namespace_id, savepoint_id)
  SELECT created.namespace_id, created.id, submission.namespace_id, submission.id, fork.namespace_id, fork.id,
    (SELECT coalesce(max(earlier.number), 0) + 1 FROM public.proposals earlier
      WHERE earlier.submission_namespace_id = submission.namespace_id AND earlier.submission_id = submission.id),
    base.namespace_id, base.id
  FROM public.savepoints base WHERE base.fork_namespace_id = fork.namespace_id AND base.fork_id = fork.id
  ORDER BY base.number DESC LIMIT 1;
  RETURN created;
END
$$;

-- Locks the fork of the proposal a recipient decides. The caller holds a grant on the submission itself, so a grant on
-- the fork decides nothing, and the proposal is the newest of its submission.
CREATE FUNCTION authz_private.lock_proposal(target_namespace_id UUID, target_id UUID, admits_archived BOOLEAN) RETURNS public.proposals
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  named public.proposals;
  fork_archived BOOLEAN;
BEGIN
  PERFORM authz.refuse_repeatable_read();
  SELECT fork.archived INTO fork_archived FROM public.resources fork
  WHERE (fork.namespace_id, fork.id) = (SELECT proposal.fork_namespace_id, proposal.fork_id FROM public.proposals proposal
    WHERE proposal.namespace_id = target_namespace_id AND proposal.id = target_id)
  FOR NO KEY UPDATE;
  -- A request that held the lock before may have closed the submission.
  SELECT * INTO named FROM public.proposals proposal WHERE proposal.namespace_id = target_namespace_id AND proposal.id = target_id;
  IF NOT FOUND
    OR NOT EXISTS (SELECT 1 FROM authz.residual_reader_resources readable
      WHERE readable.namespace_id = named.submission_namespace_id AND readable.id = named.submission_id) THEN
    RAISE EXCEPTION 'no proposal % is readable', target_id USING ERRCODE = 'no_data_found';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM authz.granted_resources('reader', false) received
    WHERE received.namespace_id = named.submission_namespace_id AND received.id = named.submission_id) THEN
    RAISE EXCEPTION 'only a recipient decides proposal %', target_id USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF EXISTS (SELECT 1 FROM public.proposals newer
    WHERE newer.submission_namespace_id = named.submission_namespace_id AND newer.submission_id = named.submission_id
      AND newer.number > named.number) THEN
    RAISE EXCEPTION 'a newer proposal replaces proposal %', target_id USING ERRCODE = 'object_not_in_prerequisite_state';
  END IF;
  IF fork_archived AND NOT admits_archived THEN
    RAISE EXCEPTION 'the fork of proposal % is archived', target_id USING ERRCODE = 'object_not_in_prerequisite_state';
  END IF;
  RETURN named;
END
$$;

-- The proposal under review of a fork locked by its request.
CREATE FUNCTION authz_private.open_proposal(fork public.resources) RETURNS public.proposals
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  newest public.proposals;
BEGIN
  SELECT proposal.* INTO newest FROM public.resources submission
  JOIN public.proposals proposal ON proposal.submission_namespace_id = submission.namespace_id AND proposal.submission_id = submission.id
  WHERE submission.kind = 'submission'::authz.resource_kind
    AND submission.parent_namespace_id = fork.namespace_id AND submission.parent_id = fork.id
  ORDER BY proposal.number DESC LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'fork % has no open submission', fork.id USING ERRCODE = 'object_not_in_prerequisite_state';
  END IF;
  RETURN newest;
END
$$;

-- Deletes the savepoints of a fork older than its base that no proposal names.
CREATE FUNCTION authz_private.delete_unused_savepoints(target_namespace_id UUID, target_id UUID) RETURNS VOID
LANGUAGE sql SET search_path = pg_catalog, pg_temp AS $$
  DELETE FROM public.resources resource USING public.savepoints older
  WHERE older.fork_namespace_id = target_namespace_id AND older.fork_id = target_id
    AND resource.namespace_id = older.namespace_id AND resource.id = older.id
    AND EXISTS (SELECT 1 FROM public.savepoints newer
      WHERE newer.fork_namespace_id = older.fork_namespace_id AND newer.fork_id = older.fork_id AND newer.number > older.number)
    AND NOT EXISTS (SELECT 1 FROM public.proposals proposal
      WHERE proposal.savepoint_namespace_id = older.namespace_id AND proposal.savepoint_id = older.id)
$$;

-- Records the decision of a submission and deletes its proposals with the savepoints only they needed.
CREATE FUNCTION authz_private.close_submission(decided public.proposals, outcome authz.submission_outcome) RETURNS VOID
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  INSERT INTO public.submission_decisions (namespace_id, id, outcome, decided_by_id, decided_by_installation_namespace_id,
    decided_by_installation_id, proposal_namespace_id, proposal_id)
  VALUES (decided.submission_namespace_id, decided.submission_id, close_submission.outcome, authz.user_id(),
    authz.acting_installation_namespace_id(), authz.acting_installation_id(), decided.namespace_id, decided.id);
  DELETE FROM public.resources proposal
  WHERE proposal.kind = 'proposal'::authz.resource_kind
    AND proposal.parent_namespace_id = decided.submission_namespace_id AND proposal.parent_id = decided.submission_id;
  PERFORM authz_private.delete_unused_savepoints(decided.fork_namespace_id, decided.fork_id);
END
$$;

ALTER FUNCTION authz_private.caller_holds(public.resources, authz.role) OWNER TO authz_freezer;
ALTER FUNCTION authz_private.lock_resource(UUID, UUID, authz.resource_kind, authz.role, BOOLEAN) OWNER TO authz_freezer;
ALTER FUNCTION authz_private.create_copy(public.resources, authz.resource_kind) OWNER TO authz_freezer;
ALTER FUNCTION authz_private.create_fork(public.resources, BIGINT) OWNER TO authz_freezer;
ALTER FUNCTION authz_private.create_savepoint(public.resources) OWNER TO authz_freezer;
ALTER FUNCTION authz_private.create_revision(public.resources) OWNER TO authz_freezer;
ALTER FUNCTION authz_private.open_submission(public.resources, UUID[], UUID[], UUID[]) OWNER TO authz_freezer;
ALTER FUNCTION authz_private.create_proposal(public.resources, UUID[], UUID[], UUID[]) OWNER TO authz_freezer;
ALTER FUNCTION authz_private.lock_proposal(UUID, UUID, BOOLEAN) OWNER TO authz_freezer;
ALTER FUNCTION authz_private.open_proposal(public.resources) OWNER TO authz_freezer;
ALTER FUNCTION authz_private.delete_unused_savepoints(UUID, UUID) OWNER TO authz_freezer;
ALTER FUNCTION authz_private.close_submission(public.proposals, authz.submission_outcome) OWNER TO authz_freezer;
REVOKE EXECUTE ON FUNCTION authz_private.caller_holds(public.resources, authz.role),
  authz_private.lock_resource(UUID, UUID, authz.resource_kind, authz.role, BOOLEAN),
  authz_private.create_copy(public.resources, authz.resource_kind), authz_private.create_fork(public.resources, BIGINT),
  authz_private.create_savepoint(public.resources), authz_private.create_revision(public.resources),
  authz_private.open_submission(public.resources, UUID[], UUID[], UUID[]),
  authz_private.create_proposal(public.resources, UUID[], UUID[], UUID[]), authz_private.lock_proposal(UUID, UUID, BOOLEAN),
  authz_private.open_proposal(public.resources), authz_private.delete_unused_savepoints(UUID, UUID),
  authz_private.close_submission(public.proposals, authz.submission_outcome) FROM PUBLIC;

CREATE TABLE claimable_tables (
  table_schema TEXT NOT NULL CHECK (table_schema <> '' AND length(table_schema) <= 63),
  table_name TEXT NOT NULL CHECK (table_name <> '' AND length(table_name) <= 63),
  namespace_column TEXT NOT NULL CHECK (namespace_column <> '' AND length(namespace_column) <= 63),
  id_column TEXT NOT NULL CHECK (id_column <> '' AND length(id_column) <= 63),
  PRIMARY KEY (table_schema, table_name),
  CHECK (namespace_column <> id_column)
);
COMMENT ON TABLE claimable_tables IS 'Application tables whose rows belong to an ownable or to a copy of one, written by the generator in `roots/`. An edit claim on the ownable covers them.';
COMMENT ON COLUMN claimable_tables.table_schema IS 'Schema of the table.';
COMMENT ON COLUMN claimable_tables.table_name IS 'Name of the table within its schema.';
COMMENT ON COLUMN claimable_tables.namespace_column IS 'Column of the table holding the namespace of the ownable or copy a row belongs to.';
COMMENT ON COLUMN claimable_tables.id_column IS 'Column of the table holding the identifier of the ownable or copy a row belongs to.';
ALTER TABLE claimable_tables ENABLE ROW LEVEL SECURITY;
ALTER TABLE claimable_tables FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE claimable_tables
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
GRANT SELECT ON claimable_tables TO authenticated, bot_installation, delegated;
CREATE POLICY claimable_tables_select ON claimable_tables FOR SELECT TO authenticated, bot_installation, delegated
  USING (TRUE);

CREATE POLICY claimable_tables_bot_block ON claimable_tables AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY claimable_tables_delegated_consent ON claimable_tables AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY claimable_tables_bot_read ON claimable_tables AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('claimable_tables', 'read'::authz.list_verb)));

CREATE POLICY claimable_tables_platform_user_block ON claimable_tables AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE TABLE edit_claims (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  resource_namespace_id UUID NOT NULL,
  resource_id UUID NOT NULL,
  resource_kind authz.resource_kind NOT NULL CHECK (resource_kind IN ('ownable'::authz.resource_kind, 'fork'::authz.resource_kind)),
  user_id UUID REFERENCES users (id) ON DELETE CASCADE,
  installation_namespace_id UUID,
  installation_id UUID,
  holding BOOLEAN NOT NULL,
  started_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (namespace_id, id),
  UNIQUE NULLS NOT DISTINCT (resource_namespace_id, resource_id, user_id, installation_namespace_id, installation_id),
  CHECK ((installation_namespace_id IS NULL) = (installation_id IS NULL)),
  CHECK (user_id IS NOT NULL OR installation_id IS NOT NULL),
  CONSTRAINT edit_claims_installation_fkey
    FOREIGN KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
    REFERENCES app_installations (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE,
  CONSTRAINT edit_claims_resource_fkey
    FOREIGN KEY (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE
);
COMMENT ON TABLE edit_claims IS 'Who is editing an ownable or a fork, each claim lasting until its lease expires unless the editor refreshes it.';
COMMENT ON COLUMN edit_claims.namespace_id IS 'Namespace of the editor who created the claim.';
COMMENT ON COLUMN edit_claims.id IS 'Claim identifier within its namespace.';
COMMENT ON COLUMN edit_claims.organization_namespace_id IS 'Namespace of the organization containing the claimed resource.';
COMMENT ON COLUMN edit_claims.organization_id IS 'Identifier of the organization containing the claimed resource.';
COMMENT ON COLUMN edit_claims.resource_namespace_id IS 'Namespace of the claimed resource.';
COMMENT ON COLUMN edit_claims.resource_id IS 'Identifier of the claimed resource.';
COMMENT ON COLUMN edit_claims.resource_kind IS 'Kind of the claimed resource, `ownable` or `fork`.';
COMMENT ON COLUMN edit_claims.user_id IS 'User editing, absent for an installation acting on its own.';
COMMENT ON COLUMN edit_claims.installation_namespace_id IS 'Namespace of the installation editing, absent for a user without an app.';
COMMENT ON COLUMN edit_claims.installation_id IS 'Identifier of the installation editing, absent for a user without an app.';
COMMENT ON COLUMN edit_claims.holding IS 'Whether the claim keeps other editors out. A claim that does not hold only shows its editor.';
COMMENT ON COLUMN edit_claims.started_at IS 'Time the claim was created, set by the database.';
COMMENT ON COLUMN edit_claims.expires_at IS 'Time the lease ends, set by the database on creation and on every refresh.';
-- Admits one holding claim per resource.
CREATE UNIQUE INDEX edit_claims_holder_key ON edit_claims (resource_namespace_id, resource_id) WHERE holding;
-- Supports cascading installation deletion and the claims in an organization.
CREATE INDEX ON edit_claims (organization_namespace_id, organization_id, installation_namespace_id, installation_id);
-- Supports cascading user deletion.
CREATE INDEX ON edit_claims (user_id);
ALTER TABLE edit_claims ENABLE ROW LEVEL SECURITY;
ALTER TABLE edit_claims FORCE ROW LEVEL SECURITY;

-- When a claim created or refreshed now expires. A deployment replaces this function to change the lease.
CREATE FUNCTION authz.edit_claim_expiry() RETURNS TIMESTAMPTZ
LANGUAGE sql STABLE SET search_path = pg_catalog, pg_temp AS $$
  SELECT now() + interval '60 seconds'
$$;
REVOKE EXECUTE ON FUNCTION authz.edit_claim_expiry() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION authz.edit_claim_expiry() TO authenticated, bot_installation, delegated;

-- Refuses a claim created or refreshed on an archived resource. It reads with the editor's rights, and the check of the
-- resource refuses a hidden one.
CREATE FUNCTION authz_write.check_edit_claim_archive() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.resources resource
    WHERE resource.namespace_id = NEW.resource_namespace_id AND resource.id = NEW.resource_id AND resource.archived) THEN
    RAISE EXCEPTION 'an archived resource cannot be claimed' USING ERRCODE = 'object_not_in_prerequisite_state';
  END IF;
  RETURN NEW;
END
$$;

-- Stamps the start and the lease of a new claim.
CREATE FUNCTION authz_write.stamp_edit_claim() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  NEW.started_at := now();
  NEW.expires_at := authz.edit_claim_expiry();
  RETURN NEW;
END
$$;

-- Extends the lease of a refreshed claim.
CREATE FUNCTION authz_write.refresh_edit_claim() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  NEW.expires_at := authz.edit_claim_expiry();
  RETURN NEW;
END
$$;

-- Deletes the expired claims on a resource, whoever holds them, so a new claim takes their place.
CREATE FUNCTION authz_write.delete_expired_edit_claims() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  DELETE FROM public.edit_claims
  WHERE resource_namespace_id = NEW.resource_namespace_id AND resource_id = NEW.resource_id AND expires_at <= now();
  RETURN NEW;
END
$$;
ALTER FUNCTION authz_write.delete_expired_edit_claims() OWNER TO authz_writer;
GRANT SELECT, DELETE ON edit_claims TO authz_writer;
REVOKE EXECUTE ON FUNCTION authz_write.check_edit_claim_archive(), authz_write.stamp_edit_claim(), authz_write.refresh_edit_claim(),
  authz_write.delete_expired_edit_claims() FROM PUBLIC, authenticated;

-- Before a claim is created or refreshed, checks its resource is not archived.
CREATE TRIGGER edit_claims_check_archive BEFORE INSERT OR UPDATE OF expires_at ON edit_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_edit_claim_archive();
-- Before claim insertion, checks the resource belongs to the claim's organization and kind.
CREATE TRIGGER edit_claims_check_resource BEFORE INSERT ON edit_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_grant_resource();
-- Before claim insertion, deletes the expired claims on its resource.
CREATE TRIGGER edit_claims_delete_expired BEFORE INSERT ON edit_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.delete_expired_edit_claims();
-- Before claim insertion, stamps its start and its lease.
CREATE TRIGGER edit_claims_stamp BEFORE INSERT ON edit_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.stamp_edit_claim();
-- Before a claim is refreshed, extends its lease.
CREATE TRIGGER edit_claims_refresh BEFORE UPDATE OF expires_at ON edit_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.refresh_edit_claim();

-- Refuses to archive, restore or move an ownable or a fork another editor holds.
-- It reads every claim, as an app whose list leaves out the claims is refused too.
CREATE FUNCTION authz_write.check_resource_claim() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.edit_claims claim
    WHERE claim.resource_namespace_id = OLD.namespace_id AND claim.resource_id = OLD.id AND claim.holding AND claim.expires_at > now()
      AND (claim.user_id IS DISTINCT FROM authz.user_id()
        OR claim.installation_namespace_id IS DISTINCT FROM authz.acting_installation_namespace_id()
        OR claim.installation_id IS DISTINCT FROM authz.acting_installation_id())) THEN
    RAISE EXCEPTION 'another editor holds this resource' USING ERRCODE = 'object_in_use';
  END IF;
  RETURN NEW;
END
$$;
ALTER FUNCTION authz_write.check_resource_claim() OWNER TO authz_writer;

-- Refuses to delete an ownable or a fork another editor holds, reading every claim alike.
CREATE FUNCTION authz_write.check_resource_delete_claim() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.edit_claims claim
    WHERE claim.resource_namespace_id = OLD.namespace_id AND claim.resource_id = OLD.id AND claim.holding AND claim.expires_at > now()
      AND (claim.user_id IS DISTINCT FROM authz.user_id()
        OR claim.installation_namespace_id IS DISTINCT FROM authz.acting_installation_namespace_id()
        OR claim.installation_id IS DISTINCT FROM authz.acting_installation_id())) THEN
    RAISE EXCEPTION 'another editor holds this resource' USING ERRCODE = 'object_in_use';
  END IF;
  RETURN OLD;
END
$$;
ALTER FUNCTION authz_write.check_resource_delete_claim() OWNER TO authz_writer;
GRANT EXECUTE ON FUNCTION authz.user_id() TO authz_writer;
REVOKE EXECUTE ON FUNCTION authz_write.check_resource_claim(), authz_write.check_resource_delete_claim() FROM PUBLIC, authenticated;

-- Before a caller archives, restores or moves an ownable or a fork, checks no other editor holds it. A change a foreign
-- key carries over runs as the owner of the table and passes. The replica needs this name to sort before
-- resources_stamp_archived_at, which assigns a column read here.
CREATE TRIGGER resources_check_claim BEFORE UPDATE ON resources
  FOR EACH ROW WHEN (current_user IN ('authenticated', 'bot_installation', 'delegated') AND OLD.kind IN ('ownable', 'fork')
    AND (OLD.archived_at, OLD.parent_namespace_id, OLD.parent_id) IS DISTINCT FROM (NEW.archived_at, NEW.parent_namespace_id, NEW.parent_id))
  EXECUTE FUNCTION authz_write.check_resource_claim();
-- Before a caller deletes an ownable or a fork, checks no other editor holds it. A deletion a foreign key carries over
-- runs as the owner of the table and passes.
CREATE TRIGGER resources_check_delete_claim BEFORE DELETE ON resources
  FOR EACH ROW WHEN (current_user IN ('authenticated', 'bot_installation', 'delegated') AND OLD.kind IN ('ownable', 'fork'))
  EXECUTE FUNCTION authz_write.check_resource_delete_claim();

REVOKE ALL ON TABLE edit_claims
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
GRANT SELECT,
  INSERT (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind,
    user_id, installation_namespace_id, installation_id, holding, started_at, expires_at),
  UPDATE (expires_at), DELETE
  ON edit_claims TO authenticated, bot_installation, delegated;
CREATE POLICY edit_claims_select ON edit_claims FOR SELECT TO authenticated, bot_installation, delegated
  USING (expires_at > (SELECT now())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('reader'))
      OR EXISTS (SELECT 1 FROM authz.residual_reader_resources reached
        WHERE reached.namespace_id = edit_claims.resource_namespace_id AND reached.id = edit_claims.resource_id)));
CREATE POLICY edit_claims_insert ON edit_claims FOR INSERT TO authenticated, bot_installation, delegated
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
    AND user_id IS NOT DISTINCT FROM (SELECT authz.user_id())
    AND installation_namespace_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_namespace_id())
    AND installation_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_id())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = edit_claims.resource_namespace_id AND reached.id = edit_claims.resource_id)));
CREATE POLICY edit_claims_update ON edit_claims FOR UPDATE TO authenticated, bot_installation, delegated
  USING (user_id IS NOT DISTINCT FROM (SELECT authz.user_id())
    AND installation_namespace_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_namespace_id())
    AND installation_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_id())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = edit_claims.resource_namespace_id AND reached.id = edit_claims.resource_id)))
  WITH CHECK (user_id IS NOT DISTINCT FROM (SELECT authz.user_id())
    AND installation_namespace_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_namespace_id())
    AND installation_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_id())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = edit_claims.resource_namespace_id AND reached.id = edit_claims.resource_id)));
CREATE POLICY edit_claims_delete ON edit_claims FOR DELETE TO authenticated, bot_installation, delegated
  USING (user_id IS NOT DISTINCT FROM (SELECT authz.user_id())
    AND installation_namespace_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_namespace_id())
    AND installation_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_id()));

CREATE POLICY edit_claims_blocked ON edit_claims AS RESTRICTIVE FOR ALL TO authenticated, bot_installation, delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));

CREATE POLICY edit_claims_bot_block ON edit_claims AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY edit_claims_delegated_consent ON edit_claims AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY edit_claims_bot_read ON edit_claims AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('edit_claims', 'read'::authz.list_verb)));

CREATE POLICY edit_claims_bot_insert ON edit_claims AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('edit_claims', 'insert'::authz.list_verb)));

CREATE POLICY edit_claims_bot_update ON edit_claims AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('edit_claims', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('edit_claims', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('edit_claims', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('edit_claims', 'read'::authz.list_verb)));

CREATE POLICY edit_claims_bot_delete ON edit_claims AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('edit_claims', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('edit_claims', 'read'::authz.list_verb)));

CREATE POLICY edit_claims_platform_user_block ON edit_claims AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

-- Marks a text column several editors change at once. A claim on one of its values never keeps another editor out.
CREATE DOMAIN authz.co_edited_text AS TEXT;

CREATE TABLE co_edited_columns (
  table_schema TEXT NOT NULL CHECK (table_schema <> '' AND length(table_schema) <= 63),
  table_name TEXT NOT NULL CHECK (table_name <> '' AND length(table_name) <= 63),
  column_name TEXT NOT NULL CHECK (column_name <> '' AND length(column_name) <= 63),
  PRIMARY KEY (table_schema, table_name, column_name),
  CONSTRAINT co_edited_columns_table_fkey
    FOREIGN KEY (table_schema, table_name) REFERENCES claimable_tables (table_schema, table_name) ON DELETE CASCADE
);
COMMENT ON TABLE co_edited_columns IS 'Columns of type `authz.co_edited_text` in the claimable tables, written by the generator in `roots/`. A field claim names one of their values.';
COMMENT ON COLUMN co_edited_columns.table_schema IS 'Schema of the table holding the column.';
COMMENT ON COLUMN co_edited_columns.table_name IS 'Name of the table holding the column.';
COMMENT ON COLUMN co_edited_columns.column_name IS 'Name of the column within its table.';
ALTER TABLE co_edited_columns ENABLE ROW LEVEL SECURITY;
ALTER TABLE co_edited_columns FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE co_edited_columns
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
GRANT SELECT ON co_edited_columns TO authenticated, bot_installation, delegated;
CREATE POLICY co_edited_columns_select ON co_edited_columns FOR SELECT TO authenticated, bot_installation, delegated
  USING (TRUE);

CREATE POLICY co_edited_columns_bot_block ON co_edited_columns AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY co_edited_columns_delegated_consent ON co_edited_columns AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY co_edited_columns_bot_read ON co_edited_columns AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('co_edited_columns', 'read'::authz.list_verb)));

CREATE POLICY co_edited_columns_platform_user_block ON co_edited_columns AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

CREATE TABLE field_claims (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  resource_namespace_id UUID NOT NULL,
  resource_id UUID NOT NULL,
  resource_kind authz.resource_kind NOT NULL CHECK (resource_kind IN ('ownable'::authz.resource_kind, 'fork'::authz.resource_kind)),
  user_id UUID REFERENCES users (id) ON DELETE CASCADE,
  installation_namespace_id UUID,
  installation_id UUID,
  table_schema TEXT NOT NULL CHECK (table_schema <> '' AND length(table_schema) <= 63),
  table_name TEXT NOT NULL CHECK (table_name <> '' AND length(table_name) <= 63),
  column_name TEXT NOT NULL CHECK (column_name <> '' AND length(column_name) <= 63),
  row_namespace_id UUID NOT NULL,
  row_id UUID NOT NULL,
  started_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (namespace_id, id),
  CONSTRAINT field_claims_editor_key
    UNIQUE NULLS NOT DISTINCT (resource_namespace_id, resource_id, user_id, installation_namespace_id, installation_id,
      row_namespace_id, row_id, table_schema, table_name, column_name),
  CHECK ((installation_namespace_id IS NULL) = (installation_id IS NULL)),
  CHECK (user_id IS NOT NULL OR installation_id IS NOT NULL),
  CONSTRAINT field_claims_installation_fkey
    FOREIGN KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
    REFERENCES app_installations (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE,
  CONSTRAINT field_claims_column_fkey
    FOREIGN KEY (table_schema, table_name, column_name)
    REFERENCES co_edited_columns (table_schema, table_name, column_name) ON DELETE CASCADE,
  CONSTRAINT field_claims_resource_fkey
    FOREIGN KEY (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE
);
COMMENT ON TABLE field_claims IS 'Who is editing one co-edited field of an ownable or a fork, each claim lasting until its lease expires unless the editor refreshes it. It keeps no other editor out.';
COMMENT ON COLUMN field_claims.namespace_id IS 'Namespace of the editor who created the claim.';
COMMENT ON COLUMN field_claims.id IS 'Claim identifier within its namespace.';
COMMENT ON COLUMN field_claims.organization_namespace_id IS 'Namespace of the organization containing the claimed resource.';
COMMENT ON COLUMN field_claims.organization_id IS 'Identifier of the organization containing the claimed resource.';
COMMENT ON COLUMN field_claims.resource_namespace_id IS 'Namespace of the claimed resource.';
COMMENT ON COLUMN field_claims.resource_id IS 'Identifier of the claimed resource.';
COMMENT ON COLUMN field_claims.resource_kind IS 'Kind of the claimed resource, `ownable` or `fork`.';
COMMENT ON COLUMN field_claims.user_id IS 'User editing, absent for an installation acting on its own.';
COMMENT ON COLUMN field_claims.installation_namespace_id IS 'Namespace of the installation editing, absent for a user without an app.';
COMMENT ON COLUMN field_claims.installation_id IS 'Identifier of the installation editing, absent for a user without an app.';
COMMENT ON COLUMN field_claims.table_schema IS 'Schema of the table holding the field.';
COMMENT ON COLUMN field_claims.table_name IS 'Name of the table holding the field.';
COMMENT ON COLUMN field_claims.column_name IS 'Co-edited column of the field.';
COMMENT ON COLUMN field_claims.row_namespace_id IS 'Namespace of the row holding the field.';
COMMENT ON COLUMN field_claims.row_id IS 'Identifier of the row holding the field.';
COMMENT ON COLUMN field_claims.started_at IS 'Time the claim was created, set by the database.';
COMMENT ON COLUMN field_claims.expires_at IS 'Time the lease ends, set by the database on creation and on every refresh.';
-- Supports cascading deletion of a co-edited column.
CREATE INDEX ON field_claims (table_schema, table_name, column_name);
-- Supports cascading installation deletion and the claims in an organization.
CREATE INDEX ON field_claims (organization_namespace_id, organization_id, installation_namespace_id, installation_id);
-- Supports cascading user deletion.
CREATE INDEX ON field_claims (user_id);
ALTER TABLE field_claims ENABLE ROW LEVEL SECURITY;
ALTER TABLE field_claims FORCE ROW LEVEL SECURITY;

-- Deletes the expired field claims on a resource, whoever holds them, so a new claim takes their place.
CREATE FUNCTION authz_write.delete_expired_field_claims() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  DELETE FROM public.field_claims
  WHERE resource_namespace_id = NEW.resource_namespace_id AND resource_id = NEW.resource_id AND expires_at <= now();
  RETURN NEW;
END
$$;
ALTER FUNCTION authz_write.delete_expired_field_claims() OWNER TO authz_writer;
GRANT SELECT, DELETE ON field_claims TO authz_writer;
REVOKE EXECUTE ON FUNCTION authz_write.delete_expired_field_claims() FROM PUBLIC, authenticated;

-- Before a field claim is created or refreshed, checks its resource is not archived.
CREATE TRIGGER field_claims_check_archive BEFORE INSERT OR UPDATE OF expires_at ON field_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_edit_claim_archive();
-- Before field claim insertion, checks the resource belongs to the claim's organization and kind.
CREATE TRIGGER field_claims_check_resource BEFORE INSERT ON field_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_grant_resource();
-- Before field claim insertion, deletes the expired claims on its resource.
CREATE TRIGGER field_claims_delete_expired BEFORE INSERT ON field_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.delete_expired_field_claims();
-- Before field claim insertion, stamps its start and its lease.
CREATE TRIGGER field_claims_stamp BEFORE INSERT ON field_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.stamp_edit_claim();
-- Before a field claim is refreshed, extends its lease.
CREATE TRIGGER field_claims_refresh BEFORE UPDATE OF expires_at ON field_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.refresh_edit_claim();

REVOKE ALL ON TABLE field_claims
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
GRANT SELECT,
  INSERT (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind,
    user_id, installation_namespace_id, installation_id, table_schema, table_name, column_name, row_namespace_id, row_id,
    started_at, expires_at),
  UPDATE (expires_at), DELETE
  ON field_claims TO authenticated, bot_installation, delegated;
CREATE POLICY field_claims_select ON field_claims FOR SELECT TO authenticated, bot_installation, delegated
  USING (expires_at > (SELECT now())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('reader'))
      OR EXISTS (SELECT 1 FROM authz.residual_reader_resources reached
        WHERE reached.namespace_id = field_claims.resource_namespace_id AND reached.id = field_claims.resource_id)));
CREATE POLICY field_claims_insert ON field_claims FOR INSERT TO authenticated, bot_installation, delegated
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
    AND user_id IS NOT DISTINCT FROM (SELECT authz.user_id())
    AND installation_namespace_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_namespace_id())
    AND installation_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_id())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = field_claims.resource_namespace_id AND reached.id = field_claims.resource_id)));
CREATE POLICY field_claims_update ON field_claims FOR UPDATE TO authenticated, bot_installation, delegated
  USING (user_id IS NOT DISTINCT FROM (SELECT authz.user_id())
    AND installation_namespace_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_namespace_id())
    AND installation_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_id())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = field_claims.resource_namespace_id AND reached.id = field_claims.resource_id)))
  WITH CHECK (user_id IS NOT DISTINCT FROM (SELECT authz.user_id())
    AND installation_namespace_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_namespace_id())
    AND installation_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_id())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = field_claims.resource_namespace_id AND reached.id = field_claims.resource_id)));
CREATE POLICY field_claims_delete ON field_claims FOR DELETE TO authenticated, bot_installation, delegated
  USING (user_id IS NOT DISTINCT FROM (SELECT authz.user_id())
    AND installation_namespace_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_namespace_id())
    AND installation_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_id()));

CREATE POLICY field_claims_blocked ON field_claims AS RESTRICTIVE FOR ALL TO authenticated, bot_installation, delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));

CREATE POLICY field_claims_bot_block ON field_claims AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY field_claims_delegated_consent ON field_claims AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY field_claims_bot_read ON field_claims AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('field_claims', 'read'::authz.list_verb)));

CREATE POLICY field_claims_bot_insert ON field_claims AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('field_claims', 'insert'::authz.list_verb)));

CREATE POLICY field_claims_bot_update ON field_claims AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('field_claims', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('field_claims', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('field_claims', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('field_claims', 'read'::authz.list_verb)));

CREATE POLICY field_claims_bot_delete ON field_claims AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('field_claims', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('field_claims', 'read'::authz.list_verb)));

CREATE POLICY field_claims_platform_user_block ON field_claims AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));

-- Deletes the expired claims of every resource for `claim_service` and returns how many. Each deployment schedules the
-- call. It skips a claim another transaction is refreshing or replacing, so it never deadlocks with an editor.
CREATE FUNCTION authz.purge_expired_claims() RETURNS BIGINT
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  purged_edits BIGINT;
  purged_fields BIGINT;
BEGIN
  DELETE FROM public.edit_claims WHERE (namespace_id, id) IN (
    SELECT claim.namespace_id, claim.id FROM public.edit_claims claim WHERE claim.expires_at <= now() FOR UPDATE SKIP LOCKED);
  GET DIAGNOSTICS purged_edits = ROW_COUNT;
  DELETE FROM public.field_claims WHERE (namespace_id, id) IN (
    SELECT claim.namespace_id, claim.id FROM public.field_claims claim WHERE claim.expires_at <= now() FOR UPDATE SKIP LOCKED);
  GET DIAGNOSTICS purged_fields = ROW_COUNT;
  RETURN purged_edits + purged_fields;
END
$$;
ALTER FUNCTION authz.purge_expired_claims() OWNER TO authz_writer;
-- Locking a row takes the right to update a column of it.
GRANT UPDATE (expires_at) ON edit_claims, field_claims TO authz_writer;
REVOKE EXECUTE ON FUNCTION authz.purge_expired_claims() FROM PUBLIC;
GRANT USAGE ON SCHEMA authz TO claim_service;
GRANT EXECUTE ON FUNCTION authz.purge_expired_claims() TO claim_service;

-- The stored editing history of co-edited texts. A client writes a state and then its text in one
-- transaction, the order in which an acceptance or a refresh locks them.
CREATE TABLE co_edited_states (
  resource_namespace_id UUID NOT NULL,
  resource_id UUID NOT NULL,
  row_namespace_id UUID NOT NULL,
  row_id UUID NOT NULL,
  table_schema TEXT NOT NULL CHECK (table_schema <> '' AND length(table_schema) <= 63),
  table_name TEXT NOT NULL CHECK (table_name <> '' AND length(table_name) <= 63),
  column_name TEXT NOT NULL CHECK (column_name <> '' AND length(column_name) <= 63),
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  resource_kind authz.resource_kind NOT NULL
    CHECK (resource_kind IN ('ownable'::authz.resource_kind, 'fork'::authz.resource_kind, 'proposal'::authz.resource_kind)),
  state BYTEA NOT NULL CHECK (octet_length(state) BETWEEN 1 AND 1048576),
  live_updated_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (resource_namespace_id, resource_id, row_namespace_id, row_id, table_schema, table_name, column_name),
  CONSTRAINT co_edited_states_live_check CHECK (live_updated_at IS NULL OR resource_kind <> 'ownable'::authz.resource_kind),
  CONSTRAINT co_edited_states_column_fkey
    FOREIGN KEY (table_schema, table_name, column_name)
    REFERENCES co_edited_columns (table_schema, table_name, column_name) ON DELETE CASCADE,
  CONSTRAINT co_edited_states_resource_fkey
    FOREIGN KEY (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE
);
COMMENT ON TABLE co_edited_states IS 'The merged `loro` state of each co-edited field of an ownable, a fork or a proposal. It holds deleted text, so only writers of the resource read it. The text column counts when the two differ. Clients write the state before the text, in one transaction.';
COMMENT ON COLUMN co_edited_states.resource_namespace_id IS 'Namespace of the resource holding the field.';
COMMENT ON COLUMN co_edited_states.resource_id IS 'Identifier of the resource holding the field.';
COMMENT ON COLUMN co_edited_states.row_namespace_id IS 'Namespace of the row holding the field.';
COMMENT ON COLUMN co_edited_states.row_id IS 'Identifier of the row holding the field.';
COMMENT ON COLUMN co_edited_states.table_schema IS 'Schema of the table holding the field.';
COMMENT ON COLUMN co_edited_states.table_name IS 'Name of the table holding the field.';
COMMENT ON COLUMN co_edited_states.column_name IS 'Co-edited column of the field.';
COMMENT ON COLUMN co_edited_states.organization_namespace_id IS 'Namespace of the organization containing the resource.';
COMMENT ON COLUMN co_edited_states.organization_id IS 'Identifier of the organization containing the resource.';
COMMENT ON COLUMN co_edited_states.resource_kind IS 'Kind of the resource, `ownable`, `fork` or `proposal`.';
COMMENT ON COLUMN co_edited_states.state IS 'The `loro` state as clients wrote it. The database does not read it, so its authors are what clients claim.';
COMMENT ON COLUMN co_edited_states.live_updated_at IS 'The `updated_at` of the live state a fork or a proposal contains, absent when it contains none.';
COMMENT ON COLUMN co_edited_states.updated_at IS 'Version of the state, set by the database on every write.';
-- Supports cascading deletion of a co-edited column.
CREATE INDEX ON co_edited_states (table_schema, table_name, column_name);
ALTER TABLE co_edited_states ENABLE ROW LEVEL SECURITY;
ALTER TABLE co_edited_states FORCE ROW LEVEL SECURITY;

-- Refuses a state written on an archived resource. It reads with the writer's rights, and the check of the resource
-- refuses a hidden one.
CREATE FUNCTION authz_write.check_co_edited_state_archive() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.resources resource
    WHERE resource.namespace_id = NEW.resource_namespace_id AND resource.id = NEW.resource_id AND resource.archived) THEN
    RAISE EXCEPTION 'the texts of an archived resource cannot be edited' USING ERRCODE = 'object_not_in_prerequisite_state';
  END IF;
  RETURN NEW;
END
$$;

-- Stamps the version of a written state.
CREATE FUNCTION authz_write.stamp_co_edited_state() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END
$$;

REVOKE EXECUTE ON FUNCTION authz_write.check_co_edited_state_archive(), authz_write.stamp_co_edited_state() FROM PUBLIC, authenticated;

-- Before a state is written, checks its resource is not archived.
CREATE TRIGGER co_edited_states_check_archive BEFORE INSERT OR UPDATE ON co_edited_states
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_co_edited_state_archive();
-- Before state insertion, checks the resource belongs to the state's organization and kind.
CREATE TRIGGER co_edited_states_check_resource BEFORE INSERT ON co_edited_states
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_grant_resource();
-- Before a state is written, stamps its version.
CREATE TRIGGER co_edited_states_stamp BEFORE INSERT OR UPDATE ON co_edited_states
  FOR EACH ROW EXECUTE FUNCTION authz_write.stamp_co_edited_state();

REVOKE ALL ON TABLE co_edited_states
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
GRANT SELECT,
  INSERT (resource_namespace_id, resource_id, row_namespace_id, row_id, table_schema, table_name, column_name,
    organization_namespace_id, organization_id, resource_kind, state, live_updated_at, updated_at),
  UPDATE (state, live_updated_at, updated_at)
  ON co_edited_states TO authenticated, bot_installation, delegated;
CREATE POLICY co_edited_states_select ON co_edited_states FOR SELECT TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = co_edited_states.resource_namespace_id AND reached.id = co_edited_states.resource_id));
CREATE POLICY co_edited_states_insert ON co_edited_states FOR INSERT TO authenticated, bot_installation, delegated
  WITH CHECK (resource_kind IN ('ownable'::authz.resource_kind, 'fork'::authz.resource_kind)
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = co_edited_states.resource_namespace_id AND reached.id = co_edited_states.resource_id)));
CREATE POLICY co_edited_states_update ON co_edited_states FOR UPDATE TO authenticated, bot_installation, delegated
  USING (resource_kind IN ('ownable'::authz.resource_kind, 'fork'::authz.resource_kind)
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = co_edited_states.resource_namespace_id AND reached.id = co_edited_states.resource_id)))
  WITH CHECK (resource_kind IN ('ownable'::authz.resource_kind, 'fork'::authz.resource_kind)
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = co_edited_states.resource_namespace_id AND reached.id = co_edited_states.resource_id)));

CREATE POLICY co_edited_states_blocked ON co_edited_states AS RESTRICTIVE FOR ALL TO authenticated, bot_installation, delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));

CREATE POLICY co_edited_states_bot_block ON co_edited_states AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY co_edited_states_delegated_consent ON co_edited_states AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY co_edited_states_bot_read ON co_edited_states AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('co_edited_states', 'read'::authz.list_verb)));

CREATE POLICY co_edited_states_bot_insert ON co_edited_states AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('co_edited_states', 'insert'::authz.list_verb)));

CREATE POLICY co_edited_states_bot_update ON co_edited_states AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('co_edited_states', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('co_edited_states', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('co_edited_states', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('co_edited_states', 'read'::authz.list_verb)));

CREATE POLICY co_edited_states_platform_user_block ON co_edited_states AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));
