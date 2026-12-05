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
