GRANT SELECT, DELETE, UPDATE (id) ON app_registration_codes TO authz_owner;
GRANT SELECT, UPDATE (public_key) ON apps TO authz_owner;
GRANT SELECT, INSERT ON app_list_versions, app_list_entries TO authz_owner;

-- Validates and stores a versioned app list during registration or publication.
CREATE FUNCTION authz_private.insert_app_list(target_namespace UUID, target_app UUID, target_version BIGINT, entries JSONB) RETURNS VOID
LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF entries IS NULL OR jsonb_typeof(entries) <> 'array' THEN
    RAISE EXCEPTION 'list entries must be an array' USING ERRCODE = 'check_violation';
  END IF;
  IF EXISTS (
    SELECT 1 FROM jsonb_to_recordset(entries) AS entry(table_name TEXT, verb authz.list_verb, optional BOOLEAN)
    WHERE entry.verb <> 'read'::authz.list_verb AND NOT EXISTS (
      SELECT 1 FROM jsonb_to_recordset(entries) AS readable(table_name TEXT, verb authz.list_verb, optional BOOLEAN)
      WHERE readable.table_name = entry.table_name AND readable.verb = 'read'::authz.list_verb
    )
  ) THEN
    RAISE EXCEPTION 'write entries require a read entry on the same table' USING ERRCODE = 'check_violation';
  END IF;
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

-- Lets the app registrar consume a valid code to register a public key and initial list.
CREATE FUNCTION authz.redeem_registration_code(code_namespace UUID, code_id UUID, secret BYTEA, public_key BYTEA, entries JSONB) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  registration public.app_registration_codes%ROWTYPE;
  verifier BYTEA := sha256(secret);
  difference INTEGER := 0;
BEGIN
  PERFORM authz.refuse_repeatable_read();
  SELECT code.* INTO registration FROM public.app_registration_codes code
    WHERE code.namespace_id = code_namespace AND code.id = code_id FOR UPDATE;
  IF NOT FOUND OR secret IS NULL THEN
    RAISE EXCEPTION 'invalid registration code' USING ERRCODE = 'invalid_authorization_specification';
  END IF;
  FOR byte_index IN 0..31 LOOP
    difference := difference | (get_byte(registration.code_hash, byte_index) # get_byte(verifier, byte_index));
  END LOOP;
  IF difference <> 0 OR registration.expires_at <= clock_timestamp() THEN
    RAISE EXCEPTION 'invalid registration code' USING ERRCODE = 'invalid_authorization_specification';
  END IF;
  IF public_key IS NULL OR octet_length(public_key) <> 32 THEN
    RAISE EXCEPTION 'public key must contain 32 bytes' USING ERRCODE = 'check_violation';
  END IF;
  UPDATE public.apps application SET public_key = redeem_registration_code.public_key
    WHERE application.namespace_id = registration.app_namespace_id AND application.id = registration.app_id
      AND application.public_key IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'app is already registered' USING ERRCODE = 'check_violation';
  END IF;
  PERFORM authz_private.insert_app_list(registration.app_namespace_id, registration.app_id, 1, entries);
  DELETE FROM public.app_registration_codes code WHERE code.namespace_id = code_namespace AND code.id = code_id;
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
  PERFORM authz_private.insert_app_list(app_namespace, app_id, version, entries);
END
$$;
ALTER FUNCTION authz.redeem_registration_code(UUID, UUID, BYTEA, BYTEA, JSONB) OWNER TO authz_owner;
ALTER FUNCTION authz.publish_list_version(UUID, UUID, BIGINT, JSONB) OWNER TO authz_owner;
REVOKE EXECUTE ON FUNCTION authz.redeem_registration_code(UUID, UUID, BYTEA, BYTEA, JSONB),
  authz.publish_list_version(UUID, UUID, BIGINT, JSONB)
  FROM PUBLIC, anon, authenticated, bot_installation, bot, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
GRANT EXECUTE ON FUNCTION authz.redeem_registration_code(UUID, UUID, BYTEA, BYTEA, JSONB),
  authz.publish_list_version(UUID, UUID, BIGINT, JSONB) TO app_registrar;
