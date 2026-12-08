-- Delivery paths that settle a write, `direct` from its author, `restore` from an archive and `courier` through another account.
CREATE TYPE connetto_settle_path AS ENUM ('direct', 'restore', 'courier');
-- Answers the server gave a settled write.
CREATE TYPE connetto_settle_outcome AS ENUM ('applied', 'rejected', 'conflict');

-- Server-issued writers, each a device key or a number issued under a secret, with the frontier of its settled writes.
CREATE TABLE connetto_writers (
  -- Database-generated writer number.
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  -- Account the writer belongs to, kept after the account is erased, or `NULL` for an anonymous caller.
  user_id UUID,
  -- Login session holding a number writer issued to a caller with no identity.
  session_id UUID,
  -- 32-byte identifier of the device key of a device writer.
  device_key BYTEA UNIQUE CHECK (octet_length(device_key) = 32),
  -- Highest settled sequence, `0` before the first settlement.
  frontier BIGINT NOT NULL DEFAULT 0 CHECK (frontier >= 0),
  -- 32-byte chain hash of the frontier entry, `NULL` before the first settlement.
  head BYTEA CHECK (octet_length(head) = 32),
  -- Time the writer retired, stamped by the database, or `NULL` while it writes.
  retired_at TIMESTAMPTZ,
  -- 32-byte hash of the secret a number writer is issued under.
  secret_hash BYTEA CHECK (octet_length(secret_hash) = 32),
  CHECK ((frontier = 0) = (head IS NULL)),
  CHECK (device_key IS NULL OR secret_hash IS NULL),
  CHECK (session_id IS NULL OR (device_key IS NULL AND user_id IS NULL))
);
ALTER TABLE connetto_writers REPLICA IDENTITY FULL;
ALTER TABLE connetto_writers OWNER TO connetto_layer_owner;
ALTER TABLE connetto_writers ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_writers FORCE ROW LEVEL SECURITY;

-- Stamps a writer's retirement with the database clock.
CREATE FUNCTION public.connetto_writers_stamp_retirement() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF NEW.retired_at IS NOT NULL THEN
    NEW.retired_at := now();
  END IF;
  RETURN NEW;
END
$$;
ALTER FUNCTION public.connetto_writers_stamp_retirement() OWNER TO connetto_layer_owner;
REVOKE ALL ON FUNCTION public.connetto_writers_stamp_retirement() FROM PUBLIC;
-- Setting a writer's retirement stores the database's time instead of the writer's.
CREATE TRIGGER connetto_writers_stamp_retirement BEFORE INSERT OR UPDATE OF retired_at ON connetto_writers
  FOR EACH ROW EXECUTE FUNCTION public.connetto_writers_stamp_retirement();

-- Settled writes, each answering a redelivery of the same writer and sequence with its stored outcome.
CREATE TABLE connetto_settlements (
  -- Writer whose write settled.
  writer_id BIGINT NOT NULL REFERENCES connetto_writers(id) ON DELETE CASCADE,
  -- Positive sequence of the write within its writer.
  seq BIGINT NOT NULL CHECK (seq > 0),
  -- 32-byte chain hash of the settled entry.
  entry_hash BYTEA NOT NULL CHECK (octet_length(entry_hash) = 32),
  -- 32-byte chain hash the entry was hashed under.
  previous_hash BYTEA NOT NULL CHECK (octet_length(previous_hash) = 32),
  -- Answer the server gave the write.
  outcome connetto_settle_outcome NOT NULL,
  -- JSON object detailing a rejection or a conflict, `NULL` for an applied write.
  detail JSONB CHECK (jsonb_typeof(detail) = 'object'),
  -- Delivery path that settled the write.
  path connetto_settle_path NOT NULL,
  -- Settlement time, defaulting to the current transaction time.
  settled_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (writer_id, seq),
  CHECK ((outcome = 'applied'::connetto_settle_outcome) = (detail IS NULL))
);
ALTER TABLE connetto_settlements REPLICA IDENTITY FULL;
ALTER TABLE connetto_settlements OWNER TO connetto_layer_owner;
ALTER TABLE connetto_settlements ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_settlements FORCE ROW LEVEL SECURITY;

-- Login sessions that bound a writer, kept independently of the session's lifetime.
CREATE TABLE connetto_session_writers (
  -- Login session that bound the writer.
  session_id UUID NOT NULL,
  -- Writer the session bound.
  writer_id BIGINT NOT NULL REFERENCES connetto_writers(id) ON DELETE CASCADE,
  -- Writer frontier plus one at the session's first bind.
  first_seq BIGINT NOT NULL CHECK (first_seq > 0),
  -- Time of the session's first bind, defaulting to the current transaction time.
  bound_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (session_id, writer_id)
);
-- Supports cascading writer deletion.
CREATE INDEX ON connetto_session_writers(writer_id);
ALTER TABLE connetto_session_writers OWNER TO connetto_layer_owner;
ALTER TABLE connetto_session_writers ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_session_writers FORCE ROW LEVEL SECURITY;

-- Outcomes of couriered writes awaiting acknowledgement by their author.
CREATE TABLE connetto_courier_notices (
  -- Database-generated notice identifier.
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  -- Author of the couriered write.
  user_id UUID NOT NULL,
  -- Account that couriered the write.
  courier_user_id UUID NOT NULL,
  -- 32-byte identifier of the author's device key.
  device_key BYTEA NOT NULL CHECK (octet_length(device_key) = 32),
  -- Positive sequence of the couriered write.
  seq BIGINT NOT NULL CHECK (seq > 0),
  -- Answer the server gave the couriered write.
  outcome connetto_settle_outcome NOT NULL,
  -- JSON object detailing a rejection or a conflict, `NULL` for an applied write.
  detail JSONB CHECK (jsonb_typeof(detail) = 'object'),
  CHECK ((outcome = 'applied'::connetto_settle_outcome) = (detail IS NULL))
);
-- Supports reading an author's pending notices.
CREATE INDEX ON connetto_courier_notices(user_id);
ALTER TABLE connetto_courier_notices OWNER TO connetto_layer_owner;
ALTER TABLE connetto_courier_notices ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_courier_notices FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE connetto_writers, connetto_settlements, connetto_session_writers, connetto_courier_notices
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
REVOKE ALL ON SEQUENCE connetto_writers_id_seq, connetto_courier_notices_id_seq
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
GRANT SELECT, INSERT (user_id, session_id, device_key, retired_at, secret_hash), UPDATE (frontier, head, retired_at)
  ON connetto_writers TO connetto_sync_service;
GRANT SELECT, INSERT (writer_id, seq, entry_hash, previous_hash, outcome, detail, path), UPDATE (outcome, detail), DELETE
  ON connetto_settlements TO connetto_sync_service;
GRANT SELECT, INSERT (session_id, writer_id, first_seq) ON connetto_session_writers TO connetto_sync_service;
GRANT SELECT, INSERT (user_id, courier_user_id, device_key, seq, outcome, detail), DELETE
  ON connetto_courier_notices TO connetto_sync_service;
CREATE POLICY connetto_writers_sync_service ON connetto_writers TO connetto_sync_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_settlements_sync_service ON connetto_settlements TO connetto_sync_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_session_writers_sync_service ON connetto_session_writers TO connetto_sync_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_courier_notices_sync_service ON connetto_courier_notices TO connetto_sync_service USING (true) WITH CHECK (true);
