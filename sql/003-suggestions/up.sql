-- Order of the base savepoints frozen for a fork, the highest numbered being its base.
CREATE TABLE savepoints (
  -- Namespace of the savepoint resource.
  namespace_id UUID NOT NULL,
  -- Identifier of the savepoint resource within its namespace.
  id UUID NOT NULL,
  -- Resource category of the savepoint, always `savepoint`.
  kind authz.resource_kind GENERATED ALWAYS AS ('savepoint'::authz.resource_kind) STORED NOT NULL,
  -- Namespace of the fork the savepoint sits under.
  fork_namespace_id UUID NOT NULL,
  -- Identifier of the fork the savepoint sits under.
  fork_id UUID NOT NULL,
  -- Position of the savepoint among its fork's savepoints, starting at one.
  number BIGINT NOT NULL CHECK (number > 0),
  PRIMARY KEY (namespace_id, id),
  UNIQUE (fork_namespace_id, fork_id, number),
  -- Proposals check through this key that their savepoint belongs to their submission's fork.
  UNIQUE (namespace_id, id, fork_namespace_id, fork_id),
  FOREIGN KEY (namespace_id, id, kind) REFERENCES resources (namespace_id, id, kind) ON DELETE CASCADE,
  FOREIGN KEY (namespace_id, id, fork_namespace_id, fork_id)
    REFERENCES resources (namespace_id, id, parent_namespace_id, parent_id) ON DELETE CASCADE
);
ALTER TABLE savepoints ENABLE ROW LEVEL SECURITY;
ALTER TABLE savepoints FORCE ROW LEVEL SECURITY;

-- Order of the frozen copies submitted for review under a submission, the highest numbered being the one under review.
CREATE TABLE proposals (
  -- Namespace of the proposal resource.
  namespace_id UUID NOT NULL,
  -- Identifier of the proposal resource within its namespace.
  id UUID NOT NULL,
  -- Resource category of the proposal, always `proposal`.
  kind authz.resource_kind GENERATED ALWAYS AS ('proposal'::authz.resource_kind) STORED NOT NULL,
  -- Namespace of the submission the proposal sits under.
  submission_namespace_id UUID NOT NULL,
  -- Identifier of the submission the proposal sits under.
  submission_id UUID NOT NULL,
  -- Namespace of the fork the submission sits under.
  fork_namespace_id UUID NOT NULL,
  -- Identifier of the fork the submission sits under.
  fork_id UUID NOT NULL,
  -- Position of the proposal among its submission's proposals, starting at one.
  number BIGINT NOT NULL CHECK (number > 0),
  -- Namespace of the savepoint the proposal was taken against.
  savepoint_namespace_id UUID NOT NULL,
  -- Identifier of the savepoint the proposal was taken against.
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
-- Supports the foreign key keeping a savepoint while a proposal names it.
CREATE INDEX ON proposals (savepoint_namespace_id, savepoint_id, fork_namespace_id, fork_id);
ALTER TABLE proposals ENABLE ROW LEVEL SECURITY;
ALTER TABLE proposals FORCE ROW LEVEL SECURITY;

-- Order of the published copies of a live root, the highest numbered being the newest.
CREATE TABLE revisions (
  -- Namespace of the revision resource.
  namespace_id UUID NOT NULL,
  -- Identifier of the revision resource within its namespace.
  id UUID NOT NULL,
  -- Resource category of the revision, always `revision`.
  kind authz.resource_kind GENERATED ALWAYS AS ('revision'::authz.resource_kind) STORED NOT NULL,
  -- Namespace of the live root the revision was published from.
  root_namespace_id UUID NOT NULL,
  -- Identifier of the live root the revision was published from.
  root_id UUID NOT NULL,
  -- Position of the revision among its live root's revisions, starting at one.
  number BIGINT NOT NULL CHECK (number > 0),
  PRIMARY KEY (namespace_id, id),
  UNIQUE (root_namespace_id, root_id, number),
  FOREIGN KEY (namespace_id, id, kind) REFERENCES resources (namespace_id, id, kind) ON DELETE CASCADE,
  FOREIGN KEY (namespace_id, id, root_namespace_id, root_id)
    REFERENCES resources (namespace_id, id, parent_namespace_id, parent_id) ON DELETE CASCADE
);
ALTER TABLE revisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE revisions FORCE ROW LEVEL SECURITY;

-- How a submission was closed.
CREATE TYPE authz.submission_outcome AS ENUM ('accepted', 'dismissed', 'withdrawn');

-- The closing decision of a submission, absent while the submission is open.
CREATE TABLE submission_decisions (
  -- Namespace of the decided submission.
  namespace_id UUID NOT NULL,
  -- Identifier of the decided submission.
  id UUID NOT NULL,
  -- Resource category of the decided submission, always `submission`.
  kind authz.resource_kind GENERATED ALWAYS AS ('submission'::authz.resource_kind) STORED NOT NULL,
  -- How the submission was closed, one of `accepted`, `dismissed` or `withdrawn`.
  outcome authz.submission_outcome NOT NULL,
  -- Identity of the user who decided, absent when an installation decided alone.
  decided_by_id UUID,
  -- Namespace of the installation that decided, alone or acting for the user.
  decided_by_installation_namespace_id UUID,
  -- Identifier of the installation that decided, alone or acting for the user.
  decided_by_installation_id UUID,
  -- Time of the decision.
  decided_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- Namespace of the proposal the decision was taken on, which closing deletes.
  proposal_namespace_id UUID NOT NULL,
  -- Identifier of the proposal the decision was taken on, which closing deletes.
  proposal_id UUID NOT NULL,
  PRIMARY KEY (namespace_id, id),
  CHECK ((decided_by_installation_namespace_id IS NULL) = (decided_by_installation_id IS NULL)),
  CHECK (decided_by_id IS NOT NULL OR decided_by_installation_id IS NOT NULL),
  FOREIGN KEY (namespace_id, id, kind) REFERENCES resources (namespace_id, id, kind) ON DELETE CASCADE
);
ALTER TABLE submission_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE submission_decisions FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE savepoints, proposals, revisions, submission_decisions
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
