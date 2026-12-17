-- Synchronization operations recorded in sync events.
CREATE TYPE connetto_sync_operation AS ENUM (
  'write_forked', 'write_redelivered', 'write_couriered', 'data_downloaded', 'data_erased', 'content_carried'
);

-- Synchronization events retained after their accounts and writers are gone.
CREATE TABLE connetto_sync_events (
  -- Database generated sync event identifier.
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  -- Event time, defaulting to the current transaction time.
  at TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- Synchronization operation the event records.
  operation connetto_sync_operation NOT NULL,
  -- Login session that caused the event, if any.
  session_id UUID,
  -- Account the event concerns.
  user_id UUID,
  -- Operator who acted on a data request made without a session.
  operator_id UUID,
  -- Account that couriered a write or carried content.
  courier_user_id UUID,
  -- Content identifier of 32 bytes.
  file_id BYTEA CHECK (octet_length(file_id) = 32),
  UNIQUE (id, operation),
  CHECK (operation <> 'write_couriered'::connetto_sync_operation OR (session_id IS NOT NULL AND courier_user_id IS NOT NULL)),
  CHECK (courier_user_id IS NULL OR operation IN ('write_couriered'::connetto_sync_operation, 'content_carried'::connetto_sync_operation)),
  CHECK (operator_id IS NULL OR operation IN ('data_downloaded'::connetto_sync_operation, 'data_erased'::connetto_sync_operation)),
  CHECK (operation NOT IN ('data_downloaded'::connetto_sync_operation, 'data_erased'::connetto_sync_operation)
    OR (user_id IS NOT NULL AND (session_id IS NULL) <> (operator_id IS NULL))),
  CHECK ((operation = 'content_carried'::connetto_sync_operation) = (file_id IS NOT NULL)),
  CHECK (operation <> 'content_carried'::connetto_sync_operation OR session_id IS NOT NULL)
);

-- Write delivery details of synchronization events.
CREATE TABLE connetto_sync_event_writes (
  -- Synchronization event these details describe.
  id BIGINT PRIMARY KEY,
  -- Write delivery operation of the event.
  operation connetto_sync_operation NOT NULL CHECK (operation IN (
    'write_forked'::connetto_sync_operation, 'write_redelivered'::connetto_sync_operation, 'write_couriered'::connetto_sync_operation)),
  -- Writer of the write the event concerns.
  writer_id BIGINT NOT NULL,
  -- Positive sequence of the write the event concerns.
  seq BIGINT NOT NULL CHECK (seq > 0),
  -- Delivery path of the stored settlement.
  path connetto_settle_path NOT NULL,
  -- Delivery path of the arriving copy.
  other_path connetto_settle_path NOT NULL,
  FOREIGN KEY (id, operation) REFERENCES connetto_sync_events (id, operation) ON DELETE CASCADE,
  CHECK (operation <> 'write_couriered'::connetto_sync_operation
    OR (path = 'courier'::connetto_settle_path AND other_path = 'courier'::connetto_settle_path))
);
-- Supports courier receipt lookups by writer and sequence.
CREATE INDEX ON connetto_sync_event_writes(writer_id, seq);

-- Archive details of data download events.
CREATE TABLE connetto_sync_event_downloads (
  -- Synchronization event these details describe.
  id BIGINT PRIMARY KEY,
  -- Data download operation of the event.
  operation connetto_sync_operation GENERATED ALWAYS AS ('data_downloaded'::connetto_sync_operation) STORED NOT NULL,
  -- Query list hash of 32 bytes.
  query_list_hash BYTEA NOT NULL CHECK (octet_length(query_list_hash) = 32),
  -- Size in bytes of the archive a download produced.
  archive_size BIGINT NOT NULL CHECK (archive_size >= 0),
  FOREIGN KEY (id, operation) REFERENCES connetto_sync_events (id, operation) ON DELETE CASCADE
);

ALTER TABLE connetto_sync_events REPLICA IDENTITY FULL;
ALTER TABLE connetto_sync_events OWNER TO connetto_layer_owner;
ALTER TABLE connetto_sync_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_sync_events FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_sync_event_writes REPLICA IDENTITY FULL;
ALTER TABLE connetto_sync_event_writes OWNER TO connetto_layer_owner;
ALTER TABLE connetto_sync_event_writes ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_sync_event_writes FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_sync_event_downloads REPLICA IDENTITY FULL;
ALTER TABLE connetto_sync_event_downloads OWNER TO connetto_layer_owner;
ALTER TABLE connetto_sync_event_downloads ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_sync_event_downloads FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE connetto_sync_events, connetto_sync_event_writes, connetto_sync_event_downloads
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
REVOKE ALL ON SEQUENCE connetto_sync_events_id_seq
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
GRANT SELECT, INSERT (operation, session_id, user_id, operator_id, courier_user_id, file_id)
  ON connetto_sync_events TO connetto_sync_service;
GRANT SELECT, INSERT (id, operation, writer_id, seq, path, other_path)
  ON connetto_sync_event_writes TO connetto_sync_service;
GRANT SELECT, INSERT (id, query_list_hash, archive_size)
  ON connetto_sync_event_downloads TO connetto_sync_service;
CREATE POLICY connetto_sync_events_sync_service_select ON connetto_sync_events FOR SELECT TO connetto_sync_service USING (true);
CREATE POLICY connetto_sync_events_sync_service_insert ON connetto_sync_events FOR INSERT TO connetto_sync_service WITH CHECK (true);
CREATE POLICY connetto_sync_event_writes_sync_service_select ON connetto_sync_event_writes FOR SELECT TO connetto_sync_service USING (true);
CREATE POLICY connetto_sync_event_writes_sync_service_insert ON connetto_sync_event_writes FOR INSERT TO connetto_sync_service WITH CHECK (true);
CREATE POLICY connetto_sync_event_downloads_sync_service_select ON connetto_sync_event_downloads FOR SELECT TO connetto_sync_service USING (true);
CREATE POLICY connetto_sync_event_downloads_sync_service_insert ON connetto_sync_event_downloads FOR INSERT TO connetto_sync_service WITH CHECK (true);

-- Rejects surviving synchronization events without their operation details.
CREATE FUNCTION public.connetto_sync_events_check_subtype() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (SELECT FROM public.connetto_sync_events event WHERE event.id = NEW.id AND event.operation = NEW.operation)
    AND NOT (CASE NEW.operation
      WHEN 'data_downloaded' THEN EXISTS (SELECT FROM public.connetto_sync_event_downloads details WHERE details.id = NEW.id)
      ELSE EXISTS (SELECT FROM public.connetto_sync_event_writes details WHERE details.id = NEW.id)
    END) THEN
    RAISE EXCEPTION 'sync event % requires its % details', NEW.id, NEW.operation USING ERRCODE = 'check_violation';
  END IF;
  RETURN NULL;
END
$$;
ALTER FUNCTION public.connetto_sync_events_check_subtype() OWNER TO connetto_layer_owner;
REVOKE ALL ON FUNCTION public.connetto_sync_events_check_subtype() FROM PUBLIC;
-- Defers checking that each write or download has its details.
CREATE CONSTRAINT TRIGGER connetto_sync_events_subtype_required AFTER INSERT OR UPDATE ON connetto_sync_events
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
  WHEN (NEW.operation IN ('write_forked', 'write_redelivered', 'write_couriered', 'data_downloaded'))
  EXECUTE FUNCTION public.connetto_sync_events_check_subtype();
