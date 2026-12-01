ALTER DEFAULT PRIVILEGES REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
ALTER DEFAULT PRIVILEGES FOR ROLE authz_owner REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;

GRANT SELECT ON grantees, users, platform_operators, organizations, memberships, invitations, teams, team_members,
  share_links, resources, grants, user_grants, user_blocks, installation_blocks, app_installations, installation_permissions TO authz_owner;
GRANT SELECT ON namespaces TO authz_owner;

CREATE FUNCTION authz.caller_id() RETURNS UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT NULLIF(current_setting('app.user_id', true), '')::uuid
$$;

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

CREATE FUNCTION authz.acting_installation_id() RETURNS UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT id FROM authz.acting_installation()
$$;

CREATE FUNCTION authz.acting_installation_namespace_id() RETURNS UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT CASE WHEN id IS NOT NULL THEN namespace_id END FROM authz.acting_installation()
$$;

CREATE FUNCTION authz.original_actor_id() RETURNS UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT NULLIF(current_setting('app.original_actor_id', true), '')::uuid
$$;

-- A JSON array of objects, each naming one link by `namespace_id` and `id` together. An object missing either names no
-- link, since a pair holding NULL matches no row.
CREATE FUNCTION authz.link_ids() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT link.namespace_id, link.id
  FROM jsonb_to_recordset(NULLIF(current_setting('app.link_ids', true), '')::jsonb) AS link (namespace_id uuid, id uuid)
$$;

CREATE FUNCTION authz.verified_email() RETURNS TEXT
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT lower(NULLIF(current_setting('app.verified_email', true), ''))
$$;

CREATE FUNCTION authz.max_tree_depth() RETURNS INTEGER
LANGUAGE sql IMMUTABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT 20
$$;

CREATE FUNCTION authz.blocking_organizations() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT block.organization_namespace_id, block.organization_id FROM public.user_blocks block
  WHERE block.user_id = (SELECT authz.caller_id())
    AND (block.expires_at IS NULL OR block.expires_at > now())
  UNION
  SELECT block.organization_namespace_id, block.organization_id FROM public.installation_blocks block
  WHERE block.installation_namespace_id = (SELECT authz.acting_installation_namespace_id())
    AND block.installation_id = (SELECT authz.acting_installation_id())
    AND (block.expires_at IS NULL OR block.expires_at > now())
$$;

-- The present user's namespace, or the installation's when it acts alone and its organization does not block it, so a
-- user owning none creates nowhere.
CREATE FUNCTION authz.caller_namespace() RETURNS SETOF UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT person.owned_namespace_id FROM public.users person
  WHERE person.id = (SELECT authz.caller_id())
  UNION ALL
  SELECT installation.owned_namespace_id FROM public.app_installations installation
  WHERE installation.namespace_id = (SELECT authz.acting_installation_namespace_id())
    AND installation.id = (SELECT authz.acting_installation_id())
    AND (SELECT authz.caller_id()) IS NULL
    AND NOT ((installation.organization_namespace_id, installation.organization_id)
      IN (SELECT * FROM authz.blocking_organizations()))
$$;

CREATE FUNCTION authz.capped_kinds(min_role authz.role)
RETURNS TABLE (organization_namespace_id UUID, organization_id UUID, kind authz.resource_kind)
LANGUAGE sql STABLE STRICT SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT permission.organization_namespace_id, permission.organization_id, permission.kind
  FROM public.installation_permissions permission
  WHERE permission.installation_namespace_id = (SELECT authz.acting_installation_namespace_id())
    AND permission.installation_id = (SELECT authz.acting_installation_id())
    AND permission.max_role >= min_role
    AND NOT ((permission.organization_namespace_id, permission.organization_id)
      IN (SELECT * FROM authz.blocking_organizations()))
$$;

CREATE FUNCTION authz.member_organizations() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT membership.organization_namespace_id, membership.organization_id FROM public.memberships membership
  WHERE membership.user_id = (SELECT authz.caller_id()) AND membership.state = 'active'::authz.membership_state
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (membership.organization_namespace_id, membership.organization_id, 'organization'::authz.resource_kind)
        IN (SELECT * FROM authz.capped_kinds('reader')))
    AND NOT ((membership.organization_namespace_id, membership.organization_id)
      IN (SELECT * FROM authz.blocking_organizations()))
$$;

CREATE FUNCTION authz.caller_grantees() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  WITH RECURSIVE reached (namespace_id, id) AS (
    SELECT grantee.namespace_id, grantee.id FROM public.grantees grantee
    WHERE grantee.namespace_id = (SELECT authz.acting_installation_namespace_id())
      AND grantee.id = (SELECT authz.acting_installation_id()) AND grantee.kind = 'installation'::authz.grantee_kind
      AND (SELECT authz.caller_id()) IS NULL
    UNION
    SELECT grantee.namespace_id, grantee.id FROM public.grantees grantee WHERE grantee.kind = 'everyone'::authz.grantee_kind
    UNION
    SELECT grantee.namespace_id, grantee.id FROM public.grantees grantee
    WHERE grantee.kind = 'signed_in'::authz.grantee_kind
      AND ((SELECT authz.caller_id()) IS NOT NULL OR (SELECT authz.acting_installation_id()) IS NOT NULL)
    UNION
    SELECT organization.namespace_id, organization.id FROM authz.member_organizations() organization
    UNION
    SELECT member.team_namespace_id, member.team_id FROM public.team_members member
    WHERE member.user_id = (SELECT authz.caller_id())
      AND (member.organization_namespace_id, member.organization_id) IN (SELECT * FROM authz.member_organizations())
    UNION
    SELECT link.namespace_id, link.id FROM public.share_links link
    WHERE (link.namespace_id, link.id) IN (SELECT * FROM authz.link_ids())
      AND link.revoked_at IS NULL AND (link.expires_at IS NULL OR link.expires_at > now())
      AND ((SELECT authz.acting_installation_id()) IS NULL
        OR (link.organization_namespace_id, link.organization_id, 'organization'::authz.resource_kind)
          IN (SELECT * FROM authz.capped_kinds('reader')))
      AND NOT ((link.organization_namespace_id, link.organization_id) IN (SELECT * FROM authz.blocking_organizations()))
    UNION
    SELECT team.parent_namespace_id, team.parent_id FROM public.teams team
    JOIN reached ON team.namespace_id = reached.namespace_id AND team.id = reached.id
    WHERE team.parent_id IS NOT NULL
  )
  SELECT reached.namespace_id, reached.id FROM reached
$$;

-- With audiences false, grants to everyone, signed_in and links are left out.
CREATE FUNCTION authz.granted_resources(min_role authz.role, audiences BOOLEAN) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT permission.resource_namespace_id, permission.resource_id FROM public.grants permission
  WHERE (permission.grantee_namespace_id, permission.grantee_id) IN (SELECT * FROM authz.caller_grantees())
    AND (audiences OR permission.grantee_kind NOT IN ('everyone'::authz.grantee_kind, 'signed_in'::authz.grantee_kind, 'link'::authz.grantee_kind))
    AND permission.role >= min_role AND (permission.expires_at IS NULL OR permission.expires_at > now())
    AND NOT ((permission.organization_namespace_id, permission.organization_id)
      IN (SELECT * FROM authz.blocking_organizations()))
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (permission.organization_namespace_id, permission.organization_id, 'organization'::authz.resource_kind)
        IN (SELECT * FROM authz.capped_kinds('reader')))
  UNION
  SELECT permission.resource_namespace_id, permission.resource_id FROM public.user_grants permission
  WHERE permission.user_id = (SELECT authz.caller_id())
    AND permission.role >= min_role AND (permission.expires_at IS NULL OR permission.expires_at > now())
    AND NOT ((permission.organization_namespace_id, permission.organization_id)
      IN (SELECT * FROM authz.blocking_organizations()))
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (permission.organization_namespace_id, permission.organization_id, 'organization'::authz.resource_kind)
        IN (SELECT * FROM authz.capped_kinds('reader')))
    AND NOT EXISTS (
      SELECT 1 FROM public.memberships membership
      WHERE membership.organization_namespace_id = permission.organization_namespace_id
        AND membership.organization_id = permission.organization_id
        AND membership.user_id = permission.user_id
        AND membership.state = 'deactivated'::authz.membership_state
    )
$$;

CREATE FUNCTION authz.containers_with(min_role authz.role, audiences BOOLEAN) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  WITH RECURSIVE reached (namespace_id, id) AS (
    SELECT granted.namespace_id, granted.id FROM authz.granted_resources(min_role, audiences) granted
    UNION
    SELECT child.namespace_id, child.id FROM reached JOIN public.resources child
      ON child.parent_namespace_id = reached.namespace_id AND child.parent_id = reached.id
    WHERE child.kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind)
  )
  SELECT reached.namespace_id, reached.id FROM reached
$$;

CREATE FUNCTION authz.reached_with(min_role authz.role, audiences BOOLEAN) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  WITH containers AS MATERIALIZED (
    SELECT * FROM authz.containers_with(min_role, audiences)
  )
  SELECT reached.namespace_id, reached.id FROM containers reached
  UNION
  SELECT child.namespace_id, child.id FROM public.resources child
  WHERE (child.parent_namespace_id, child.parent_id) IN (SELECT * FROM containers)
$$;


CREATE FUNCTION authz.residual_read_containers(min_role authz.role) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  WITH RECURSIVE containers (namespace_id, id) AS (
    SELECT resource.namespace_id, resource.id FROM public.resources resource
    WHERE (resource.namespace_id, resource.id) IN (SELECT * FROM authz.granted_resources(min_role, true))
      AND resource.kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind, 'ownable'::authz.resource_kind)
    UNION
    SELECT child.namespace_id, child.id FROM containers JOIN public.resources child
      ON child.parent_namespace_id = containers.namespace_id AND child.parent_id = containers.id
    WHERE child.kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind)
  )
  SELECT containers.namespace_id, containers.id FROM containers
$$;

CREATE FUNCTION authz.residual_read_reached(min_role authz.role) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  WITH containers AS MATERIALIZED (
    SELECT * FROM authz.residual_read_containers(min_role)
  )
  SELECT reached.namespace_id, reached.id FROM containers reached
  UNION
  SELECT child.namespace_id, child.id FROM public.resources child
  WHERE (child.parent_namespace_id, child.parent_id) IN (SELECT * FROM containers)
$$;

CREATE FUNCTION authz.residual_read_resources(min_role authz.role) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT resource.namespace_id, resource.id FROM public.resources resource
  WHERE (resource.namespace_id, resource.id) IN (SELECT * FROM authz.residual_read_reached(min_role))
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (resource.organization_namespace_id, resource.organization_id, resource.kind)
        IN (SELECT * FROM authz.capped_kinds(min_role)))
$$;

CREATE FUNCTION authz.organization_resources_with(resource_kind authz.resource_kind, min_role authz.role)
RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT resource.organization_namespace_id, resource.organization_id FROM public.resources resource
  WHERE resource.kind = 'organization'::authz.resource_kind
    AND (resource.namespace_id, resource.id) IN (SELECT * FROM authz.granted_resources(min_role, true))
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (resource.organization_namespace_id, resource.organization_id, resource_kind)
        IN (SELECT * FROM authz.capped_kinds(min_role)))
$$;

CREATE FUNCTION authz.resources_with(min_role authz.role) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  WITH RECURSIVE granted AS MATERIALIZED (
    SELECT * FROM authz.granted_resources(min_role, true)
  ), organizations AS MATERIALIZED (
    SELECT resource.organization_namespace_id AS namespace_id, resource.organization_id AS id
    FROM public.resources resource
    WHERE resource.kind = 'organization'::authz.resource_kind
      AND (resource.namespace_id, resource.id) IN (SELECT * FROM granted)
  ), containers (namespace_id, id) AS (
    SELECT resource.namespace_id, resource.id FROM public.resources resource
    WHERE (resource.namespace_id, resource.id) IN (SELECT * FROM granted)
      AND resource.kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind, 'ownable'::authz.resource_kind)
      AND NOT ((resource.organization_namespace_id, resource.organization_id) IN (SELECT * FROM organizations))
    UNION
    SELECT child.namespace_id, child.id FROM containers JOIN public.resources child
      ON child.parent_namespace_id = containers.namespace_id AND child.parent_id = containers.id
    WHERE child.kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind)
  ), residual AS (
    SELECT * FROM containers
    UNION
    SELECT child.namespace_id, child.id FROM public.resources child
    WHERE (child.parent_namespace_id, child.parent_id) IN (SELECT * FROM containers)
  )
  SELECT resource.namespace_id, resource.id FROM organizations
  JOIN public.resources resource
    ON resource.organization_namespace_id = organizations.namespace_id AND resource.organization_id = organizations.id
  WHERE ((SELECT authz.acting_installation_id()) IS NULL
      OR (resource.organization_namespace_id, resource.organization_id, resource.kind)
        IN (SELECT * FROM authz.capped_kinds(min_role)))
  UNION
  SELECT resource.namespace_id, resource.id FROM residual
  JOIN public.resources resource
    ON resource.namespace_id = residual.namespace_id AND resource.id = residual.id
  WHERE ((SELECT authz.acting_installation_id()) IS NULL
      OR (resource.organization_namespace_id, resource.organization_id, resource.kind)
        IN (SELECT * FROM authz.capped_kinds(min_role)))
$$;

-- Writers share only through a grant naming them, so an audience or a link never mints a grant that outlives it.
CREATE FUNCTION authz.writer_sharable_resources() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT resource.namespace_id, resource.id FROM authz.reached_with('writer'::authz.role, false) reached
  JOIN public.resources resource ON resource.namespace_id = reached.namespace_id AND resource.id = reached.id
  WHERE resource.writers_can_share
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (resource.organization_namespace_id, resource.organization_id, resource.kind)
        IN (SELECT * FROM authz.capped_kinds('writer')))
$$;

CREATE FUNCTION authz.sharable_grants() RETURNS TABLE (resource_namespace_id UUID, resource_id UUID, role authz.role)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT resource.namespace_id, resource.id, allowed.role
  FROM authz.resources_with('admin') resource
  CROSS JOIN unnest(enum_range(NULL::authz.role)) allowed(role)
  UNION
  SELECT resource.namespace_id, resource.id, allowed.role FROM authz.writer_sharable_resources() resource
  CROSS JOIN (VALUES ('reader'::authz.role), ('writer'::authz.role)) allowed(role)
$$;

CREATE FUNCTION authz.sharable_resources() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT resource.namespace_id, resource.id FROM authz.resources_with('admin') resource
  UNION
  SELECT resource.namespace_id, resource.id FROM authz.writer_sharable_resources() resource
$$;

CREATE FUNCTION authz.co_member_users() RETURNS SETOF UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT membership.user_id FROM public.memberships membership
  WHERE (membership.organization_namespace_id, membership.organization_id) IN (SELECT * FROM authz.member_organizations())
    AND membership.state = 'active'::authz.membership_state
    AND NOT ((membership.organization_namespace_id, membership.organization_id)
      IN (SELECT * FROM authz.blocking_organizations()))
$$;

CREATE FUNCTION authz.administered_teams() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT member.team_namespace_id, member.team_id FROM public.team_members member
  JOIN public.memberships membership
    ON membership.organization_namespace_id = member.organization_namespace_id
      AND membership.organization_id = member.organization_id
      AND membership.user_id = member.user_id
  WHERE member.user_id = (SELECT authz.caller_id())
    AND member.team_role = 'admin'::authz.team_role AND membership.state = 'active'::authz.membership_state
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (membership.organization_namespace_id, membership.organization_id, 'organization'::authz.resource_kind)
        IN (SELECT * FROM authz.capped_kinds('admin')))
    AND NOT ((member.organization_namespace_id, member.organization_id)
      IN (SELECT * FROM authz.blocking_organizations()))
$$;

CREATE FUNCTION authz.team_admin_organizations() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT team.organization_namespace_id, team.organization_id FROM public.teams team
  WHERE (team.namespace_id, team.id) IN (SELECT * FROM authz.administered_teams())
$$;

CREATE FUNCTION authz.organizations_reaching(min_role authz.role) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT resource.organization_namespace_id, resource.organization_id FROM public.resources resource
  WHERE (resource.namespace_id, resource.id) IN (SELECT * FROM authz.resources_with(min_role))
$$;

CREATE FUNCTION authz.organizations_with(min_role authz.role) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT resource.organization_namespace_id, resource.organization_id FROM public.resources resource
  WHERE resource.kind = 'organization'::authz.resource_kind AND (resource.namespace_id, resource.id) IN (SELECT * FROM authz.granted_resources(min_role, true))
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (resource.organization_namespace_id, resource.organization_id, resource.kind)
        IN (SELECT * FROM authz.capped_kinds(min_role)))
$$;

CREATE FUNCTION authz.founded_organizations() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  WITH caller AS MATERIALIZED (
    SELECT authz.caller_id() AS id
  )
  SELECT organization.namespace_id, organization.id FROM public.organizations organization
  WHERE (SELECT id FROM caller) IS NOT NULL
    AND organization.created_by_id = (SELECT id FROM caller) AND organization.founded_at IS NULL
    AND (SELECT authz.acting_installation_id()) IS NULL
    AND NOT ((organization.namespace_id, organization.id) IN (SELECT * FROM authz.blocking_organizations()))
$$;

CREATE FUNCTION authz.pending_invitations()
RETURNS TABLE (organization_namespace_id UUID, organization_id UUID, namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT invitation.organization_namespace_id, invitation.organization_id, invitation.namespace_id, invitation.id
  FROM public.invitations invitation
  WHERE invitation.email = (SELECT authz.verified_email()) AND invitation.accepted_by_id IS NULL
    AND invitation.expires_at > now()
    AND ((SELECT authz.acting_installation_id()) IS NULL
      OR (invitation.organization_namespace_id, invitation.organization_id, 'organization'::authz.resource_kind)
        IN (SELECT * FROM authz.capped_kinds('reader')))
    AND NOT ((invitation.organization_namespace_id, invitation.organization_id)
      IN (SELECT * FROM authz.blocking_organizations()))
$$;

-- An installation never acts with its user's platform authority.
CREATE FUNCTION authz.is_platform_operator() RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.platform_operators operator
    WHERE operator.id = (SELECT authz.caller_id()) AND (SELECT authz.acting_installation_id()) IS NULL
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
ALTER FUNCTION authz.caller_namespace() OWNER TO authz_owner;
ALTER FUNCTION authz.original_actor_id() OWNER TO authz_owner;
ALTER FUNCTION authz.link_ids() OWNER TO authz_owner;
ALTER FUNCTION authz.verified_email() OWNER TO authz_owner;
ALTER FUNCTION authz.max_tree_depth() OWNER TO authz_owner;
ALTER FUNCTION authz.caller_grantees() OWNER TO authz_owner;
ALTER FUNCTION authz.capped_kinds(authz.role) OWNER TO authz_owner;
ALTER FUNCTION authz.granted_resources(authz.role, BOOLEAN) OWNER TO authz_owner;
ALTER FUNCTION authz.containers_with(authz.role, BOOLEAN) OWNER TO authz_owner;
ALTER FUNCTION authz.reached_with(authz.role, BOOLEAN) OWNER TO authz_owner;
ALTER FUNCTION authz.resources_with(authz.role) OWNER TO authz_owner;
ALTER FUNCTION authz.writer_sharable_resources() OWNER TO authz_owner;
ALTER FUNCTION authz.sharable_grants() OWNER TO authz_owner;
ALTER FUNCTION authz.sharable_resources() OWNER TO authz_owner;
ALTER FUNCTION authz.member_organizations() OWNER TO authz_owner;
ALTER FUNCTION authz.co_member_users() OWNER TO authz_owner;
ALTER FUNCTION authz.administered_teams() OWNER TO authz_owner;
ALTER FUNCTION authz.team_admin_organizations() OWNER TO authz_owner;
ALTER FUNCTION authz.organizations_reaching(authz.role) OWNER TO authz_owner;
ALTER FUNCTION authz.organizations_with(authz.role) OWNER TO authz_owner;
ALTER FUNCTION authz.founded_organizations() OWNER TO authz_owner;
ALTER FUNCTION authz.pending_invitations() OWNER TO authz_owner;
ALTER FUNCTION authz.blocking_organizations() OWNER TO authz_owner;
ALTER FUNCTION authz.is_platform_operator() OWNER TO authz_owner;
ALTER FUNCTION authz.refuse_repeatable_read() OWNER TO authz_owner;
ALTER FUNCTION authz.residual_read_containers(authz.role) OWNER TO authz_owner;
ALTER FUNCTION authz.residual_read_reached(authz.role) OWNER TO authz_owner;
ALTER FUNCTION authz.residual_read_resources(authz.role) OWNER TO authz_owner;
ALTER FUNCTION authz.organization_resources_with(authz.resource_kind, authz.role) OWNER TO authz_owner;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA authz FROM PUBLIC, app;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA authz TO app;
GRANT EXECUTE ON FUNCTION authz.caller_id() TO identity_writer;
-- The walk returns resources before the installation's kind cap applies, so only definer helpers call it.
REVOKE EXECUTE ON FUNCTION authz.containers_with(authz.role, BOOLEAN), authz.reached_with(authz.role, BOOLEAN) FROM app;
REVOKE EXECUTE ON FUNCTION authz.residual_read_containers(authz.role), authz.residual_read_reached(authz.role) FROM app;
REVOKE EXECUTE ON FUNCTION authz.writer_sharable_resources() FROM app;
GRANT EXECUTE ON FUNCTION authz.refuse_repeatable_read() TO PUBLIC;
