-- Synchronization operations recorded in sync events.
CREATE TYPE connetto_sync_operation AS ENUM (
  'write_forked', 'write_redelivered', 'write_couriered', 'data_downloaded', 'data_erased', 'content_carried'
);

-- Synchronization events recorded for auditing, kept after the accounts and writers they name are gone.
CREATE TABLE connetto_sync_events (
  -- Database-generated sync event identifier.
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  -- Event time, defaulting to the current transaction time.
  at TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- Synchronization operation the event records.
  operation connetto_sync_operation NOT NULL,
  -- Login session that caused the event, if any.
  session_id UUID,
  -- Account the event concerns, the author of a write or the owner of data or content.
  user_id UUID,
  -- Operator who acted on a data request made without a session.
  operator_id UUID,
  -- Writer of the write the event concerns.
  writer_id BIGINT,
  -- Positive sequence of the write the event concerns.
  seq BIGINT CHECK (seq > 0),
  -- Delivery path of the stored settlement.
  path connetto_settle_path,
  -- Delivery path of the arriving copy.
  other_path connetto_settle_path,
  -- Account that couriered a write or carried content.
  courier_user_id UUID,
  -- 32-byte identifier of carried content.
  file_id BYTEA CHECK (octet_length(file_id) = 32),
  -- 32-byte hash of the query list a download ran.
  query_list_hash BYTEA CHECK (octet_length(query_list_hash) = 32),
  -- Size in bytes of the archive a download produced.
  archive_size BIGINT CHECK (archive_size >= 0),
  CHECK ((operation IN ('write_forked'::connetto_sync_operation, 'write_redelivered'::connetto_sync_operation, 'write_couriered'::connetto_sync_operation)) = (writer_id IS NOT NULL)),
  CHECK ((writer_id IS NULL) = (seq IS NULL) AND (seq IS NULL) = (path IS NULL) AND (path IS NULL) = (other_path IS NULL)),
  CHECK (operation <> 'write_couriered'::connetto_sync_operation OR (session_id IS NOT NULL AND courier_user_id IS NOT NULL
    AND path = 'courier'::connetto_settle_path AND other_path = 'courier'::connetto_settle_path)),
  CHECK (courier_user_id IS NULL OR operation IN ('write_couriered'::connetto_sync_operation, 'content_carried'::connetto_sync_operation)),
  CHECK (operator_id IS NULL OR operation IN ('data_downloaded'::connetto_sync_operation, 'data_erased'::connetto_sync_operation)),
  CHECK (operation NOT IN ('data_downloaded'::connetto_sync_operation, 'data_erased'::connetto_sync_operation)
    OR (user_id IS NOT NULL AND (session_id IS NULL) <> (operator_id IS NULL))),
  CHECK ((operation = 'data_downloaded'::connetto_sync_operation) = (query_list_hash IS NOT NULL)),
  CHECK ((query_list_hash IS NULL) = (archive_size IS NULL)),
  CHECK ((operation = 'content_carried'::connetto_sync_operation) = (file_id IS NOT NULL)),
  CHECK (operation <> 'content_carried'::connetto_sync_operation OR session_id IS NOT NULL)
);
-- Supports courier receipt lookups by writer and sequence.
CREATE INDEX ON connetto_sync_events(writer_id, seq);
ALTER TABLE connetto_sync_events REPLICA IDENTITY FULL;
ALTER TABLE connetto_sync_events OWNER TO connetto_layer_owner;
ALTER TABLE connetto_sync_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_sync_events FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE connetto_sync_events
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
REVOKE ALL ON SEQUENCE connetto_sync_events_id_seq
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
GRANT SELECT, INSERT (operation, session_id, user_id, operator_id, writer_id, seq, path, other_path, courier_user_id, file_id,
  query_list_hash, archive_size) ON connetto_sync_events TO connetto_sync_service;
CREATE POLICY connetto_sync_events_sync_service_select ON connetto_sync_events FOR SELECT TO connetto_sync_service USING (true);
CREATE POLICY connetto_sync_events_sync_service_insert ON connetto_sync_events FOR INSERT TO connetto_sync_service WITH CHECK (true);
