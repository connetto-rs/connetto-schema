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
