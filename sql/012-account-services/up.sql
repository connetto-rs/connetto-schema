-- The case a refresh met. `unknown` names no stored session, `replayed` presented a rotated-out hash and revoked the session.
CREATE TYPE authz.login_refresh AS ENUM ('rotated', 'unknown', 'revoked', 'lapsed', 'blocked', 'replayed');

-- The account operations that end a login session, recorded as the cause of its revocation.
CREATE DOMAIN authz.session_end AS authz.account_operation
  CHECK (VALUE IS NOT NULL AND VALUE IN ('logged_out'::authz.account_operation, 'session_revoked'::authz.account_operation,
    'token_replayed'::authz.account_operation, 'ended_by_owner'::authz.account_operation,
    'ended_all'::authz.account_operation, 'ended_others'::authz.account_operation,
    'ended_by_ban'::authz.account_operation));

-- Creates a login session for `account_service` after locking the user and rejecting active blocks.
CREATE FUNCTION authz.create_login_session(target_session UUID, target_user UUID, refresh_hash BYTEA, idle_until TIMESTAMPTZ, absolute_until TIMESTAMPTZ, login_provider TEXT, login_issuer TEXT, login_email TEXT) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz.refuse_repeatable_read();
  PERFORM person.id FROM public.users person WHERE person.id = target_user FOR UPDATE;
  IF NOT FOUND OR EXISTS (SELECT 1 FROM public.platform_user_blocks block WHERE block.id = target_user AND (block.expires_at IS NULL OR block.expires_at > now())) THEN
    RAISE EXCEPTION 'account is unavailable' USING ERRCODE = 'check_violation';
  END IF;
  INSERT INTO public.login_sessions(id,user_id,current_refresh_hash,idle_deadline,absolute_deadline,provider,issuer,verified_email)
    VALUES (target_session,target_user,refresh_hash,idle_until,absolute_until,login_provider,login_issuer,login_email);
END
$$;

-- Returns the requested login session, including its refresh hash, to `account_service`.
CREATE FUNCTION authz.login_session(target_session UUID) RETURNS SETOF public.login_sessions
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT session.* FROM public.login_sessions session WHERE session.id = target_session
$$;

-- Returns a user's unrevoked sessions with both deadlines ahead, oldest first, to `account_service`.
CREATE FUNCTION authz.login_sessions_of(target_user UUID) RETURNS SETOF public.login_sessions
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT session.* FROM public.login_sessions session
    WHERE session.user_id = target_user AND session.revoked_at IS NULL
      AND session.idle_deadline > now() AND session.absolute_deadline > now()
    ORDER BY session.created_at, session.id
$$;

-- Locks a session's user, and the session when it is live, until the transaction ends, so every revocation of the session
-- waits for that end, and answers `account_service` whether the session is unrevoked with both deadlines ahead.
CREATE FUNCTION authz.lock_login_session(target_session UUID) RETURNS BOOLEAN
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  target_user UUID;
BEGIN
  PERFORM authz.refuse_repeatable_read();
  SELECT stored.user_id INTO target_user FROM public.login_sessions stored WHERE stored.id = target_session;
  PERFORM person.id FROM public.users person WHERE person.id = target_user FOR UPDATE;
  PERFORM stored.id FROM public.login_sessions stored
    WHERE stored.id = target_session AND stored.revoked_at IS NULL
      AND stored.idle_deadline > now() AND stored.absolute_deadline > now() FOR UPDATE;
  RETURN FOUND;
END
$$;

-- Rotates a live session's refresh hash for `account_service`, revoking it on a hash mismatch, and answers the case it met.
CREATE FUNCTION authz.refresh_login_session(target_session UUID, expected_hash BYTEA, next_hash BYTEA, idle_until TIMESTAMPTZ) RETURNS authz.login_refresh
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  target_user UUID;
  session public.login_sessions%ROWTYPE;
BEGIN
  PERFORM authz.refuse_repeatable_read();
  SELECT stored.user_id INTO target_user FROM public.login_sessions stored WHERE stored.id = target_session;
  PERFORM person.id FROM public.users person WHERE person.id = target_user FOR UPDATE;
  SELECT stored.* INTO session FROM public.login_sessions stored WHERE stored.id = target_session FOR UPDATE;
  IF NOT FOUND THEN
    RETURN 'unknown'::authz.login_refresh;
  END IF;
  IF session.revoked_at IS NOT NULL THEN
    RETURN 'revoked'::authz.login_refresh;
  END IF;
  IF session.idle_deadline <= now() OR session.absolute_deadline <= now() THEN
    RETURN 'lapsed'::authz.login_refresh;
  END IF;
  IF EXISTS (SELECT 1 FROM public.platform_user_blocks block WHERE block.id = target_user AND (block.expires_at IS NULL OR block.expires_at > now())) THEN
    RETURN 'blocked'::authz.login_refresh;
  END IF;
  IF session.current_refresh_hash IS DISTINCT FROM expected_hash THEN
    UPDATE public.login_sessions SET revoked_at = now() WHERE id = target_session;
    INSERT INTO public.account_events(operation,session_id,user_id)
      VALUES ('token_replayed'::authz.account_operation,target_session,target_user);
    DELETE FROM public.login_provider_tokens WHERE id = target_session;
    RETURN 'replayed'::authz.login_refresh;
  END IF;
  UPDATE public.login_sessions SET current_refresh_hash = next_hash,
    idle_deadline = least(idle_until, absolute_deadline), refreshed_at = now() WHERE id = target_session;
  RETURN 'rotated'::authz.login_refresh;
END
$$;

-- Revokes one session, records the cause as its account event and deletes its provider tokens for `account_service` and
-- device revocation.
CREATE FUNCTION authz.revoke_login_session(target_session UUID, cause authz.session_end) RETURNS BOOLEAN
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  target_user UUID;
  changed BOOLEAN;
BEGIN
  PERFORM authz.refuse_repeatable_read();
  SELECT session.user_id INTO target_user FROM public.login_sessions session WHERE session.id = target_session;
  PERFORM person.id FROM public.users person WHERE person.id = target_user FOR UPDATE;
  UPDATE public.login_sessions SET revoked_at = now() WHERE id = target_session AND revoked_at IS NULL;
  changed := FOUND;
  IF changed THEN
    INSERT INTO public.account_events(operation,session_id,user_id) VALUES (cause,target_session,target_user);
  END IF;
  DELETE FROM public.login_provider_tokens WHERE id = target_session;
  RETURN changed;
END
$$;

-- Revokes a user's sessions except an optional exemption, records the cause as an account event of each, clears their
-- tokens and answers the revoked sessions for account service calls and platform block triggers.
CREATE FUNCTION authz.revoke_login_sessions(target_user UUID, cause authz.session_end, except_session UUID DEFAULT NULL) RETURNS SETOF UUID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz.refuse_repeatable_read();
  PERFORM person.id FROM public.users person WHERE person.id = target_user FOR UPDATE;
  RETURN QUERY WITH ended AS (
      UPDATE public.login_sessions SET revoked_at = now()
        WHERE user_id = target_user AND id IS DISTINCT FROM except_session AND revoked_at IS NULL
        RETURNING id
    )
    INSERT INTO public.account_events AS event (operation,session_id,user_id)
      SELECT cause,ended.id,target_user FROM ended
      RETURNING event.session_id;
  DELETE FROM public.login_provider_tokens token USING public.login_sessions session
    WHERE token.id = session.id AND session.user_id = target_user AND session.id IS DISTINCT FROM except_session;
END
$$;

-- Revokes every unrevoked session of every user, records a `session_revoked` account event of each, deletes every provider
-- token and answers each revoked session with its user, for `account_service` on a database whose restore revived rotated
-- refresh hashes.
CREATE FUNCTION authz.revoke_every_login_session() RETURNS TABLE(user_id UUID, session_id UUID)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz.refuse_repeatable_read();
  PERFORM person.id FROM public.users person
    WHERE EXISTS (SELECT 1 FROM public.login_sessions session WHERE session.user_id = person.id AND session.revoked_at IS NULL)
    ORDER BY person.id FOR UPDATE;
  RETURN QUERY WITH ended AS (
      UPDATE public.login_sessions session SET revoked_at = now() WHERE session.revoked_at IS NULL
        RETURNING session.id, session.user_id
    )
    INSERT INTO public.account_events AS event (operation,session_id,user_id)
      SELECT 'session_revoked'::authz.account_operation,ended.id,ended.user_id FROM ended
      RETURNING event.user_id, event.session_id;
  DELETE FROM public.login_provider_tokens;
END
$$;

-- Stores or replaces provider tokens for `account_service` only while the session is live.
CREATE FUNCTION authz.store_provider_tokens(target_session UUID, token_issuer TEXT, access_value TEXT, refresh_value TEXT, expires TIMESTAMPTZ) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz.refuse_repeatable_read();
  PERFORM session.id FROM public.login_sessions session
    WHERE session.id = target_session AND session.revoked_at IS NULL
      AND session.idle_deadline > now() AND session.absolute_deadline > now() FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'session is unavailable' USING ERRCODE = 'check_violation';
  END IF;
  INSERT INTO public.login_provider_tokens(id,token_issuer,access_token,refresh_token,expires_at)
    VALUES (target_session,store_provider_tokens.token_issuer,access_value,refresh_value,expires)
    ON CONFLICT (id) DO UPDATE SET token_issuer=excluded.token_issuer,access_token=excluded.access_token,
      refresh_token=excluded.refresh_token,expires_at=excluded.expires_at;
END
$$;

-- Returns a session's stored provider tokens to `account_service`.
CREATE FUNCTION authz.provider_tokens(target_session UUID) RETURNS SETOF public.login_provider_tokens
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT token.* FROM public.login_provider_tokens token WHERE token.id = target_session
$$;

-- Deletes a session's stored provider tokens at the request of `account_service`.
CREATE FUNCTION authz.delete_provider_tokens(target_session UUID) RETURNS VOID
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  DELETE FROM public.login_provider_tokens WHERE id = target_session
$$;

-- Appends an account event for `account_auditor` and returns its generated identifier.
CREATE FUNCTION authz.record_account_event(event_operation authz.account_operation, event_session UUID, event_user UUID,
  event_app_namespace UUID, event_app UUID, event_installation_namespace UUID, event_installation UUID,
  event_operator UUID, event_table TEXT, event_row_namespace UUID, event_row UUID, event_subject_namespace UUID,
  event_subject UUID, event_provider TEXT, event_issuer TEXT, event_reason TEXT) RETURNS BIGINT
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  INSERT INTO public.account_events(operation,session_id,user_id,app_namespace_id,app_id,installation_namespace_id,installation_id,
    operator_id,table_name,row_namespace_id,row_id,subject_namespace_id,subject_id,provider,issuer,reason)
  VALUES (event_operation,event_session,event_user,event_app_namespace,event_app,event_installation_namespace,event_installation,
    event_operator,event_table,event_row_namespace,event_row,event_subject_namespace,event_subject,event_provider,event_issuer,event_reason)
  RETURNING id
$$;

-- Returns a session's account events to `account_auditor` and `account_service`.
CREATE FUNCTION authz.account_events_for_session(target_session UUID) RETURNS SETOF public.account_events
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT event.* FROM public.account_events event WHERE event.session_id = target_session
$$;

ALTER FUNCTION authz.create_login_session(UUID,UUID,BYTEA,TIMESTAMPTZ,TIMESTAMPTZ,TEXT,TEXT,TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz.login_session(UUID) OWNER TO authz_owner;
ALTER FUNCTION authz.login_sessions_of(UUID) OWNER TO authz_owner;
ALTER FUNCTION authz.lock_login_session(UUID) OWNER TO authz_owner;
ALTER FUNCTION authz.refresh_login_session(UUID,BYTEA,BYTEA,TIMESTAMPTZ) OWNER TO authz_owner;
ALTER FUNCTION authz.revoke_login_session(UUID,authz.session_end) OWNER TO authz_owner;
ALTER FUNCTION authz.revoke_login_sessions(UUID,authz.session_end,UUID) OWNER TO authz_owner;
ALTER FUNCTION authz.revoke_every_login_session() OWNER TO authz_owner;
ALTER FUNCTION authz.store_provider_tokens(UUID,TEXT,TEXT,TEXT,TIMESTAMPTZ) OWNER TO authz_owner;
ALTER FUNCTION authz.provider_tokens(UUID) OWNER TO authz_owner;
ALTER FUNCTION authz.delete_provider_tokens(UUID) OWNER TO authz_owner;
ALTER FUNCTION authz.record_account_event(authz.account_operation,UUID,UUID,UUID,UUID,UUID,UUID,UUID,TEXT,UUID,UUID,UUID,UUID,TEXT,TEXT,TEXT) OWNER TO authz_owner;
ALTER FUNCTION authz.account_events_for_session(UUID) OWNER TO authz_owner;
REVOKE ALL ON FUNCTION authz.create_login_session(UUID,UUID,BYTEA,TIMESTAMPTZ,TIMESTAMPTZ,TEXT,TEXT,TEXT),
  authz.login_session(UUID), authz.login_sessions_of(UUID), authz.lock_login_session(UUID),
  authz.refresh_login_session(UUID,BYTEA,BYTEA,TIMESTAMPTZ),
  authz.revoke_login_session(UUID,authz.session_end), authz.revoke_login_sessions(UUID,authz.session_end,UUID),
  authz.revoke_every_login_session(),
  authz.store_provider_tokens(UUID,TEXT,TEXT,TEXT,TIMESTAMPTZ),
  authz.provider_tokens(UUID), authz.delete_provider_tokens(UUID),
  authz.record_account_event(authz.account_operation,UUID,UUID,UUID,UUID,UUID,UUID,UUID,TEXT,UUID,UUID,UUID,UUID,TEXT,TEXT,TEXT),
  authz.account_events_for_session(UUID)
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service;
GRANT EXECUTE ON FUNCTION authz.create_login_session(UUID,UUID,BYTEA,TIMESTAMPTZ,TIMESTAMPTZ,TEXT,TEXT,TEXT),
  authz.login_session(UUID), authz.login_sessions_of(UUID), authz.lock_login_session(UUID),
  authz.refresh_login_session(UUID,BYTEA,BYTEA,TIMESTAMPTZ),
  authz.revoke_login_session(UUID,authz.session_end), authz.revoke_login_sessions(UUID,authz.session_end,UUID),
  authz.revoke_every_login_session(),
  authz.store_provider_tokens(UUID,TEXT,TEXT,TEXT,TIMESTAMPTZ),
  authz.provider_tokens(UUID), authz.delete_provider_tokens(UUID) TO account_service;
GRANT EXECUTE ON FUNCTION authz.record_account_event(authz.account_operation,UUID,UUID,UUID,UUID,UUID,UUID,UUID,TEXT,UUID,UUID,UUID,UUID,TEXT,TEXT,TEXT),
  authz.account_events_for_session(UUID) TO account_auditor;
GRANT EXECUTE ON FUNCTION authz.account_events_for_session(UUID) TO account_service;
