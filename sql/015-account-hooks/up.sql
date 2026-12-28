GRANT INSERT, UPDATE, DELETE ON platform_user_blocks TO authz_owner;

-- Inserts or replaces a user's platform block with its expiration, reason and session for `abuse_service`.
CREATE FUNCTION authz.impose_platform_user_block(target_user UUID, expires TIMESTAMPTZ, block_reason TEXT, block_session UUID) RETURNS VOID
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  INSERT INTO public.platform_user_blocks(id,expires_at,reason,session_id) VALUES (target_user,expires,block_reason,block_session)
    ON CONFLICT (id) DO UPDATE SET expires_at=excluded.expires_at,reason=excluded.reason,session_id=excluded.session_id
$$;
-- Removes a user's platform block for `abuse_service` and reports whether a block existed.
CREATE FUNCTION authz.lift_platform_user_block(target_user UUID) RETURNS BOOLEAN
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  WITH removed AS (DELETE FROM public.platform_user_blocks WHERE id=target_user RETURNING id)
  SELECT EXISTS (SELECT 1 FROM removed)
$$;
-- Returns a user's stored platform block to `abuse_service` and `account_service`.
CREATE FUNCTION authz.platform_user_block(target_user UUID) RETURNS SETOF public.platform_user_blocks
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT block.* FROM public.platform_user_blocks block WHERE block.id=target_user
$$;

-- Locks the affected user before platform block writes to serialize them with session operations.
CREATE FUNCTION authz_private.lock_platform_user_block() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz.refuse_repeatable_read();
  PERFORM person.id FROM public.users person WHERE person.id=NEW.id FOR UPDATE;
  RETURN NEW;
END
$$;
-- Inserting or updating a platform user block locks its user before session operations can proceed.
CREATE TRIGGER platform_user_blocks_lock BEFORE INSERT OR UPDATE ON platform_user_blocks
  FOR EACH ROW EXECUTE FUNCTION authz_private.lock_platform_user_block();

-- Revokes all of a user's sessions when platform block triggers receive an active block.
CREATE FUNCTION authz_private.end_blocked_sessions() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF NEW.expires_at IS NULL OR NEW.expires_at > now() THEN
    PERFORM authz.revoke_login_sessions(NEW.id,NULL);
  END IF;
  RETURN NULL;
END
$$;
-- Inserting an active platform user block revokes all of the user's sessions and clears their tokens.
CREATE TRIGGER platform_user_blocks_end_sessions AFTER INSERT ON platform_user_blocks
  FOR EACH ROW EXECUTE FUNCTION authz_private.end_blocked_sessions();
-- Changing a platform block's expiration revokes the user's sessions and clears tokens if it is active.
CREATE TRIGGER platform_user_blocks_update_sessions AFTER UPDATE ON platform_user_blocks
  FOR EACH ROW WHEN (OLD.expires_at IS DISTINCT FROM NEW.expires_at)
  EXECUTE FUNCTION authz_private.end_blocked_sessions();

-- Records a platform block's reason and session as a `banned` account event, or its removal as `ban_lifted`.
CREATE FUNCTION authz_private.record_platform_user_block_event() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    INSERT INTO public.account_events(operation,session_id,user_id) VALUES ('ban_lifted'::authz.account_operation,OLD.session_id,OLD.id);
  ELSE
    INSERT INTO public.account_events(operation,session_id,user_id,reason)
      VALUES ('banned'::authz.account_operation,NEW.session_id,NEW.id,NEW.reason);
  END IF;
  RETURN NULL;
END
$$;
-- Inserting a platform user block appends a banned event, and deleting one appends a ban lifted event.
CREATE TRIGGER platform_user_blocks_account_event AFTER INSERT OR DELETE ON platform_user_blocks
  FOR EACH ROW EXECUTE FUNCTION authz_private.record_platform_user_block_event();
-- Changing a platform user block appends a banned event with its current reason and session.
CREATE TRIGGER platform_user_blocks_update_account_event AFTER UPDATE ON platform_user_blocks
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_private.record_platform_user_block_event();

-- Records login creation and first revocation events for the login session triggers.
CREATE FUNCTION authz_private.record_login_event() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.account_events(operation,session_id,user_id,provider,issuer)
      VALUES ('logged_in'::authz.account_operation,NEW.id,NEW.user_id,NEW.provider,NEW.issuer);
  ELSIF NEW.revoked_at IS NOT NULL AND OLD.revoked_at IS NULL THEN
    INSERT INTO public.account_events(operation,session_id,user_id) VALUES ('session_revoked'::authz.account_operation,NEW.id,NEW.user_id);
  END IF;
  RETURN NULL;
END
$$;
-- Inserting a login session appends a login event with its provider and issuer.
CREATE TRIGGER login_sessions_account_event AFTER INSERT ON login_sessions
  FOR EACH ROW EXECUTE FUNCTION authz_private.record_login_event();
-- Updating a session's revocation time appends a session revocation event on the first revocation.
CREATE TRIGGER login_sessions_revocation_event AFTER UPDATE ON login_sessions
  FOR EACH ROW WHEN (OLD.revoked_at IS DISTINCT FROM NEW.revoked_at)
  EXECUTE FUNCTION authz_private.record_login_event();

-- The platform audit row images of a login session, without the refresh hash and verified email operators may not read.
CREATE FUNCTION authz_write.record_login_session_audit_event() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  INSERT INTO public.platform_audit_events
    (at, actor_id,
      installation_namespace_id, installation_id, table_name, operation, old_row, new_row)
  VALUES (
    now(),
    authz.caller_id(),
    authz.acting_installation_namespace_id(), authz.acting_installation_id(),
    TG_TABLE_NAME::text, TG_OP::authz.audit_operation,
    CASE WHEN TG_OP = 'INSERT' THEN NULL ELSE to_jsonb(OLD) - 'current_refresh_hash' - 'verified_email' END,
    CASE WHEN TG_OP = 'DELETE' THEN NULL ELSE to_jsonb(NEW) - 'current_refresh_hash' - 'verified_email' END
  );
  RETURN NULL;
END
$$;
ALTER FUNCTION authz_write.record_login_session_audit_event() OWNER TO authz_writer;
REVOKE ALL ON FUNCTION authz_write.record_login_session_audit_event()
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service;

-- Inserting or deleting a login session audits its row image without its refresh hash and verified email.
CREATE TRIGGER login_sessions_row_audit AFTER INSERT OR DELETE ON login_sessions
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_login_session_audit_event();
-- Changing a login session audits both row images without their refresh hashes and verified emails.
CREATE TRIGGER login_sessions_update_audit AFTER UPDATE ON login_sessions
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW)
  EXECUTE FUNCTION authz_write.record_login_session_audit_event();
-- Inserting or deleting a device enrolment records its row image in the platform audit log.
CREATE TRIGGER device_enrolments_row_audit AFTER INSERT OR DELETE ON device_enrolments
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_platform_audit_event();
-- Changing a device enrolment records both row images in the platform audit log.
CREATE TRIGGER device_enrolments_update_audit AFTER UPDATE ON device_enrolments
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW)
  EXECUTE FUNCTION authz_write.record_platform_audit_event();

ALTER FUNCTION authz.impose_platform_user_block(UUID,TIMESTAMPTZ,TEXT,UUID) OWNER TO authz_owner;
ALTER FUNCTION authz.lift_platform_user_block(UUID) OWNER TO authz_owner;
ALTER FUNCTION authz.platform_user_block(UUID) OWNER TO authz_owner;
ALTER FUNCTION authz_private.lock_platform_user_block() OWNER TO authz_owner;
ALTER FUNCTION authz_private.end_blocked_sessions() OWNER TO authz_owner;
ALTER FUNCTION authz_private.record_platform_user_block_event() OWNER TO authz_owner;
ALTER FUNCTION authz_private.record_login_event() OWNER TO authz_owner;
REVOKE ALL ON FUNCTION authz.impose_platform_user_block(UUID,TIMESTAMPTZ,TEXT,UUID), authz.lift_platform_user_block(UUID),
  authz.platform_user_block(UUID), authz_private.lock_platform_user_block(), authz_private.end_blocked_sessions(),
  authz_private.record_platform_user_block_event(), authz_private.record_login_event()
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service;
GRANT EXECUTE ON FUNCTION authz.impose_platform_user_block(UUID,TIMESTAMPTZ,TEXT,UUID),authz.lift_platform_user_block(UUID),
  authz.platform_user_block(UUID) TO abuse_service;
GRANT EXECUTE ON FUNCTION authz.platform_user_block(UUID) TO account_service;
