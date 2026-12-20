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
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
