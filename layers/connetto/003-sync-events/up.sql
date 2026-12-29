-- Synchronization operations recorded in sync events.
CREATE TYPE connetto_sync_operation AS ENUM (
  'write_forked', 'write_redelivered', 'write_couriered', 'data_downloaded', 'data_erased', 'content_carried'
);

CREATE TABLE connetto_sync_events (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  at TIMESTAMPTZ NOT NULL DEFAULT now(),
  operation connetto_sync_operation NOT NULL,
  session_id UUID,
  user_id UUID,
  operator_id UUID,
  courier_user_id UUID,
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
COMMENT ON TABLE connetto_sync_events IS 'Synchronization events retained after their accounts and writers are gone.';
COMMENT ON COLUMN connetto_sync_events.id IS 'Database generated sync event identifier.';
COMMENT ON COLUMN connetto_sync_events.at IS 'Event time, defaulting to the current transaction time.';
COMMENT ON COLUMN connetto_sync_events.operation IS 'Synchronization operation the event records.';
COMMENT ON COLUMN connetto_sync_events.session_id IS 'Login session that caused the event, if any.';
COMMENT ON COLUMN connetto_sync_events.user_id IS 'Account the event concerns.';
COMMENT ON COLUMN connetto_sync_events.operator_id IS 'Operator who acted on a data request made without a session.';
COMMENT ON COLUMN connetto_sync_events.courier_user_id IS 'Account that couriered a write or carried content.';
COMMENT ON COLUMN connetto_sync_events.file_id IS 'Content identifier of 32 bytes.';

CREATE TABLE connetto_sync_event_writes (
  id BIGINT PRIMARY KEY,
  operation connetto_sync_operation NOT NULL CHECK (operation IN (
    'write_forked'::connetto_sync_operation, 'write_redelivered'::connetto_sync_operation, 'write_couriered'::connetto_sync_operation)),
  writer_id BIGINT NOT NULL,
  seq BIGINT NOT NULL CHECK (seq > 0),
  path connetto_settle_path NOT NULL,
  other_path connetto_settle_path NOT NULL,
  FOREIGN KEY (id, operation) REFERENCES connetto_sync_events (id, operation) ON DELETE CASCADE,
  CHECK (operation <> 'write_couriered'::connetto_sync_operation
    OR (path = 'courier'::connetto_settle_path AND other_path = 'courier'::connetto_settle_path))
);
COMMENT ON TABLE connetto_sync_event_writes IS 'Write delivery details of synchronization events.';
COMMENT ON COLUMN connetto_sync_event_writes.id IS 'Synchronization event these details describe.';
COMMENT ON COLUMN connetto_sync_event_writes.operation IS 'Write delivery operation of the event.';
COMMENT ON COLUMN connetto_sync_event_writes.writer_id IS 'Writer of the write the event concerns.';
COMMENT ON COLUMN connetto_sync_event_writes.seq IS 'Positive sequence of the write the event concerns.';
COMMENT ON COLUMN connetto_sync_event_writes.path IS 'Delivery path of the stored settlement.';
COMMENT ON COLUMN connetto_sync_event_writes.other_path IS 'Delivery path of the arriving copy.';
-- Supports courier receipt lookups by writer and sequence.
CREATE INDEX ON connetto_sync_event_writes(writer_id, seq);

CREATE TABLE connetto_sync_event_downloads (
  id BIGINT PRIMARY KEY,
  operation connetto_sync_operation GENERATED ALWAYS AS ('data_downloaded'::connetto_sync_operation) STORED NOT NULL,
  query_list_hash BYTEA NOT NULL CHECK (octet_length(query_list_hash) = 32),
  archive_size BIGINT NOT NULL CHECK (archive_size >= 0),
  FOREIGN KEY (id, operation) REFERENCES connetto_sync_events (id, operation) ON DELETE CASCADE
);
COMMENT ON TABLE connetto_sync_event_downloads IS 'Archive details of data download events.';
COMMENT ON COLUMN connetto_sync_event_downloads.id IS 'Synchronization event these details describe.';
COMMENT ON COLUMN connetto_sync_event_downloads.operation IS 'Data download operation of the event.';
COMMENT ON COLUMN connetto_sync_event_downloads.query_list_hash IS 'Query list hash of 32 bytes.';
COMMENT ON COLUMN connetto_sync_event_downloads.archive_size IS 'Size in bytes of the archive a download produced.';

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
      WHEN 'data_downloaded'::public.connetto_sync_operation THEN EXISTS (SELECT FROM public.connetto_sync_event_downloads details WHERE details.id = NEW.id)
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
