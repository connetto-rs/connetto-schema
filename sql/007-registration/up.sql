GRANT SELECT, DELETE, UPDATE (id) ON app_registration_codes TO authz_owner;
GRANT SELECT, UPDATE (public_key) ON apps TO authz_owner;
GRANT SELECT, INSERT ON app_list_versions, app_list_entries TO authz_owner;

-- Checks the shape and verbs of a presented app list during registration or publication.
CREATE FUNCTION authz_private.check_app_list(entries JSONB) RETURNS VOID
LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF entries IS NULL OR jsonb_typeof(entries) <> 'array' THEN
    RAISE EXCEPTION 'list entries must be an array' USING ERRCODE = 'check_violation';
  END IF;
  IF EXISTS (
    SELECT 1 FROM jsonb_to_recordset(entries) AS entry(table_name TEXT, verb authz.list_verb, optional BOOLEAN)
    WHERE entry.verb NOT IN ('read'::authz.list_verb, 'insert'::authz.list_verb) AND NOT EXISTS (
      SELECT 1 FROM jsonb_to_recordset(entries) AS readable(table_name TEXT, verb authz.list_verb, optional BOOLEAN)
      WHERE readable.table_name = entry.table_name AND readable.verb = 'read'::authz.list_verb
    )
  ) THEN
    RAISE EXCEPTION 'entries other than read and insert require a read entry on the same table' USING ERRCODE = 'check_violation';
  END IF;
END
$$;
ALTER FUNCTION authz_private.check_app_list(JSONB) OWNER TO authz_owner;
REVOKE EXECUTE ON FUNCTION authz_private.check_app_list(JSONB)
  FROM PUBLIC, anon, authenticated, bot_installation, bot, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;

-- Stores a checked app list as the given version during registration or publication.
CREATE FUNCTION authz_private.insert_app_list(target_namespace UUID, target_app UUID, target_version BIGINT, entries JSONB) RETURNS VOID
LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  INSERT INTO public.app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version)
    SELECT application.namespace_id, application.id, application.organization_namespace_id, application.organization_id, target_version
    FROM public.apps application WHERE application.namespace_id = target_namespace AND application.id = target_app;
  INSERT INTO public.app_list_entries (app_namespace_id, app_id, organization_namespace_id, organization_id, version, table_name, verb, optional)
    SELECT published.app_namespace_id, published.app_id, published.organization_namespace_id, published.organization_id,
      published.version, entry.table_name, entry.verb, entry.optional
    FROM public.app_list_versions published
    CROSS JOIN jsonb_to_recordset(entries) AS entry(table_name TEXT, verb authz.list_verb, optional BOOLEAN)
    WHERE published.app_namespace_id = target_namespace AND published.app_id = target_app AND published.version = target_version;
END
$$;
ALTER FUNCTION authz_private.insert_app_list(UUID, UUID, BIGINT, JSONB) OWNER TO authz_owner;
REVOKE EXECUTE ON FUNCTION authz_private.insert_app_list(UUID, UUID, BIGINT, JSONB)
  FROM PUBLIC, anon, authenticated, bot_installation, bot, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;

-- Reports whether a user may still issue registration codes for an organization, by the conditions that admit a new code.
-- The function clears the session's identity settings and acts as the user, and they return to their values when it ends.
CREATE FUNCTION authz_private.may_issue_codes(issuer UUID, target_namespace UUID, target_organization UUID) RETURNS BOOLEAN
LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog, pg_temp
SET app.user_id = '' SET app.installation_namespace_id = '' SET app.installation_id = '' SET app.link_ids = '' AS $$
BEGIN
  PERFORM set_config('app.user_id', issuer::TEXT, true);
  RETURN (target_namespace, target_organization) IN (SELECT * FROM authz_private.organizations_with('authenticated', 'admin'::authz.role))
    AND NOT EXISTS (
      SELECT 1 FROM public.platform_user_blocks block
      WHERE block.id = issuer AND (block.expires_at IS NULL OR block.expires_at > now())
    );
END
$$;
ALTER FUNCTION authz_private.may_issue_codes(UUID, UUID, UUID) OWNER TO authz_owner;
REVOKE EXECUTE ON FUNCTION authz_private.may_issue_codes(UUID, UUID, UUID)
  FROM PUBLIC, anon, authenticated, bot_installation, bot, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;

-- What redeeming a registration code did to the app's public key.
CREATE TYPE authz.key_registration AS ENUM ('registered', 'rotated', 'unchanged');

-- Lets the app registrar consume the code a secret names, storing the presented public key and publishing the presented
-- list when it differs from the app's latest one. Answers the app, what happened to its key, and the version published
-- or NULL. An unknown or expired code, a blocked app and an issuer who may no longer issue codes are refused alike.
CREATE FUNCTION authz.redeem_registration_code(secret BYTEA, public_key BYTEA, entries JSONB)
RETURNS TABLE (app_namespace_id UUID, app_id UUID, key_registration authz.key_registration, published_version BIGINT)
LANGUAGE plpgsql SECURITY DEFINER ROWS 1 SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  registration public.app_registration_codes%ROWTYPE;
  stored_key BYTEA;
  latest_version BIGINT;
BEGIN
  PERFORM authz.refuse_repeatable_read();
  SELECT code.* INTO registration FROM public.app_registration_codes code
    WHERE code.code_hash = sha256(secret) FOR UPDATE;
  IF NOT FOUND OR clock_timestamp() > registration.expires_at + interval '5 minutes'
    OR EXISTS (
      SELECT 1 FROM public.app_blocks block
      WHERE block.app_namespace_id = registration.app_namespace_id AND block.app_id = registration.app_id
        AND (block.expires_at IS NULL OR block.expires_at > now())
    )
    OR NOT authz_private.may_issue_codes(registration.created_by_id,
      registration.organization_namespace_id, registration.organization_id) THEN
    RAISE EXCEPTION 'invalid registration code' USING ERRCODE = 'invalid_authorization_specification';
  END IF;
  IF public_key IS NULL OR octet_length(public_key) <> 32 THEN
    RAISE EXCEPTION 'public key must contain 32 bytes' USING ERRCODE = 'check_violation';
  END IF;
  PERFORM authz_private.check_app_list(entries);

  app_namespace_id := registration.app_namespace_id;
  app_id := registration.app_id;
  SELECT application.public_key INTO stored_key FROM public.apps application
    WHERE application.namespace_id = registration.app_namespace_id AND application.id = registration.app_id FOR UPDATE;
  key_registration := CASE WHEN stored_key IS NULL THEN 'registered'::authz.key_registration
    WHEN stored_key = redeem_registration_code.public_key THEN 'unchanged'::authz.key_registration
    ELSE 'rotated'::authz.key_registration END;
  IF key_registration <> 'unchanged'::authz.key_registration THEN
    UPDATE public.apps application SET public_key = redeem_registration_code.public_key
      WHERE application.namespace_id = registration.app_namespace_id AND application.id = registration.app_id;
  END IF;

  SELECT max(published.version) INTO latest_version FROM public.app_list_versions published
    WHERE published.app_namespace_id = registration.app_namespace_id AND published.app_id = registration.app_id;
  IF latest_version IS NULL OR EXISTS (
    WITH presented AS (
      SELECT entry.table_name, entry.verb, entry.optional
      FROM jsonb_to_recordset(entries) AS entry(table_name TEXT, verb authz.list_verb, optional BOOLEAN)
    ), latest AS (
      SELECT entry.table_name, entry.verb, entry.optional FROM public.app_list_entries entry
      WHERE entry.app_namespace_id = registration.app_namespace_id AND entry.app_id = registration.app_id
        AND entry.version = latest_version
    )
    (SELECT * FROM presented EXCEPT SELECT * FROM latest)
    UNION ALL
    (SELECT * FROM latest EXCEPT SELECT * FROM presented)
  ) THEN
    published_version := coalesce(latest_version, 0) + 1;
    PERFORM authz_private.insert_app_list(registration.app_namespace_id, registration.app_id, published_version, entries);
  END IF;
  DELETE FROM public.app_registration_codes code
    WHERE code.namespace_id = registration.namespace_id AND code.id = registration.id;
  RETURN NEXT;
END
$$;

-- Lets the app registrar publish an increasing list version for the identified registered app.
CREATE FUNCTION authz.publish_list_version(app_namespace UUID, app_id UUID, version BIGINT, entries JSONB) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz.refuse_repeatable_read();
  IF app_namespace IS DISTINCT FROM authz.acting_app_namespace_id()
    OR app_id IS DISTINCT FROM authz.acting_app_id() THEN
    RAISE EXCEPTION 'registered app identity required' USING ERRCODE = 'invalid_authorization_specification';
  END IF;
  PERFORM application.id FROM public.apps application
    WHERE application.namespace_id = app_namespace AND application.id = publish_list_version.app_id
      AND application.public_key IS NOT NULL FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'registered app identity required' USING ERRCODE = 'invalid_authorization_specification';
  END IF;
  IF version IS NULL OR version <= coalesce((SELECT max(published.version) FROM public.app_list_versions published
    WHERE published.app_namespace_id = app_namespace AND published.app_id = publish_list_version.app_id), 0) THEN
    RAISE EXCEPTION 'list version must increase' USING ERRCODE = 'check_violation';
  END IF;
  PERFORM authz_private.check_app_list(entries);
  PERFORM authz_private.insert_app_list(app_namespace, app_id, version, entries);
END
$$;
ALTER FUNCTION authz.redeem_registration_code(BYTEA, BYTEA, JSONB) OWNER TO authz_owner;
ALTER FUNCTION authz.publish_list_version(UUID, UUID, BIGINT, JSONB) OWNER TO authz_owner;
REVOKE EXECUTE ON FUNCTION authz.redeem_registration_code(BYTEA, BYTEA, JSONB),
  authz.publish_list_version(UUID, UUID, BIGINT, JSONB)
  FROM PUBLIC, anon, authenticated, bot_installation, bot, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
GRANT EXECUTE ON FUNCTION authz.redeem_registration_code(BYTEA, BYTEA, JSONB),
  authz.publish_list_version(UUID, UUID, BIGINT, JSONB) TO app_registrar;
