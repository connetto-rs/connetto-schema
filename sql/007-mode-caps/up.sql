CREATE FUNCTION authz.list_allows(table_name TEXT, verb authz.list_verb) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT authz_private.list_allows(authz.caller_kind(), table_name, verb)
$$;
ALTER FUNCTION authz.list_allows(TEXT, authz.list_verb) OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.list_allows(TEXT, authz.list_verb) TO authenticated, anon, bot, bot_installation, delegated;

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
CREATE FUNCTION authz.move_scope(verb authz.list_verb) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT authz.list_allows('resource_moves', verb)
    AND CASE WHEN authz.caller_kind() IN ('bot_installation', 'delegated')
      THEN authz.app_unblocked() ELSE TRUE END
    AND CASE WHEN authz.caller_kind() = 'delegated'
      THEN authz.has_live_consent() ELSE TRUE END
$$;
ALTER FUNCTION authz.move_scope(authz.list_verb) OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.move_scope(authz.list_verb) TO authenticated, bot_installation, delegated;

CREATE FUNCTION authz.visible_installations() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT installation.namespace_id, installation.id FROM public.app_installations installation
  WHERE ((installation.organization_namespace_id, installation.organization_id) IN (SELECT * FROM authz.organizations_with('admin'))
    OR (authz.caller_kind() = 'authenticated'
      AND (installation.organization_namespace_id, installation.organization_id) IN (SELECT * FROM authz.member_organizations()))
    OR (installation.namespace_id = (SELECT authz.acting_installation_namespace_id())
      AND installation.id = (SELECT authz.acting_installation_id())))
    AND NOT ((installation.organization_namespace_id, installation.organization_id) IN (SELECT * FROM authz.blocking_organizations()))
$$;
ALTER FUNCTION authz.visible_installations() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.visible_installations() TO authenticated, bot_installation, delegated;

GRANT SELECT ON apps TO authz_owner;
CREATE FUNCTION authz.visible_apps() RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT app.namespace_id, app.id FROM public.apps app
  WHERE authz.caller_kind() IN ('authenticated', 'anon')
    AND (app.listed
      OR (app.organization_namespace_id, app.organization_id) IN (SELECT * FROM authz.member_organizations())
      OR (app.namespace_id, app.id) IN (
        SELECT installation.app_namespace_id, installation.app_id FROM public.app_installations installation
        WHERE (installation.organization_namespace_id, installation.organization_id) IN (SELECT * FROM authz.member_organizations())))
    AND NOT ((app.organization_namespace_id, app.organization_id) IN (SELECT * FROM authz.blocking_organizations()))
$$;
ALTER FUNCTION authz.visible_apps() OWNER TO authz_owner;
GRANT EXECUTE ON FUNCTION authz.visible_apps() TO authenticated, anon;
