GRANT UPDATE (id) ON users TO authz_owner;

-- Nonnegative elapsed-time intervals without calendar components for certificate acceptance skew.
CREATE DOMAIN authz.clock_duration AS INTERVAL
  CHECK (VALUE >= INTERVAL '0' AND date_trunc('month', VALUE) = INTERVAL '0' AND date_trunc('day', VALUE) = INTERVAL '0');

-- Validates scope syntax and requires read access for each update and delete permission during device
-- enrolment and renewal.
CREATE FUNCTION authz_private.check_device_scope(device_scope TEXT) RETURNS VOID
LANGUAGE plpgsql IMMUTABLE SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF device_scope IS NULL OR (device_scope NOT IN ('', '*') AND
    (device_scope !~ '^[a-z_][a-z0-9_]*:(read|insert|update|delete)(,[a-z_][a-z0-9_]*:(read|insert|update|delete))*$')) THEN
    RAISE EXCEPTION 'invalid device scope' USING ERRCODE = 'check_violation';
  END IF;
  IF EXISTS (SELECT 1 FROM unnest(string_to_array(device_scope, ',')) AS entries(entry)
    WHERE split_part(entry, ':', 2) IN ('update', 'delete')
      AND (NOT ((split_part(entry, ':', 1) || ':read') = ANY(string_to_array(device_scope, ','))))) THEN
    RAISE EXCEPTION 'update and delete entries require a read entry on the same table' USING ERRCODE = 'check_violation';
  END IF;
END
$$;

-- Replaces a device's explicit permissions and unrestricted flag during enrolment and renewal.
CREATE FUNCTION authz_private.replace_device_scope(target_key BYTEA, device_scope TEXT) RETURNS VOID
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  DELETE FROM public.device_enrolment_scopes WHERE enrolment_id=target_key;
  UPDATE public.device_enrolments SET unrestricted=(device_scope='*') WHERE id=target_key;
  IF device_scope NOT IN ('', '*') THEN
    INSERT INTO public.device_enrolment_scopes(enrolment_id,table_name,verb)
      SELECT target_key,split_part(entry,':',1),split_part(entry,':',2)::authz.list_verb
      FROM unnest(string_to_array(device_scope,',')) AS entries(entry);
  END IF;
END
$$;

-- Enrols a public key through a live user session for `enrolment_service`, returning whether it was
-- inserted.
CREATE FUNCTION authz.enrol_device(target_user UUID, target_session UUID, key_bytes BYTEA, level authz.device_attestation, device_scope TEXT) RETURNS BOOLEAN
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  existing public.device_enrolments%ROWTYPE;
  target_key BYTEA := sha256(key_bytes);
BEGIN
  PERFORM authz.refuse_repeatable_read();
  PERFORM authz_private.check_device_scope(device_scope);
  PERFORM person.id FROM public.users person WHERE person.id = target_user FOR UPDATE;
  PERFORM session.id FROM public.login_sessions session WHERE session.id = target_session
    AND session.user_id = target_user AND session.revoked_at IS NULL
    AND session.idle_deadline > now() AND session.absolute_deadline > now() FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'session is unavailable' USING ERRCODE = 'check_violation';
  END IF;
  INSERT INTO public.device_enrolments(id,user_id,session_id,public_key,attestation)
    VALUES (target_key,target_user,target_session,key_bytes,level) ON CONFLICT (id) DO NOTHING;
  IF FOUND THEN
    PERFORM authz_private.replace_device_scope(target_key,device_scope);
    RETURN true;
  END IF;
  SELECT enrolment.* INTO existing FROM public.device_enrolments enrolment WHERE enrolment.id = target_key FOR UPDATE;
  IF existing.user_id IS DISTINCT FROM target_user OR existing.revoked_at IS NOT NULL THEN
    RAISE EXCEPTION 'device is unavailable' USING ERRCODE = 'check_violation';
  END IF;
  RETURN false;
END
$$;

-- Renews an unrevoked device's session, last-seen time and scope for `enrolment_service`.
CREATE FUNCTION authz.renew_device(target_key BYTEA, target_user UUID, target_session UUID, device_scope TEXT) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz.refuse_repeatable_read();
  PERFORM authz_private.check_device_scope(device_scope);
  PERFORM person.id FROM public.users person WHERE person.id = target_user FOR UPDATE;
  PERFORM session.id FROM public.login_sessions session WHERE session.id = target_session
    AND session.user_id = target_user AND session.revoked_at IS NULL
    AND session.idle_deadline > now() AND session.absolute_deadline > now() FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'session is unavailable' USING ERRCODE = 'check_violation';
  END IF;
  UPDATE public.device_enrolments SET session_id=target_session,last_seen=now()
    WHERE id=target_key AND user_id=target_user AND revoked_at IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'device is unavailable' USING ERRCODE = 'check_violation';
  END IF;
  PERFORM authz_private.replace_device_scope(target_key,device_scope);
END
$$;

-- Records an unexpired certificate for an unrevoked device at the request of `enrolment_service`.
CREATE FUNCTION authz.issue_device_certificate(certificate_serial BYTEA, target_key BYTEA, certificate_issuer BYTEA, expires TIMESTAMPTZ) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  target_user UUID;
BEGIN
  PERFORM authz.refuse_repeatable_read();
  SELECT enrolment.user_id INTO target_user FROM public.device_enrolments enrolment WHERE enrolment.id=target_key;
  PERFORM person.id FROM public.users person WHERE person.id=target_user FOR UPDATE;
  PERFORM enrolment.id FROM public.device_enrolments enrolment WHERE enrolment.id=target_key AND enrolment.revoked_at IS NULL FOR UPDATE;
  IF NOT FOUND OR expires IS NULL OR expires <= now() THEN
    RAISE EXCEPTION 'device or certificate is unavailable' USING ERRCODE = 'check_violation';
  END IF;
  INSERT INTO public.device_certificates(id,enrolment_id,issuer,expires_at) VALUES (certificate_serial,target_key,certificate_issuer,expires);
END
$$;

-- Revokes a device, retains its certificate revocations and ends its login session for `enrolment_service`, answering
-- whether the device was newly revoked and the session this call newly ended, or `NULL` when it ended none.
CREATE FUNCTION authz.revoke_device(target_key BYTEA, OUT device_revoked BOOLEAN, OUT ended_session UUID) RETURNS RECORD
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  target_user UUID;
  enrolment public.device_enrolments%ROWTYPE;
BEGIN
  PERFORM authz.refuse_repeatable_read();
  device_revoked := false;
  SELECT stored.user_id INTO target_user FROM public.device_enrolments stored WHERE stored.id=target_key;
  PERFORM person.id FROM public.users person WHERE person.id=target_user FOR UPDATE;
  SELECT stored.* INTO enrolment FROM public.device_enrolments stored WHERE stored.id=target_key FOR UPDATE;
  IF NOT FOUND THEN RETURN; END IF;
  device_revoked := enrolment.revoked_at IS NULL;
  UPDATE public.device_enrolments SET revoked_at=coalesce(revoked_at,now()) WHERE id=target_key;
  INSERT INTO public.revoked_device_certificates(issuer,serial,revoked_at,expires_at)
    SELECT certificate.issuer,certificate.id,coalesce(enrolment.revoked_at,now()),certificate.expires_at
    FROM public.device_certificates certificate WHERE certificate.enrolment_id=target_key
    ON CONFLICT (issuer,serial) DO NOTHING;
  IF authz.revoke_login_session(enrolment.session_id,'session_revoked'::authz.session_end) THEN
    ended_session := enrolment.session_id;
  END IF;
END
$$;

-- Allocates the next per-issuer certificate number for `enrolment_service`.
CREATE FUNCTION authz.next_device_certificate_number(target_issuer BYTEA) RETURNS BIGINT
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  INSERT INTO public.device_certificate_numbers(id,last_number) VALUES (target_issuer,1)
    ON CONFLICT (id) DO UPDATE SET last_number=public.device_certificate_numbers.last_number+1
    RETURNING last_number
$$;

-- Returns an issuer's retained certificate revocations within acceptance skew to `enrolment_service`.
CREATE FUNCTION authz.revoked_device_certificates(target_issuer BYTEA, acceptance_skew authz.clock_duration)
RETURNS SETOF public.revoked_device_certificates
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  RETURN QUERY SELECT certificate.* FROM public.revoked_device_certificates certificate
    WHERE certificate.issuer=target_issuer AND certificate.expires_at > now()-acceptance_skew;
END
$$;

-- Deletes certificate revocations past expiration and acceptance skew for `enrolment_service`.
CREATE FUNCTION authz.purge_revoked_device_certificates(acceptance_skew authz.clock_duration) RETURNS BIGINT
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  removed BIGINT;
BEGIN
  DELETE FROM public.revoked_device_certificates WHERE expires_at <= now()-acceptance_skew;
  GET DIAGNOSTICS removed = ROW_COUNT;
  RETURN removed;
END
$$;

-- Lists all device enrolments belonging to a user for `enrolment_service`.
CREATE FUNCTION authz.devices_for_user(target_user UUID) RETURNS SETOF public.device_enrolments
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT enrolment.* FROM public.device_enrolments enrolment WHERE enrolment.user_id=target_user
$$;

-- Returns the enrolment matching a public key digest to `enrolment_service`.
CREATE FUNCTION authz.device_enrolment(target_key BYTEA) RETURNS SETOF public.device_enrolments
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT enrolment.* FROM public.device_enrolments enrolment WHERE enrolment.id=target_key
$$;

-- Returns a device's explicit table and verb permissions to `enrolment_service`.
CREATE FUNCTION authz.device_enrolment_scopes(target_key BYTEA) RETURNS SETOF public.device_enrolment_scopes
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT scope.* FROM public.device_enrolment_scopes scope WHERE scope.enrolment_id=target_key
$$;

-- Lists certificates issued for a device's public key digest for `enrolment_service`.
CREATE FUNCTION authz.device_certificates_for_key(target_key BYTEA) RETURNS SETOF public.device_certificates
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT certificate.* FROM public.device_certificates certificate WHERE certificate.enrolment_id=target_key
$$;

-- Retains certificate revocations before the device deletion trigger allows cascading removal.
CREATE FUNCTION authz_private.retain_deleted_device_certificates() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  INSERT INTO public.revoked_device_certificates(issuer,serial,revoked_at,expires_at)
    SELECT certificate.issuer,certificate.id,coalesce(OLD.revoked_at,now()),certificate.expires_at
    FROM public.device_certificates certificate WHERE certificate.enrolment_id=OLD.id
    ON CONFLICT (issuer,serial) DO NOTHING;
  RETURN OLD;
END
$$;
-- Deleting a device enrolment retains its certificates as revoked before they are cascade-deleted.
CREATE TRIGGER device_enrolments_retain_certificates BEFORE DELETE ON device_enrolments
  FOR EACH ROW EXECUTE FUNCTION authz_private.retain_deleted_device_certificates();

ALTER FUNCTION authz_private.check_device_scope(TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz_private.replace_device_scope(BYTEA,TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz.enrol_device(UUID,UUID,BYTEA,authz.device_attestation,TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz.renew_device(BYTEA,UUID,UUID,TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz.issue_device_certificate(BYTEA,BYTEA,BYTEA,TIMESTAMPTZ) OWNER TO authz_owner;
ALTER FUNCTION authz.revoke_device(BYTEA) OWNER TO authz_owner;
ALTER FUNCTION authz.next_device_certificate_number(BYTEA) OWNER TO authz_owner;
ALTER FUNCTION authz.revoked_device_certificates(BYTEA,authz.clock_duration) OWNER TO authz_owner;
ALTER FUNCTION authz.purge_revoked_device_certificates(authz.clock_duration) OWNER TO authz_owner;
ALTER FUNCTION authz.devices_for_user(UUID) OWNER TO authz_owner;
ALTER FUNCTION authz.device_enrolment(BYTEA) OWNER TO authz_owner;
ALTER FUNCTION authz.device_enrolment_scopes(BYTEA) OWNER TO authz_owner;
ALTER FUNCTION authz.device_certificates_for_key(BYTEA) OWNER TO authz_owner;
ALTER FUNCTION authz_private.retain_deleted_device_certificates() OWNER TO authz_owner;
REVOKE ALL ON FUNCTION authz_private.check_device_scope(TEXT), authz_private.replace_device_scope(BYTEA,TEXT),
  authz.enrol_device(UUID,UUID,BYTEA,authz.device_attestation,TEXT), authz.renew_device(BYTEA,UUID,UUID,TEXT),
  authz.issue_device_certificate(BYTEA,BYTEA,BYTEA,TIMESTAMPTZ), authz.revoke_device(BYTEA),
  authz.next_device_certificate_number(BYTEA), authz.revoked_device_certificates(BYTEA,authz.clock_duration),
  authz.purge_revoked_device_certificates(authz.clock_duration), authz.devices_for_user(UUID), authz.device_enrolment(BYTEA),
  authz.device_certificates_for_key(BYTEA), authz.device_enrolment_scopes(BYTEA), authz_private.retain_deleted_device_certificates()
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service;
GRANT EXECUTE ON FUNCTION authz.enrol_device(UUID,UUID,BYTEA,authz.device_attestation,TEXT), authz.renew_device(BYTEA,UUID,UUID,TEXT),
  authz.issue_device_certificate(BYTEA,BYTEA,BYTEA,TIMESTAMPTZ), authz.revoke_device(BYTEA),
  authz.next_device_certificate_number(BYTEA), authz.revoked_device_certificates(BYTEA,authz.clock_duration),
  authz.purge_revoked_device_certificates(authz.clock_duration), authz.devices_for_user(UUID), authz.device_enrolment(BYTEA),
  authz.device_certificates_for_key(BYTEA), authz.device_enrolment_scopes(BYTEA) TO enrolment_service;
