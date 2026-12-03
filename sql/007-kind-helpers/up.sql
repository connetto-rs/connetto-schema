CREATE FUNCTION authz.blocking_organizations() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.blocking_organizations(authz.caller_kind())
$$;
ALTER FUNCTION authz.blocking_organizations() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.blocking_organizations() TO authenticated, anon, bot_installation, delegated;

CREATE FUNCTION authz.caller_namespace() RETURNS SETOF UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.caller_namespace(authz.caller_kind())
$$;
ALTER FUNCTION authz.caller_namespace() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.caller_namespace() TO authenticated, anon, bot_installation, delegated;

CREATE FUNCTION authz.capped_kinds(min_role authz.role) RETURNS TABLE (organization_namespace_id UUID, organization_id UUID, kind authz.resource_kind)
LANGUAGE sql STABLE STRICT SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.capped_kinds(authz.caller_kind(), min_role)
$$;
ALTER FUNCTION authz.capped_kinds(authz.role) OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.capped_kinds(authz.role) TO authenticated, anon, bot_installation, delegated;

CREATE FUNCTION authz.member_organizations() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.member_organizations(authz.caller_kind())
$$;
ALTER FUNCTION authz.member_organizations() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.member_organizations() TO authenticated, anon, bot_installation, delegated;

CREATE FUNCTION authz.caller_grantees() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.caller_grantees(authz.caller_kind())
$$;
ALTER FUNCTION authz.caller_grantees() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.caller_grantees() TO authenticated, anon, bot_installation, delegated;

CREATE FUNCTION authz.granted_resources(min_role authz.role, audiences BOOLEAN) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.granted_resources(authz.caller_kind(), min_role, audiences)
$$;
ALTER FUNCTION authz.granted_resources(authz.role, BOOLEAN) OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.granted_resources(authz.role, BOOLEAN) TO authenticated, anon, bot_installation, delegated;

CREATE FUNCTION authz.residual_read_resources(min_role authz.role, audiences BOOLEAN) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.residual_read_resources(authz.caller_kind(), min_role, audiences)
$$;
ALTER FUNCTION authz.residual_read_resources(authz.role, BOOLEAN) OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.residual_read_resources(authz.role, BOOLEAN) TO authenticated, anon, bot_installation, delegated;

CREATE FUNCTION authz.organization_resources_with(resource_kind authz.resource_kind, min_role authz.role) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.organization_resources_with(authz.caller_kind(), resource_kind, min_role)
$$;
ALTER FUNCTION authz.organization_resources_with(authz.resource_kind, authz.role) OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.organization_resources_with(authz.resource_kind, authz.role) TO authenticated, anon, bot_installation, delegated;

CREATE FUNCTION authz.resources_with(min_role authz.role) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.resources_with(authz.caller_kind(), min_role)
$$;
ALTER FUNCTION authz.resources_with(authz.role) OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.resources_with(authz.role) TO authenticated, anon, bot_installation, delegated;

CREATE FUNCTION authz.sharable_grants() RETURNS TABLE (resource_namespace_id UUID, resource_id UUID, role authz.role)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.sharable_grants(authz.caller_kind())
$$;
ALTER FUNCTION authz.sharable_grants() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.sharable_grants() TO authenticated, anon, bot_installation, delegated;

CREATE FUNCTION authz.sharable_resources() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.sharable_resources(authz.caller_kind())
$$;
ALTER FUNCTION authz.sharable_resources() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.sharable_resources() TO authenticated, anon, bot_installation, delegated;

CREATE FUNCTION authz.co_member_users() RETURNS SETOF UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.co_member_users(authz.caller_kind())
$$;
ALTER FUNCTION authz.co_member_users() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.co_member_users() TO authenticated, anon, bot_installation, delegated;

CREATE FUNCTION authz.administered_teams() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.administered_teams(authz.caller_kind())
$$;
ALTER FUNCTION authz.administered_teams() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.administered_teams() TO authenticated, anon, bot_installation, delegated;

CREATE FUNCTION authz.team_admin_organizations() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.team_admin_organizations(authz.caller_kind())
$$;
ALTER FUNCTION authz.team_admin_organizations() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.team_admin_organizations() TO authenticated, anon, bot_installation, delegated;

CREATE FUNCTION authz.organizations_reaching(min_role authz.role) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.organizations_reaching(authz.caller_kind(), min_role)
$$;
ALTER FUNCTION authz.organizations_reaching(authz.role) OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.organizations_reaching(authz.role) TO authenticated, anon, bot_installation, delegated;

CREATE FUNCTION authz.organizations_with(min_role authz.role) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE STRICT SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.organizations_with(authz.caller_kind(), min_role)
$$;
ALTER FUNCTION authz.organizations_with(authz.role) OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.organizations_with(authz.role) TO authenticated, anon, bot_installation, delegated;

CREATE FUNCTION authz.founded_organizations() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.founded_organizations(authz.caller_kind())
$$;
ALTER FUNCTION authz.founded_organizations() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.founded_organizations() TO authenticated, anon, bot_installation, delegated;

CREATE FUNCTION authz.pending_invitations() RETURNS TABLE (organization_namespace_id UUID, organization_id UUID, namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER ROWS 10 SET search_path = pg_catalog, pg_temp AS $$
  SELECT * FROM authz_private.pending_invitations(authz.caller_kind())
$$;
ALTER FUNCTION authz.pending_invitations() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.pending_invitations() TO authenticated;

CREATE FUNCTION authz.is_platform_operator() RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT authz_private.is_platform_operator(authz.caller_kind())
$$;
ALTER FUNCTION authz.is_platform_operator() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.is_platform_operator() TO authenticated;

CREATE FUNCTION authz.user_id() RETURNS UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT authz_private.user_id(authz.caller_kind())
$$;
ALTER FUNCTION authz.user_id() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.user_id() TO anon, authenticated, bot_installation, delegated;

GRANT EXECUTE ON FUNCTION authz.caller_id(), authz.acting_installation_id(), authz.acting_installation_namespace_id(), authz.link_ids(), authz.verified_email(), authz.max_tree_depth() TO authenticated;
GRANT EXECUTE ON FUNCTION authz.caller_id(), authz.acting_installation_id(), authz.acting_installation_namespace_id(), authz.max_tree_depth() TO bot_installation, delegated;
GRANT EXECUTE ON FUNCTION authz.acting_installation_id(), authz.acting_installation_namespace_id(), authz.link_ids(), authz.max_tree_depth() TO anon;
