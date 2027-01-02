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
