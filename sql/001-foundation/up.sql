CREATE SCHEMA authz;
REVOKE ALL ON SCHEMA authz FROM PUBLIC;
GRANT USAGE ON SCHEMA authz TO anon, authenticated, bot_installation, bot, delegated, authz_owner, authz_mover, identity_writer, app_registrar;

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
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
