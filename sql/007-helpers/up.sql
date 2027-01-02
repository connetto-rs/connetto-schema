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
