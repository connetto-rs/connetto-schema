CREATE ROLE connetto_layer_owner NOLOGIN;
CREATE ROLE connetto_sync_service NOLOGIN;
CREATE ROLE connetto_log_service NOLOGIN;
CREATE ROLE connetto_file_service NOLOGIN;

-- The layer's roles reach no core object.
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM connetto_layer_owner, connetto_sync_service, connetto_log_service, connetto_file_service;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM connetto_layer_owner, connetto_sync_service, connetto_log_service, connetto_file_service;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA authz, authz_private, authz_write
  FROM connetto_layer_owner, connetto_sync_service, connetto_log_service, connetto_file_service;
GRANT CREATE ON SCHEMA public TO connetto_layer_owner;
ALTER DEFAULT PRIVILEGES FOR ROLE connetto_layer_owner REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;

CREATE TABLE connetto_epoch (
  singleton BOOLEAN PRIMARY KEY DEFAULT true CHECK (singleton),
  system_identifier TEXT NOT NULL CHECK (system_identifier ~ '^[0-9]{1,20}$')
);
COMMENT ON TABLE connetto_epoch IS 'The PostgreSQL cluster a connetto server last confirmed after the restore actions it requires.';
COMMENT ON COLUMN connetto_epoch.singleton IS 'Constant `true` holding the table to one row.';
COMMENT ON COLUMN connetto_epoch.system_identifier IS 'Decimal `system_identifier` of the confirmed cluster.';
ALTER TABLE connetto_epoch OWNER TO connetto_layer_owner;
ALTER TABLE connetto_epoch ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_epoch FORCE ROW LEVEL SECURITY;

CREATE TABLE connetto_policy_changes (
  singleton BOOLEAN PRIMARY KEY DEFAULT true CHECK (singleton),
  changed BOOLEAN NOT NULL DEFAULT false
);
COMMENT ON TABLE connetto_policy_changes IS 'The marker a migration flips after changing policies, which every major''s publication carries to its server.';
COMMENT ON COLUMN connetto_policy_changes.singleton IS 'Constant `true` holding the table to one row.';
COMMENT ON COLUMN connetto_policy_changes.changed IS 'Flipped by every policy change, so each one publishes an update.';
INSERT INTO connetto_policy_changes (singleton) VALUES (true);
ALTER TABLE connetto_policy_changes REPLICA IDENTITY FULL;
ALTER TABLE connetto_policy_changes OWNER TO connetto_layer_owner;
ALTER TABLE connetto_policy_changes ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_policy_changes FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE connetto_epoch, connetto_policy_changes
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
GRANT SELECT, INSERT (system_identifier), UPDATE (system_identifier) ON connetto_epoch TO connetto_sync_service;
GRANT SELECT ON connetto_policy_changes TO connetto_sync_service;
CREATE POLICY connetto_epoch_sync_service ON connetto_epoch TO connetto_sync_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_policy_changes_sync_service ON connetto_policy_changes FOR SELECT TO connetto_sync_service USING (true);
CREATE POLICY connetto_policy_changes_owner_select ON connetto_policy_changes FOR SELECT TO connetto_layer_owner USING (true);
CREATE POLICY connetto_policy_changes_owner_update ON connetto_policy_changes FOR UPDATE TO connetto_layer_owner
  USING (true) WITH CHECK (true);

-- Flips the policy marker for a deployment migration granted `EXECUTE`.
CREATE FUNCTION public.connetto_mark_policy_changes() RETURNS VOID
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  UPDATE public.connetto_policy_changes SET changed = NOT changed WHERE singleton
$$;
ALTER FUNCTION public.connetto_mark_policy_changes() OWNER TO connetto_layer_owner;
REVOKE ALL ON FUNCTION public.connetto_mark_policy_changes()
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;

-- Delivery paths that settle a write, `direct` from its author, `restore` from an archive and `courier` through another account.
CREATE TYPE connetto_settle_path AS ENUM ('direct', 'restore', 'courier');
-- Answers the server gave a settled write.
CREATE TYPE connetto_settle_outcome AS ENUM ('applied', 'rejected', 'conflict');

CREATE TABLE connetto_writers (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id UUID,
  session_id UUID,
  device_key BYTEA UNIQUE CHECK (octet_length(device_key) = 32),
  frontier BIGINT NOT NULL DEFAULT 0 CHECK (frontier >= 0),
  head BYTEA CHECK (octet_length(head) = 32),
  retired_at TIMESTAMPTZ,
  secret_hash BYTEA CHECK (octet_length(secret_hash) = 32),
  CHECK ((frontier = 0) = (head IS NULL)),
  CHECK (device_key IS NULL OR secret_hash IS NULL),
  CHECK (session_id IS NULL OR (device_key IS NULL AND user_id IS NULL))
);
COMMENT ON TABLE connetto_writers IS 'Server-issued writers, each a device key or a number issued under a secret, with the frontier of its settled writes.';
COMMENT ON COLUMN connetto_writers.id IS 'Database-generated writer number.';
COMMENT ON COLUMN connetto_writers.user_id IS 'Account the writer belongs to, kept after the account is erased, or `NULL` for an anonymous caller.';
COMMENT ON COLUMN connetto_writers.session_id IS 'Login session holding a number writer issued to a caller with no identity.';
COMMENT ON COLUMN connetto_writers.device_key IS '32-byte identifier of the device key of a device writer.';
COMMENT ON COLUMN connetto_writers.frontier IS 'Highest settled sequence, `0` before the first settlement.';
COMMENT ON COLUMN connetto_writers.head IS '32-byte chain hash of the frontier entry, `NULL` before the first settlement.';
COMMENT ON COLUMN connetto_writers.retired_at IS 'Time the writer retired, stamped by the database, or `NULL` while it writes.';
COMMENT ON COLUMN connetto_writers.secret_hash IS '32-byte hash of the secret a number writer is issued under.';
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

CREATE TABLE connetto_settlements (
  writer_id BIGINT NOT NULL REFERENCES connetto_writers(id) ON DELETE CASCADE,
  seq BIGINT NOT NULL CHECK (seq > 0),
  entry_hash BYTEA NOT NULL CHECK (octet_length(entry_hash) = 32),
  previous_hash BYTEA NOT NULL CHECK (octet_length(previous_hash) = 32),
  outcome connetto_settle_outcome NOT NULL,
  detail JSONB CHECK (jsonb_typeof(detail) = 'object'),
  path connetto_settle_path NOT NULL,
  settled_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (writer_id, seq),
  CHECK ((outcome = 'applied'::connetto_settle_outcome) = (detail IS NULL))
);
COMMENT ON TABLE connetto_settlements IS 'Settled writes, each answering a redelivery of the same writer and sequence with its stored outcome.';
COMMENT ON COLUMN connetto_settlements.writer_id IS 'Writer whose write settled.';
COMMENT ON COLUMN connetto_settlements.seq IS 'Positive sequence of the write within its writer.';
COMMENT ON COLUMN connetto_settlements.entry_hash IS '32-byte chain hash of the settled entry.';
COMMENT ON COLUMN connetto_settlements.previous_hash IS '32-byte chain hash the entry was hashed under.';
COMMENT ON COLUMN connetto_settlements.outcome IS 'Answer the server gave the write.';
COMMENT ON COLUMN connetto_settlements.detail IS 'JSON object detailing a rejection or a conflict, `NULL` for an applied write.';
COMMENT ON COLUMN connetto_settlements.path IS 'Delivery path that settled the write.';
COMMENT ON COLUMN connetto_settlements.settled_at IS 'Settlement time, defaulting to the current transaction time.';
ALTER TABLE connetto_settlements REPLICA IDENTITY FULL;
ALTER TABLE connetto_settlements OWNER TO connetto_layer_owner;
ALTER TABLE connetto_settlements ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_settlements FORCE ROW LEVEL SECURITY;

CREATE TABLE connetto_session_writers (
  session_id UUID NOT NULL,
  writer_id BIGINT NOT NULL REFERENCES connetto_writers(id) ON DELETE CASCADE,
  first_seq BIGINT NOT NULL CHECK (first_seq > 0),
  bound_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (session_id, writer_id)
);
COMMENT ON TABLE connetto_session_writers IS 'Login sessions that bound a writer, kept independently of the session''s lifetime.';
COMMENT ON COLUMN connetto_session_writers.session_id IS 'Login session that bound the writer.';
COMMENT ON COLUMN connetto_session_writers.writer_id IS 'Writer the session bound.';
COMMENT ON COLUMN connetto_session_writers.first_seq IS 'Writer frontier plus one at the session''s first bind.';
COMMENT ON COLUMN connetto_session_writers.bound_at IS 'Time of the session''s first bind, defaulting to the current transaction time.';
-- Supports cascading writer deletion.
CREATE INDEX ON connetto_session_writers(writer_id);
ALTER TABLE connetto_session_writers OWNER TO connetto_layer_owner;
ALTER TABLE connetto_session_writers ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_session_writers FORCE ROW LEVEL SECURITY;

CREATE TABLE connetto_courier_notices (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id UUID NOT NULL,
  courier_user_id UUID NOT NULL,
  device_key BYTEA NOT NULL CHECK (octet_length(device_key) = 32),
  seq BIGINT NOT NULL CHECK (seq > 0),
  outcome connetto_settle_outcome NOT NULL,
  detail JSONB CHECK (jsonb_typeof(detail) = 'object'),
  CHECK ((outcome = 'applied'::connetto_settle_outcome) = (detail IS NULL))
);
COMMENT ON TABLE connetto_courier_notices IS 'Outcomes of couriered writes awaiting acknowledgement by their author.';
COMMENT ON COLUMN connetto_courier_notices.id IS 'Database-generated notice identifier.';
COMMENT ON COLUMN connetto_courier_notices.user_id IS 'Author of the couriered write.';
COMMENT ON COLUMN connetto_courier_notices.courier_user_id IS 'Account that couriered the write.';
COMMENT ON COLUMN connetto_courier_notices.device_key IS '32-byte identifier of the author''s device key.';
COMMENT ON COLUMN connetto_courier_notices.seq IS 'Positive sequence of the couriered write.';
COMMENT ON COLUMN connetto_courier_notices.outcome IS 'Answer the server gave the couriered write.';
COMMENT ON COLUMN connetto_courier_notices.detail IS 'JSON object detailing a rejection or a conflict, `NULL` for an applied write.';
-- Supports reading an author's pending notices.
CREATE INDEX ON connetto_courier_notices(user_id);
ALTER TABLE connetto_courier_notices OWNER TO connetto_layer_owner;
ALTER TABLE connetto_courier_notices ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_courier_notices FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE connetto_writers, connetto_settlements, connetto_session_writers, connetto_courier_notices
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
REVOKE ALL ON SEQUENCE connetto_writers_id_seq, connetto_courier_notices_id_seq
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, identity_writer, app_registrar,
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
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
REVOKE ALL ON SEQUENCE connetto_sync_events_id_seq
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, identity_writer, app_registrar,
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

-- Change kinds recorded in the reconnect log.
CREATE TYPE connetto_change_op AS ENUM ('insert', 'update', 'delete', 'truncate', 'refused', 'rules');

-- Causes that retire a waking query.
CREATE TYPE connetto_retirement_cause AS ENUM (
  'context', 'feed_gap', 'denied', 'operator', 'engine', 'table_refused', 'policies_changed', 'released', 'replaced', 'kept'
);

CREATE TABLE connetto_oplog_entries (
  major BIGINT NOT NULL CHECK (major > 0),
  commit_lsn BIGINT NOT NULL,
  xid BIGINT NOT NULL,
  ordinal BIGINT NOT NULL,
  table_name TEXT NOT NULL CHECK (table_name <> '' AND length(table_name) <= 127),
  op connetto_change_op NOT NULL,
  pk BYTEA NOT NULL,
  is_tombstone BOOLEAN NOT NULL,
  event BYTEA NOT NULL,
  payload BYTEA NOT NULL,
  appended_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (major, commit_lsn, xid, ordinal)
) PARTITION BY LIST (major);
COMMENT ON TABLE connetto_oplog_entries IS 'Reconnect log of each schema major, partitioned by major.';
COMMENT ON COLUMN connetto_oplog_entries.major IS 'Schema major whose server appended the entry.';
COMMENT ON COLUMN connetto_oplog_entries.commit_lsn IS 'Commit position of the entry''s transaction.';
COMMENT ON COLUMN connetto_oplog_entries.xid IS 'Transaction identifier of the entry.';
COMMENT ON COLUMN connetto_oplog_entries.ordinal IS 'Position of the entry within its transaction.';
COMMENT ON COLUMN connetto_oplog_entries.table_name IS 'Table the entry changed.';
COMMENT ON COLUMN connetto_oplog_entries.op IS 'Change kind of the entry.';
COMMENT ON COLUMN connetto_oplog_entries.pk IS 'Encoded primary key of the changed row.';
COMMENT ON COLUMN connetto_oplog_entries.is_tombstone IS 'Whether the entry deletes its row.';
COMMENT ON COLUMN connetto_oplog_entries.event IS 'Encoded change event.';
COMMENT ON COLUMN connetto_oplog_entries.payload IS 'Encoded row payload.';
COMMENT ON COLUMN connetto_oplog_entries.appended_at IS 'Append time, defaulting to the current transaction time.';
-- Supports reading a major's entries by transaction.
CREATE INDEX ON connetto_oplog_entries(major, xid);

CREATE TABLE connetto_oplog_commits (
  major BIGINT PRIMARY KEY CHECK (major > 0),
  commit_lsn BIGINT NOT NULL,
  xid BIGINT NOT NULL,
  end_lsn BIGINT NOT NULL,
  xid_horizon BIGINT,
  first_receipt BOOLEAN NOT NULL DEFAULT FALSE
) PARTITION BY LIST (major);
COMMENT ON TABLE connetto_oplog_commits IS 'Last commit each major''s server recorded, one row per major.';
COMMENT ON COLUMN connetto_oplog_commits.major IS 'Schema major whose commit is recorded.';
COMMENT ON COLUMN connetto_oplog_commits.commit_lsn IS 'Commit position of the last recorded transaction.';
COMMENT ON COLUMN connetto_oplog_commits.xid IS 'Transaction identifier of the last recorded transaction.';
COMMENT ON COLUMN connetto_oplog_commits.end_lsn IS 'End position of the last recorded transaction.';
COMMENT ON COLUMN connetto_oplog_commits.xid_horizon IS 'Transaction identifier below which the transaction index is truncated.';
COMMENT ON COLUMN connetto_oplog_commits.first_receipt IS 'Whether the waking-query engine has stored its first receipt for the major.';

CREATE TABLE connetto_oplog_xids (
  major BIGINT NOT NULL CHECK (major > 0),
  xid BIGINT NOT NULL,
  commit_lsn BIGINT NOT NULL,
  PRIMARY KEY (major, xid)
) PARTITION BY LIST (major);
COMMENT ON TABLE connetto_oplog_xids IS 'Commit positions of recorded transactions, by major.';
COMMENT ON COLUMN connetto_oplog_xids.major IS 'Schema major whose transaction is indexed.';
COMMENT ON COLUMN connetto_oplog_xids.xid IS 'Transaction identifier.';
COMMENT ON COLUMN connetto_oplog_xids.commit_lsn IS 'Commit position of the transaction.';
-- Supports truncating a major's transaction index by commit position.
CREATE INDEX ON connetto_oplog_xids(major, commit_lsn);

CREATE TABLE connetto_oplog_refusals (
  major BIGINT NOT NULL CHECK (major > 0),
  table_name TEXT NOT NULL CHECK (table_name <> '' AND length(table_name) <= 127),
  PRIMARY KEY (major, table_name)
) PARTITION BY LIST (major);
COMMENT ON TABLE connetto_oplog_refusals IS 'Tables each major''s server refused to follow.';
COMMENT ON COLUMN connetto_oplog_refusals.major IS 'Schema major whose server refused the table.';
COMMENT ON COLUMN connetto_oplog_refusals.table_name IS 'Refused table.';

CREATE TABLE connetto_oplog_rules (
  major BIGINT NOT NULL CHECK (major > 0),
  table_name TEXT NOT NULL CHECK (table_name <> '' AND length(table_name) <= 127),
  fingerprint TEXT NOT NULL CHECK (fingerprint <> '' AND length(fingerprint) <= 256),
  PRIMARY KEY (major, table_name)
) PARTITION BY LIST (major);
COMMENT ON TABLE connetto_oplog_rules IS 'Rule fingerprints each major''s server followed, by table.';
COMMENT ON COLUMN connetto_oplog_rules.major IS 'Schema major whose server followed the rules.';
COMMENT ON COLUMN connetto_oplog_rules.table_name IS 'Table the rules govern.';
COMMENT ON COLUMN connetto_oplog_rules.fingerprint IS 'Fingerprint of the followed rules.';

CREATE TABLE connetto_durable_receipts (
  major BIGINT PRIMARY KEY CHECK (major > 0),
  revision BIGINT NOT NULL CHECK (revision >= 0),
  commit_lsn BIGINT NOT NULL,
  xid BIGINT NOT NULL,
  checkpoint BYTEA NOT NULL,
  operation JSONB,
  source BYTEA NOT NULL,
  authority BYTEA NOT NULL
) PARTITION BY LIST (major);
COMMENT ON TABLE connetto_durable_receipts IS 'Current receipt of each major''s waking-query engine, one row per major.';
COMMENT ON COLUMN connetto_durable_receipts.major IS 'Schema major whose engine stored the receipt.';
COMMENT ON COLUMN connetto_durable_receipts.revision IS 'Revision the next receipt replaces.';
COMMENT ON COLUMN connetto_durable_receipts.commit_lsn IS 'Commit position of the receipt''s boundary.';
COMMENT ON COLUMN connetto_durable_receipts.xid IS 'Transaction identifier of the receipt''s boundary, zero before a commit.';
COMMENT ON COLUMN connetto_durable_receipts.checkpoint IS 'Encoded engine state.';
COMMENT ON COLUMN connetto_durable_receipts.operation IS 'Operation the receipt stored, or `NULL` for an installed engine.';
COMMENT ON COLUMN connetto_durable_receipts.source IS 'Source generation the engine follows.';
COMMENT ON COLUMN connetto_durable_receipts.authority IS 'Authority revision the engine judges by.';

CREATE TABLE connetto_durable_instances (
  major BIGINT NOT NULL CHECK (major > 0),
  instance BIGINT NOT NULL,
  owner UUID NOT NULL,
  name TEXT NOT NULL CHECK (name <> '' AND length(name) <= 256),
  query TEXT NOT NULL CHECK (query <> '' AND length(query) <= 65536),
  binds JSONB NOT NULL,
  alert JSONB NOT NULL,
  tables TEXT[] NOT NULL,
  registered_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (major, instance)
) PARTITION BY LIST (major);
COMMENT ON TABLE connetto_durable_instances IS 'Waking queries each major''s engine admitted, live or retired.';
COMMENT ON COLUMN connetto_durable_instances.major IS 'Schema major whose engine admitted the query.';
COMMENT ON COLUMN connetto_durable_instances.instance IS 'Engine instance identifier.';
COMMENT ON COLUMN connetto_durable_instances.owner IS 'Session that registered the query.';
COMMENT ON COLUMN connetto_durable_instances.name IS 'Declared name of the query.';
COMMENT ON COLUMN connetto_durable_instances.query IS 'Declared SQL of the query.';
COMMENT ON COLUMN connetto_durable_instances.binds IS 'Declared bind values of the query.';
COMMENT ON COLUMN connetto_durable_instances.alert IS 'Declared alert of the query.';
COMMENT ON COLUMN connetto_durable_instances.tables IS 'Tables the query reads under its owner''s policies.';
COMMENT ON COLUMN connetto_durable_instances.registered_at IS 'Admission time, defaulting to the current transaction time.';
-- Supports finding a session's declared query by name and binds.
CREATE INDEX ON connetto_durable_instances(major, owner, name, binds);

CREATE TABLE connetto_durable_retirements (
  major BIGINT NOT NULL CHECK (major > 0),
  instance BIGINT NOT NULL,
  retired_at TIMESTAMPTZ NOT NULL,
  cause connetto_retirement_cause NOT NULL,
  PRIMARY KEY (major, instance),
  FOREIGN KEY (major, instance) REFERENCES connetto_durable_instances (major, instance) ON DELETE CASCADE
) PARTITION BY LIST (major);
COMMENT ON TABLE connetto_durable_retirements IS 'Retirement of an admitted waking query.';
COMMENT ON COLUMN connetto_durable_retirements.major IS 'Schema major whose engine retired the query.';
COMMENT ON COLUMN connetto_durable_retirements.instance IS 'Engine instance identifier.';
COMMENT ON COLUMN connetto_durable_retirements.retired_at IS 'Retirement time stamped by the database.';
COMMENT ON COLUMN connetto_durable_retirements.cause IS 'Cause that retired the query.';

CREATE TABLE connetto_durable_unread_changes (
  major BIGINT NOT NULL CHECK (major > 0),
  instance BIGINT NOT NULL,
  commit_lsn BIGINT NOT NULL,
  xid BIGINT NOT NULL,
  PRIMARY KEY (major, instance),
  FOREIGN KEY (major, instance) REFERENCES connetto_durable_instances (major, instance) ON DELETE CASCADE
) PARTITION BY LIST (major);
COMMENT ON TABLE connetto_durable_unread_changes IS 'Newest unacknowledged answer change of each live waking query.';
COMMENT ON COLUMN connetto_durable_unread_changes.major IS 'Schema major whose engine recorded the change.';
COMMENT ON COLUMN connetto_durable_unread_changes.instance IS 'Engine instance identifier.';
COMMENT ON COLUMN connetto_durable_unread_changes.commit_lsn IS 'Commit position of the change.';
COMMENT ON COLUMN connetto_durable_unread_changes.xid IS 'Transaction identifier of the change.';

CREATE TABLE connetto_durable_notified_changes (
  major BIGINT NOT NULL CHECK (major > 0),
  instance BIGINT NOT NULL,
  notified_lsn BIGINT NOT NULL,
  notified_xid BIGINT NOT NULL,
  PRIMARY KEY (major, instance),
  FOREIGN KEY (major, instance) REFERENCES connetto_durable_unread_changes (major, instance) ON DELETE CASCADE
) PARTITION BY LIST (major);
COMMENT ON TABLE connetto_durable_notified_changes IS 'Newest change of each unread waking query whose wake the server handed to its push senders.';
COMMENT ON COLUMN connetto_durable_notified_changes.major IS 'Schema major whose server handed over the wake.';
COMMENT ON COLUMN connetto_durable_notified_changes.instance IS 'Engine instance identifier.';
COMMENT ON COLUMN connetto_durable_notified_changes.notified_lsn IS 'Commit position of the notified change.';
COMMENT ON COLUMN connetto_durable_notified_changes.notified_xid IS 'Transaction identifier of the notified change.';

CREATE TABLE connetto_durable_failures (
  major BIGINT NOT NULL CHECK (major > 0),
  instance BIGINT NOT NULL,
  at_lsn BIGINT NOT NULL,
  at_xid BIGINT NOT NULL,
  last_valid_lsn BIGINT NOT NULL,
  last_valid_xid BIGINT NOT NULL,
  cause JSONB NOT NULL,
  PRIMARY KEY (major, instance),
  FOREIGN KEY (major, instance) REFERENCES connetto_durable_instances (major, instance) ON DELETE CASCADE
) PARTITION BY LIST (major);
COMMENT ON TABLE connetto_durable_failures IS 'Failure that ended a waking query''s wake guarantee.';
COMMENT ON COLUMN connetto_durable_failures.major IS 'Schema major whose engine recorded the failure.';
COMMENT ON COLUMN connetto_durable_failures.instance IS 'Engine instance identifier.';
COMMENT ON COLUMN connetto_durable_failures.at_lsn IS 'Commit position of the failing transaction.';
COMMENT ON COLUMN connetto_durable_failures.at_xid IS 'Transaction identifier of the failing transaction.';
COMMENT ON COLUMN connetto_durable_failures.last_valid_lsn IS 'Commit position of the last boundary the query answered exactly.';
COMMENT ON COLUMN connetto_durable_failures.last_valid_xid IS 'Transaction identifier of the last boundary the query answered exactly.';
COMMENT ON COLUMN connetto_durable_failures.cause IS 'Encoded failure cause.';

ALTER TABLE connetto_oplog_entries OWNER TO connetto_layer_owner;
ALTER TABLE connetto_oplog_commits OWNER TO connetto_layer_owner;
ALTER TABLE connetto_oplog_xids OWNER TO connetto_layer_owner;
ALTER TABLE connetto_oplog_refusals OWNER TO connetto_layer_owner;
ALTER TABLE connetto_oplog_rules OWNER TO connetto_layer_owner;
ALTER TABLE connetto_durable_receipts OWNER TO connetto_layer_owner;
ALTER TABLE connetto_durable_instances OWNER TO connetto_layer_owner;
ALTER TABLE connetto_durable_retirements OWNER TO connetto_layer_owner;
ALTER TABLE connetto_durable_unread_changes OWNER TO connetto_layer_owner;
ALTER TABLE connetto_durable_notified_changes OWNER TO connetto_layer_owner;
ALTER TABLE connetto_durable_failures OWNER TO connetto_layer_owner;
ALTER TABLE connetto_oplog_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_oplog_entries FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_oplog_commits ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_oplog_commits FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_oplog_xids ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_oplog_xids FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_oplog_refusals ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_oplog_refusals FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_oplog_rules ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_oplog_rules FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_durable_receipts ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_durable_receipts FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_durable_instances ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_durable_instances FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_durable_retirements ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_durable_retirements FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_durable_unread_changes ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_durable_unread_changes FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_durable_notified_changes ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_durable_notified_changes FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_durable_failures ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_durable_failures FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE connetto_oplog_entries, connetto_oplog_commits, connetto_oplog_xids, connetto_oplog_refusals, connetto_oplog_rules,
  connetto_durable_receipts, connetto_durable_instances, connetto_durable_retirements, connetto_durable_unread_changes, connetto_durable_notified_changes,
  connetto_durable_failures
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
GRANT SELECT, INSERT (major, commit_lsn, xid, ordinal, table_name, op, pk, is_tombstone, event, payload), DELETE
  ON connetto_oplog_entries TO connetto_log_service;
GRANT SELECT, INSERT, UPDATE (commit_lsn, xid, end_lsn, xid_horizon, first_receipt) ON connetto_oplog_commits TO connetto_log_service;
GRANT SELECT, INSERT, UPDATE (commit_lsn), DELETE ON connetto_oplog_xids TO connetto_log_service;
GRANT SELECT, INSERT, DELETE ON connetto_oplog_refusals TO connetto_log_service;
GRANT SELECT, INSERT, UPDATE (fingerprint) ON connetto_oplog_rules TO connetto_log_service;
GRANT SELECT, INSERT, UPDATE (revision, commit_lsn, xid, checkpoint, operation, source, authority)
  ON connetto_durable_receipts TO connetto_log_service;
GRANT SELECT, INSERT (major, instance, owner, name, query, binds, alert, tables), UPDATE (tables)
  ON connetto_durable_instances TO connetto_log_service;
GRANT SELECT, INSERT (major, instance, cause), UPDATE (cause) ON connetto_durable_retirements TO connetto_log_service;
GRANT SELECT, INSERT, UPDATE (commit_lsn, xid), DELETE ON connetto_durable_unread_changes TO connetto_log_service;
GRANT SELECT, INSERT, UPDATE (notified_lsn, notified_xid) ON connetto_durable_notified_changes TO connetto_log_service;
GRANT SELECT, INSERT, DELETE ON connetto_durable_failures TO connetto_log_service;
CREATE POLICY connetto_oplog_entries_log_service ON connetto_oplog_entries TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_oplog_commits_log_service ON connetto_oplog_commits TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_oplog_xids_log_service ON connetto_oplog_xids TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_oplog_refusals_log_service ON connetto_oplog_refusals TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_oplog_rules_log_service ON connetto_oplog_rules TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_durable_receipts_log_service ON connetto_durable_receipts TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_durable_instances_log_service ON connetto_durable_instances TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_durable_retirements_log_service ON connetto_durable_retirements TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_durable_unread_changes_log_service ON connetto_durable_unread_changes TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_durable_notified_changes_log_service ON connetto_durable_notified_changes TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_durable_failures_log_service ON connetto_durable_failures TO connetto_log_service USING (true) WITH CHECK (true);

-- Stamps a waking query's retirement time with the database clock.
CREATE FUNCTION public.connetto_durable_retirements_stamp_retirement() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  NEW.retired_at := now();
  RETURN NEW;
END
$$;
ALTER FUNCTION public.connetto_durable_retirements_stamp_retirement() OWNER TO connetto_layer_owner;
REVOKE ALL ON FUNCTION public.connetto_durable_retirements_stamp_retirement() FROM PUBLIC;
-- Setting a query's retirement cause stores the database's time beside it.
CREATE TRIGGER connetto_durable_retirements_stamp_retirement BEFORE INSERT OR UPDATE OF cause ON connetto_durable_retirements
  FOR EACH ROW EXECUTE FUNCTION public.connetto_durable_retirements_stamp_retirement();

CREATE POLICY connetto_epoch_platform_user_block ON connetto_epoch AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_epoch_bot_read ON connetto_epoch AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_epoch', 'read'::authz.list_verb)));

CREATE POLICY connetto_epoch_bot_insert ON connetto_epoch AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_epoch', 'insert'::authz.list_verb)));

CREATE POLICY connetto_epoch_bot_update ON connetto_epoch AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_epoch', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_epoch', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_epoch', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_epoch', 'read'::authz.list_verb)));

CREATE POLICY connetto_epoch_bot_delete ON connetto_epoch AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_epoch', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_epoch', 'read'::authz.list_verb)));

CREATE POLICY connetto_epoch_bot_block ON connetto_epoch AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_epoch_delegated_consent ON connetto_epoch AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_policy_changes_platform_user_block ON connetto_policy_changes AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_policy_changes_bot_read ON connetto_policy_changes AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_policy_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_policy_changes_bot_insert ON connetto_policy_changes AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_policy_changes', 'insert'::authz.list_verb)));

CREATE POLICY connetto_policy_changes_bot_update ON connetto_policy_changes AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_policy_changes', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_policy_changes', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_policy_changes', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_policy_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_policy_changes_bot_delete ON connetto_policy_changes AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_policy_changes', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_policy_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_policy_changes_bot_block ON connetto_policy_changes AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_policy_changes_delegated_consent ON connetto_policy_changes AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_writers_platform_user_block ON connetto_writers AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_writers_bot_read ON connetto_writers AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_writers', 'read'::authz.list_verb)));

CREATE POLICY connetto_writers_bot_insert ON connetto_writers AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_writers', 'insert'::authz.list_verb)));

CREATE POLICY connetto_writers_bot_update ON connetto_writers AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_writers', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_writers', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_writers', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_writers', 'read'::authz.list_verb)));

CREATE POLICY connetto_writers_bot_delete ON connetto_writers AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_writers', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_writers', 'read'::authz.list_verb)));

CREATE POLICY connetto_writers_bot_block ON connetto_writers AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_writers_delegated_consent ON connetto_writers AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_settlements_platform_user_block ON connetto_settlements AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_settlements_bot_read ON connetto_settlements AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_settlements', 'read'::authz.list_verb)));

CREATE POLICY connetto_settlements_bot_insert ON connetto_settlements AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_settlements', 'insert'::authz.list_verb)));

CREATE POLICY connetto_settlements_bot_update ON connetto_settlements AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_settlements', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_settlements', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_settlements', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_settlements', 'read'::authz.list_verb)));

CREATE POLICY connetto_settlements_bot_delete ON connetto_settlements AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_settlements', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_settlements', 'read'::authz.list_verb)));

CREATE POLICY connetto_settlements_bot_block ON connetto_settlements AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_settlements_delegated_consent ON connetto_settlements AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_session_writers_platform_user_block ON connetto_session_writers AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_session_writers_bot_read ON connetto_session_writers AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_session_writers', 'read'::authz.list_verb)));

CREATE POLICY connetto_session_writers_bot_insert ON connetto_session_writers AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_session_writers', 'insert'::authz.list_verb)));

CREATE POLICY connetto_session_writers_bot_update ON connetto_session_writers AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_session_writers', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_session_writers', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_session_writers', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_session_writers', 'read'::authz.list_verb)));

CREATE POLICY connetto_session_writers_bot_delete ON connetto_session_writers AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_session_writers', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_session_writers', 'read'::authz.list_verb)));

CREATE POLICY connetto_session_writers_bot_block ON connetto_session_writers AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_session_writers_delegated_consent ON connetto_session_writers AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_courier_notices_platform_user_block ON connetto_courier_notices AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_courier_notices_bot_read ON connetto_courier_notices AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_courier_notices', 'read'::authz.list_verb)));

CREATE POLICY connetto_courier_notices_bot_insert ON connetto_courier_notices AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_courier_notices', 'insert'::authz.list_verb)));

CREATE POLICY connetto_courier_notices_bot_update ON connetto_courier_notices AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_courier_notices', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_courier_notices', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_courier_notices', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_courier_notices', 'read'::authz.list_verb)));

CREATE POLICY connetto_courier_notices_bot_delete ON connetto_courier_notices AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_courier_notices', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_courier_notices', 'read'::authz.list_verb)));

CREATE POLICY connetto_courier_notices_bot_block ON connetto_courier_notices AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_courier_notices_delegated_consent ON connetto_courier_notices AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_sync_events_platform_user_block ON connetto_sync_events AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_sync_events_bot_read ON connetto_sync_events AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_sync_events', 'read'::authz.list_verb)));

CREATE POLICY connetto_sync_events_bot_insert ON connetto_sync_events AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_sync_events', 'insert'::authz.list_verb)));

CREATE POLICY connetto_sync_events_bot_update ON connetto_sync_events AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_sync_events', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_events', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_sync_events', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_events', 'read'::authz.list_verb)));

CREATE POLICY connetto_sync_events_bot_delete ON connetto_sync_events AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_sync_events', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_events', 'read'::authz.list_verb)));

CREATE POLICY connetto_sync_events_bot_block ON connetto_sync_events AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_sync_events_delegated_consent ON connetto_sync_events AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_sync_event_writes_platform_user_block ON connetto_sync_event_writes AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_sync_event_writes_bot_read ON connetto_sync_event_writes AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_sync_event_writes', 'read'::authz.list_verb)));

CREATE POLICY connetto_sync_event_writes_bot_insert ON connetto_sync_event_writes AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_sync_event_writes', 'insert'::authz.list_verb)));

CREATE POLICY connetto_sync_event_writes_bot_update ON connetto_sync_event_writes AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_sync_event_writes', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_event_writes', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_sync_event_writes', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_event_writes', 'read'::authz.list_verb)));

CREATE POLICY connetto_sync_event_writes_bot_delete ON connetto_sync_event_writes AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_sync_event_writes', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_event_writes', 'read'::authz.list_verb)));

CREATE POLICY connetto_sync_event_writes_bot_block ON connetto_sync_event_writes AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_sync_event_writes_delegated_consent ON connetto_sync_event_writes AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_sync_event_downloads_platform_user_block ON connetto_sync_event_downloads AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_sync_event_downloads_bot_read ON connetto_sync_event_downloads AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_sync_event_downloads', 'read'::authz.list_verb)));

CREATE POLICY connetto_sync_event_downloads_bot_insert ON connetto_sync_event_downloads AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_sync_event_downloads', 'insert'::authz.list_verb)));

CREATE POLICY connetto_sync_event_downloads_bot_update ON connetto_sync_event_downloads AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_sync_event_downloads', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_event_downloads', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_sync_event_downloads', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_event_downloads', 'read'::authz.list_verb)));

CREATE POLICY connetto_sync_event_downloads_bot_delete ON connetto_sync_event_downloads AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_sync_event_downloads', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_event_downloads', 'read'::authz.list_verb)));

CREATE POLICY connetto_sync_event_downloads_bot_block ON connetto_sync_event_downloads AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_sync_event_downloads_delegated_consent ON connetto_sync_event_downloads AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_durable_retirements_platform_user_block ON connetto_durable_retirements AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_durable_retirements_bot_read ON connetto_durable_retirements AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_retirements', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_retirements_bot_insert ON connetto_durable_retirements AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_retirements', 'insert'::authz.list_verb)));

CREATE POLICY connetto_durable_retirements_bot_update ON connetto_durable_retirements AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_retirements', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_retirements', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_retirements', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_retirements', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_retirements_bot_delete ON connetto_durable_retirements AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_retirements', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_retirements', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_retirements_bot_block ON connetto_durable_retirements AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_durable_retirements_delegated_consent ON connetto_durable_retirements AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_oplog_entries_platform_user_block ON connetto_oplog_entries AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_oplog_entries_bot_read ON connetto_oplog_entries AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_entries', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_entries_bot_insert ON connetto_oplog_entries AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_entries', 'insert'::authz.list_verb)));

CREATE POLICY connetto_oplog_entries_bot_update ON connetto_oplog_entries AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_entries', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_entries', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_entries', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_entries', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_entries_bot_delete ON connetto_oplog_entries AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_entries', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_entries', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_entries_bot_block ON connetto_oplog_entries AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_oplog_entries_delegated_consent ON connetto_oplog_entries AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_oplog_commits_platform_user_block ON connetto_oplog_commits AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_oplog_commits_bot_read ON connetto_oplog_commits AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_commits', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_commits_bot_insert ON connetto_oplog_commits AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_commits', 'insert'::authz.list_verb)));

CREATE POLICY connetto_oplog_commits_bot_update ON connetto_oplog_commits AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_commits', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_commits', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_commits', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_commits', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_commits_bot_delete ON connetto_oplog_commits AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_commits', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_commits', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_commits_bot_block ON connetto_oplog_commits AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_oplog_commits_delegated_consent ON connetto_oplog_commits AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_oplog_xids_platform_user_block ON connetto_oplog_xids AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_oplog_xids_bot_read ON connetto_oplog_xids AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_xids', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_xids_bot_insert ON connetto_oplog_xids AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_xids', 'insert'::authz.list_verb)));

CREATE POLICY connetto_oplog_xids_bot_update ON connetto_oplog_xids AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_xids', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_xids', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_xids', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_xids', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_xids_bot_delete ON connetto_oplog_xids AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_xids', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_xids', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_xids_bot_block ON connetto_oplog_xids AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_oplog_xids_delegated_consent ON connetto_oplog_xids AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_oplog_refusals_platform_user_block ON connetto_oplog_refusals AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_oplog_refusals_bot_read ON connetto_oplog_refusals AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_refusals', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_refusals_bot_insert ON connetto_oplog_refusals AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_refusals', 'insert'::authz.list_verb)));

CREATE POLICY connetto_oplog_refusals_bot_update ON connetto_oplog_refusals AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_refusals', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_refusals', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_refusals', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_refusals', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_refusals_bot_delete ON connetto_oplog_refusals AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_refusals', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_refusals', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_refusals_bot_block ON connetto_oplog_refusals AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_oplog_refusals_delegated_consent ON connetto_oplog_refusals AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_oplog_rules_platform_user_block ON connetto_oplog_rules AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_oplog_rules_bot_read ON connetto_oplog_rules AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_rules', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_rules_bot_insert ON connetto_oplog_rules AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_rules', 'insert'::authz.list_verb)));

CREATE POLICY connetto_oplog_rules_bot_update ON connetto_oplog_rules AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_rules', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_rules', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_rules', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_rules', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_rules_bot_delete ON connetto_oplog_rules AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_oplog_rules', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_rules', 'read'::authz.list_verb)));

CREATE POLICY connetto_oplog_rules_bot_block ON connetto_oplog_rules AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_oplog_rules_delegated_consent ON connetto_oplog_rules AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_durable_receipts_platform_user_block ON connetto_durable_receipts AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_durable_receipts_bot_read ON connetto_durable_receipts AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_receipts', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_receipts_bot_insert ON connetto_durable_receipts AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_receipts', 'insert'::authz.list_verb)));

CREATE POLICY connetto_durable_receipts_bot_update ON connetto_durable_receipts AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_receipts', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_receipts', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_receipts', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_receipts', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_receipts_bot_delete ON connetto_durable_receipts AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_receipts', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_receipts', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_receipts_bot_block ON connetto_durable_receipts AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_durable_receipts_delegated_consent ON connetto_durable_receipts AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_durable_instances_platform_user_block ON connetto_durable_instances AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_durable_instances_bot_read ON connetto_durable_instances AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_instances', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_instances_bot_insert ON connetto_durable_instances AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_instances', 'insert'::authz.list_verb)));

CREATE POLICY connetto_durable_instances_bot_update ON connetto_durable_instances AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_instances', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_instances', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_instances', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_instances', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_instances_bot_delete ON connetto_durable_instances AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_instances', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_instances', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_instances_bot_block ON connetto_durable_instances AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_durable_instances_delegated_consent ON connetto_durable_instances AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_durable_unread_changes_platform_user_block ON connetto_durable_unread_changes AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_durable_unread_changes_bot_read ON connetto_durable_unread_changes AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_unread_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_unread_changes_bot_insert ON connetto_durable_unread_changes AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_unread_changes', 'insert'::authz.list_verb)));

CREATE POLICY connetto_durable_unread_changes_bot_update ON connetto_durable_unread_changes AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_unread_changes', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_unread_changes', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_unread_changes', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_unread_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_unread_changes_bot_delete ON connetto_durable_unread_changes AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_unread_changes', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_unread_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_unread_changes_bot_block ON connetto_durable_unread_changes AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_durable_unread_changes_delegated_consent ON connetto_durable_unread_changes AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_durable_notified_changes_platform_user_block ON connetto_durable_notified_changes AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_durable_notified_changes_bot_read ON connetto_durable_notified_changes AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_notified_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_notified_changes_bot_insert ON connetto_durable_notified_changes AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_notified_changes', 'insert'::authz.list_verb)));

CREATE POLICY connetto_durable_notified_changes_bot_update ON connetto_durable_notified_changes AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_notified_changes', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_notified_changes', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_notified_changes', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_notified_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_notified_changes_bot_delete ON connetto_durable_notified_changes AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_notified_changes', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_notified_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_notified_changes_bot_block ON connetto_durable_notified_changes AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_durable_notified_changes_delegated_consent ON connetto_durable_notified_changes AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_durable_failures_platform_user_block ON connetto_durable_failures AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_durable_failures_bot_read ON connetto_durable_failures AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_failures', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_failures_bot_insert ON connetto_durable_failures AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_failures', 'insert'::authz.list_verb)));

CREATE POLICY connetto_durable_failures_bot_update ON connetto_durable_failures AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_failures', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_failures', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_failures', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_failures', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_failures_bot_delete ON connetto_durable_failures AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_failures', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_failures', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_failures_bot_block ON connetto_durable_failures AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_durable_failures_delegated_consent ON connetto_durable_failures AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

-- Lifecycle of a stored chunk, `pending` until written, `stored` once durable, `deleting` once the sweep reclaims it.
CREATE TYPE connetto_chunk_state AS ENUM ('pending', 'stored', 'deleting');

CREATE TABLE connetto_file_manifests (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  file_id BYTEA NOT NULL CHECK (octet_length(file_id) = 32),
  total_len BIGINT NOT NULL,
  accepted_len BIGINT NOT NULL DEFAULT 0 CHECK (accepted_len >= 0),
  committed BOOLEAN NOT NULL DEFAULT false,
  lost BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  uploader_user_id UUID,
  uploader_share_link_namespace_id UUID,
  uploader_share_link_id UUID,
  uploader_installation_namespace_id UUID,
  uploader_installation_id UUID,
  uploader_key UUID,
  carried_by_user_id UUID,
  CHECK ((uploader_share_link_namespace_id IS NULL) = (uploader_share_link_id IS NULL)),
  CHECK ((uploader_installation_namespace_id IS NULL) = (uploader_installation_id IS NULL)),
  CHECK ((uploader_user_id IS NOT NULL AND uploader_share_link_id IS NULL AND uploader_installation_id IS NULL)
    OR (uploader_user_id IS NULL AND uploader_share_link_id IS NOT NULL AND uploader_installation_id IS NULL)
    OR (uploader_user_id IS NULL AND uploader_share_link_id IS NULL AND uploader_installation_id IS NOT NULL)),
  CHECK (accepted_len <= total_len)
);
COMMENT ON TABLE connetto_file_manifests IS 'One upload of a file by one uploader, a user, a share link or an installation.';
COMMENT ON COLUMN connetto_file_manifests.id IS 'Database-generated manifest number.';
COMMENT ON COLUMN connetto_file_manifests.file_id IS '32-byte content identity of the file.';
COMMENT ON COLUMN connetto_file_manifests.total_len IS 'Declared size of the file in bytes.';
COMMENT ON COLUMN connetto_file_manifests.accepted_len IS 'Bytes the server accepted for this upload so far.';
COMMENT ON COLUMN connetto_file_manifests.committed IS 'Whether the upload completed and its file is servable.';
COMMENT ON COLUMN connetto_file_manifests.lost IS 'Whether the store lost chunks this upload names, until a new upload restores them.';
COMMENT ON COLUMN connetto_file_manifests.created_at IS 'Declaration time, stamped by the database.';
COMMENT ON COLUMN connetto_file_manifests.uploader_user_id IS 'User who uploaded the file, exclusive with the share link and the installation.';
COMMENT ON COLUMN connetto_file_manifests.uploader_share_link_namespace_id IS 'Namespace of the share link the file was uploaded under.';
COMMENT ON COLUMN connetto_file_manifests.uploader_share_link_id IS 'Share link the file was uploaded under, within its namespace.';
COMMENT ON COLUMN connetto_file_manifests.uploader_installation_namespace_id IS 'Namespace of the installation that uploaded the file.';
COMMENT ON COLUMN connetto_file_manifests.uploader_installation_id IS 'Installation that uploaded the file, within its namespace.';
COMMENT ON COLUMN connetto_file_manifests.uploader_key IS 'Key of the share link or installation that uploaded the file, matching the key of its attachments.';
COMMENT ON COLUMN connetto_file_manifests.carried_by_user_id IS 'Another account whose device carried the upload for the uploader, `NULL` for the uploader''s own upload.';
-- One upload of a file per uploader.
CREATE UNIQUE INDEX connetto_file_manifests_uploader_key ON connetto_file_manifests (file_id, uploader_user_id,
  uploader_share_link_namespace_id, uploader_share_link_id, uploader_installation_namespace_id, uploader_installation_id) NULLS NOT DISTINCT;
-- Supports the sweep's scan of stale incomplete uploads.
CREATE INDEX connetto_file_manifests_incomplete_created_at ON connetto_file_manifests (created_at) WHERE NOT committed;
-- Supports a user's storage quota and reads of its own uploads.
CREATE INDEX connetto_file_manifests_uploader_user ON connetto_file_manifests (uploader_user_id);
-- Supports a share link's storage quota and reads of its own uploads.
CREATE INDEX connetto_file_manifests_uploader_share_link ON connetto_file_manifests (uploader_share_link_namespace_id, uploader_share_link_id);
-- Supports an installation's storage quota and reads of its own uploads.
CREATE INDEX connetto_file_manifests_uploader_installation ON connetto_file_manifests (uploader_installation_namespace_id, uploader_installation_id);

CREATE TABLE connetto_file_manifest_chunks (
  manifest_id BIGINT NOT NULL REFERENCES connetto_file_manifests(id) ON DELETE CASCADE,
  position BIGINT NOT NULL CHECK (position >= 0),
  chunk_hash BYTEA NOT NULL CHECK (octet_length(chunk_hash) = 32),
  chunk_len BIGINT NOT NULL CHECK (chunk_len > 0),
  stored BOOLEAN NOT NULL DEFAULT false,
  PRIMARY KEY (manifest_id, position)
);
COMMENT ON TABLE connetto_file_manifest_chunks IS 'The ordered chunks of one upload.';
COMMENT ON COLUMN connetto_file_manifest_chunks.manifest_id IS 'Upload the chunk belongs to.';
COMMENT ON COLUMN connetto_file_manifest_chunks.position IS 'Zero-based position of the chunk in the file.';
COMMENT ON COLUMN connetto_file_manifest_chunks.chunk_hash IS '32-byte content hash of the chunk.';
COMMENT ON COLUMN connetto_file_manifest_chunks.chunk_len IS 'Size of the chunk in bytes.';
COMMENT ON COLUMN connetto_file_manifest_chunks.stored IS 'Whether this upload''s copy of the chunk reached the store.';
-- Supports the sweep's search for chunks no upload names.
CREATE INDEX connetto_file_manifest_chunks_chunk_hash ON connetto_file_manifest_chunks (chunk_hash);

CREATE TABLE connetto_file_chunks (
  id BYTEA PRIMARY KEY CHECK (octet_length(id) = 32),
  state connetto_chunk_state NOT NULL
);
COMMENT ON TABLE connetto_file_chunks IS 'Every chunk the store holds or is about to hold or reclaim, keyed by its content hash.';
COMMENT ON COLUMN connetto_file_chunks.id IS '32-byte content hash of the chunk.';
COMMENT ON COLUMN connetto_file_chunks.state IS 'Lifecycle of the chunk in the store.';
-- Supports resuming reclamations at startup.
CREATE INDEX connetto_file_chunks_deleting ON connetto_file_chunks (id) WHERE state = 'deleting'::connetto_chunk_state;

CREATE TABLE connetto_file_traffic_days (
  id DATE PRIMARY KEY,
  served_len BIGINT NOT NULL DEFAULT 0 CHECK (served_len >= 0),
  accepted_len BIGINT NOT NULL DEFAULT 0 CHECK (accepted_len >= 0)
);
COMMENT ON TABLE connetto_file_traffic_days IS 'Bytes the deployment served and accepted on each UTC day.';
COMMENT ON COLUMN connetto_file_traffic_days.id IS 'UTC day the totals cover.';
COMMENT ON COLUMN connetto_file_traffic_days.served_len IS 'Bytes served that day.';
COMMENT ON COLUMN connetto_file_traffic_days.accepted_len IS 'Bytes accepted that day.';

CREATE TABLE connetto_file_principal_keys (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  share_link_namespace_id UUID,
  share_link_id UUID,
  installation_namespace_id UUID,
  installation_id UUID,
  CHECK ((share_link_namespace_id IS NULL) = (share_link_id IS NULL)),
  CHECK ((installation_namespace_id IS NULL) = (installation_id IS NULL)),
  CHECK ((share_link_id IS NULL) <> (installation_id IS NULL)),
  UNIQUE NULLS NOT DISTINCT (share_link_namespace_id, share_link_id, installation_namespace_id, installation_id)
);
COMMENT ON TABLE connetto_file_principal_keys IS 'An opaque key standing for one share link or one installation in the attachments it makes, readable by its principal and the file service.';
COMMENT ON COLUMN connetto_file_principal_keys.id IS 'Key the server generates with the share link or installation.';
COMMENT ON COLUMN connetto_file_principal_keys.share_link_namespace_id IS 'Namespace of the share link the key stands for.';
COMMENT ON COLUMN connetto_file_principal_keys.share_link_id IS 'Share link the key stands for, within its namespace.';
COMMENT ON COLUMN connetto_file_principal_keys.installation_namespace_id IS 'Namespace of the installation the key stands for.';
COMMENT ON COLUMN connetto_file_principal_keys.installation_id IS 'Installation the key stands for, within its namespace.';

CREATE TABLE connetto_file_attachments (
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  resource_namespace_id UUID NOT NULL,
  resource_id UUID NOT NULL,
  resource_kind authz.resource_kind NOT NULL GENERATED ALWAYS AS ('ownable'::authz.resource_kind) STORED,
  file_id BYTEA NOT NULL CHECK (octet_length(file_id) = 32),
  attached_by_user_id UUID,
  attached_by_key UUID,
  PRIMARY KEY (resource_namespace_id, resource_id, file_id),
  FOREIGN KEY (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE
);
COMMENT ON TABLE connetto_file_attachments IS 'A file attached to an ownable resource, readable by whoever reads the resource.';
COMMENT ON COLUMN connetto_file_attachments.organization_namespace_id IS 'Namespace of the organization owning the resource.';
COMMENT ON COLUMN connetto_file_attachments.organization_id IS 'Organization owning the resource, within its namespace.';
COMMENT ON COLUMN connetto_file_attachments.resource_namespace_id IS 'Namespace of the resource the file is attached to.';
COMMENT ON COLUMN connetto_file_attachments.resource_id IS 'Resource the file is attached to, within its namespace.';
COMMENT ON COLUMN connetto_file_attachments.resource_kind IS 'Constant `ownable`, holding attachments to ownable resources.';
COMMENT ON COLUMN connetto_file_attachments.file_id IS '32-byte content identity of the attached file.';
COMMENT ON COLUMN connetto_file_attachments.attached_by_user_id IS 'User who attached the file, `NULL` when a share link or an installation attached it.';
COMMENT ON COLUMN connetto_file_attachments.attached_by_key IS 'Key of the share link or installation that attached the file.';
-- Supports finding the resources a file is attached to.
CREATE INDEX connetto_file_attachments_file_id ON connetto_file_attachments (file_id);

ALTER TABLE connetto_file_manifests OWNER TO connetto_layer_owner;
ALTER TABLE connetto_file_manifest_chunks OWNER TO connetto_layer_owner;
ALTER TABLE connetto_file_chunks OWNER TO connetto_layer_owner;
ALTER TABLE connetto_file_traffic_days OWNER TO connetto_layer_owner;
ALTER TABLE connetto_file_principal_keys OWNER TO connetto_layer_owner;
ALTER TABLE connetto_file_attachments OWNER TO connetto_layer_owner;
ALTER TABLE connetto_file_manifests ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_manifests FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_manifest_chunks ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_manifest_chunks FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_chunks ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_chunks FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_traffic_days ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_traffic_days FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_principal_keys ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_principal_keys FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_attachments ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_file_attachments FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE connetto_file_manifests, connetto_file_manifest_chunks, connetto_file_chunks, connetto_file_traffic_days,
  connetto_file_principal_keys, connetto_file_attachments
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
REVOKE ALL ON SEQUENCE connetto_file_manifests_id_seq
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;

-- The file service declares, commits, reconciles and reclaims uploads and meters traffic.
GRANT SELECT, INSERT (file_id, total_len, accepted_len, uploader_user_id, uploader_share_link_namespace_id, uploader_share_link_id,
    uploader_installation_namespace_id, uploader_installation_id, uploader_key),
  UPDATE (accepted_len, committed, lost, carried_by_user_id), DELETE
  ON connetto_file_manifests TO connetto_file_service;
GRANT SELECT, INSERT (manifest_id, position, chunk_hash, chunk_len), UPDATE (stored), DELETE
  ON connetto_file_manifest_chunks TO connetto_file_service;
GRANT SELECT, INSERT (id, state), UPDATE (state), DELETE ON connetto_file_chunks TO connetto_file_service;
GRANT SELECT, INSERT (id, served_len, accepted_len), UPDATE (served_len, accepted_len) ON connetto_file_traffic_days TO connetto_file_service;
CREATE POLICY connetto_file_manifests_file_service ON connetto_file_manifests TO connetto_file_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_file_manifest_chunks_file_service ON connetto_file_manifest_chunks TO connetto_file_service
  USING (true) WITH CHECK (true);
CREATE POLICY connetto_file_chunks_file_service ON connetto_file_chunks TO connetto_file_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_file_traffic_days_file_service ON connetto_file_traffic_days TO connetto_file_service USING (true) WITH CHECK (true);

-- The server gives every share link and installation its key. A share link or an installation reads its own key, and the file
-- service resolves every key. An installation reads its key only when its app list allows reading this table.
GRANT SELECT ON connetto_file_principal_keys TO anon, authenticated, bot_installation, delegated, connetto_file_service;
CREATE POLICY connetto_file_principal_keys_select ON connetto_file_principal_keys FOR SELECT TO anon, authenticated
  USING ((share_link_namespace_id, share_link_id) IN (SELECT * FROM authz.link_ids()));
CREATE POLICY connetto_file_principal_keys_select_acting ON connetto_file_principal_keys FOR SELECT TO bot_installation, delegated
  USING ((installation_namespace_id, installation_id) IN (SELECT authz.acting_installation_namespace_id(), authz.acting_installation_id()));
CREATE POLICY connetto_file_principal_keys_file_service ON connetto_file_principal_keys FOR SELECT TO connetto_file_service USING (true);
CREATE POLICY connetto_file_principal_keys_owner_select ON connetto_file_principal_keys FOR SELECT TO connetto_layer_owner USING (true);
CREATE POLICY connetto_file_principal_keys_owner_insert ON connetto_file_principal_keys FOR INSERT TO connetto_layer_owner WITH CHECK (true);

-- Creates the key of a share link. A link created again under the id of a deleted one keeps that key.
CREATE FUNCTION public.connetto_share_links_create_key() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  INSERT INTO public.connetto_file_principal_keys (share_link_namespace_id, share_link_id)
    SELECT NEW.namespace_id, NEW.id WHERE NOT EXISTS (SELECT FROM public.connetto_file_principal_keys AS held
      WHERE held.share_link_namespace_id = NEW.namespace_id AND held.share_link_id = NEW.id);
  RETURN NULL;
END
$$;
-- Creates the key of an installation. An installation created again under the id of a deleted one keeps that key.
CREATE FUNCTION public.connetto_app_installations_create_key() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  INSERT INTO public.connetto_file_principal_keys (installation_namespace_id, installation_id)
    SELECT NEW.namespace_id, NEW.id WHERE NOT EXISTS (SELECT FROM public.connetto_file_principal_keys AS held
      WHERE held.installation_namespace_id = NEW.namespace_id AND held.installation_id = NEW.id);
  RETURN NULL;
END
$$;
ALTER FUNCTION public.connetto_share_links_create_key() OWNER TO connetto_layer_owner;
ALTER FUNCTION public.connetto_app_installations_create_key() OWNER TO connetto_layer_owner;
REVOKE ALL ON FUNCTION public.connetto_share_links_create_key(), public.connetto_app_installations_create_key()
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
-- After a share link is created, gives it a key.
CREATE TRIGGER connetto_share_links_create_key AFTER INSERT ON share_links
  FOR EACH ROW EXECUTE FUNCTION public.connetto_share_links_create_key();
-- After a share link takes another id, gives it a key.
CREATE TRIGGER connetto_share_links_key_changed AFTER UPDATE ON share_links
  FOR EACH ROW WHEN (OLD.namespace_id IS DISTINCT FROM NEW.namespace_id OR OLD.id IS DISTINCT FROM NEW.id)
  EXECUTE FUNCTION public.connetto_share_links_create_key();
-- After an installation is created, gives it a key.
CREATE TRIGGER connetto_app_installations_create_key AFTER INSERT ON app_installations
  FOR EACH ROW EXECUTE FUNCTION public.connetto_app_installations_create_key();
-- After an installation takes another id, gives it a key.
CREATE TRIGGER connetto_app_installations_key_changed AFTER UPDATE ON app_installations
  FOR EACH ROW WHEN (OLD.namespace_id IS DISTINCT FROM NEW.namespace_id OR OLD.id IS DISTINCT FROM NEW.id)
  EXECUTE FUNCTION public.connetto_app_installations_create_key();
-- Share links and installations older than this layer take their keys here.
INSERT INTO connetto_file_principal_keys (share_link_namespace_id, share_link_id) SELECT namespace_id, id FROM share_links;
INSERT INTO connetto_file_principal_keys (installation_namespace_id, installation_id) SELECT namespace_id, id FROM app_installations;

-- Callers attach files under their own identity or key to ownable resources they write and read the attachments of resources they read.
GRANT SELECT, INSERT (organization_namespace_id, organization_id, resource_namespace_id, resource_id, file_id, attached_by_user_id,
    attached_by_key), DELETE
  ON connetto_file_attachments TO anon, authenticated, bot_installation, delegated;
CREATE POLICY connetto_file_attachments_select ON connetto_file_attachments FOR SELECT TO anon, authenticated, bot_installation, delegated
  USING ((resource_namespace_id, resource_id) IN (SELECT resource.namespace_id, resource.id FROM resources resource));
CREATE POLICY connetto_file_attachments_insert ON connetto_file_attachments FOR INSERT TO anon, authenticated, bot_installation, delegated
  WITH CHECK (((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = connetto_file_attachments.resource_namespace_id AND reached.id = connetto_file_attachments.resource_id))
    AND attached_by_user_id IS NOT DISTINCT FROM (SELECT authz.user_id())
    AND (attached_by_key IS NULL OR attached_by_key IN (SELECT principal_key.id FROM connetto_file_principal_keys principal_key)));
CREATE POLICY connetto_file_attachments_delete ON connetto_file_attachments FOR DELETE TO anon, authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
    OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
      WHERE reached.namespace_id = connetto_file_attachments.resource_namespace_id AND reached.id = connetto_file_attachments.resource_id));

-- Callers read the state of their own uploads and of each upload whose uploader attached the file to a resource they read.
GRANT SELECT (id, file_id, total_len, committed, lost, created_at) ON connetto_file_manifests
  TO anon, authenticated, bot_installation, delegated;
CREATE POLICY connetto_file_manifests_select ON connetto_file_manifests FOR SELECT TO anon, authenticated
  USING ((file_id, uploader_user_id) IN (SELECT attachment.file_id, attachment.attached_by_user_id FROM connetto_file_attachments attachment)
    OR (file_id, uploader_key) IN (SELECT attachment.file_id, attachment.attached_by_key FROM connetto_file_attachments attachment)
    OR uploader_user_id = (SELECT authz.user_id())
    OR (uploader_share_link_namespace_id, uploader_share_link_id) IN (SELECT * FROM authz.link_ids()));
CREATE POLICY connetto_file_manifests_select_acting ON connetto_file_manifests FOR SELECT TO bot_installation, delegated
  USING ((file_id, uploader_user_id) IN (SELECT attachment.file_id, attachment.attached_by_user_id FROM connetto_file_attachments attachment)
    OR (file_id, uploader_key) IN (SELECT attachment.file_id, attachment.attached_by_key FROM connetto_file_attachments attachment)
    OR uploader_user_id = (SELECT authz.user_id())
    OR (uploader_installation_namespace_id, uploader_installation_id)
      IN (SELECT authz.acting_installation_namespace_id(), authz.acting_installation_id()));

-- Answers the one user who attached `target` to the resources the caller reads, `NULL` when none or several did.
CREATE FUNCTION public.connetto_file_owner(target BYTEA) RETURNS UUID
LANGUAGE sql STABLE SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$
  SELECT DISTINCT attachment.attached_by_user_id
  FROM public.connetto_file_attachments attachment
  WHERE attachment.file_id = target AND attachment.attached_by_user_id IS NOT NULL
    AND (SELECT count(DISTINCT other.attached_by_user_id) FROM public.connetto_file_attachments other WHERE other.file_id = target) = 1
$$;
ALTER FUNCTION public.connetto_file_owner(BYTEA) OWNER TO connetto_layer_owner;
REVOKE ALL ON FUNCTION public.connetto_file_owner(BYTEA)
  FROM PUBLIC, bot, authz_owner, authz_writer, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
GRANT EXECUTE ON FUNCTION public.connetto_file_owner(BYTEA) TO authenticated, delegated;

CREATE POLICY connetto_file_manifests_platform_user_block ON connetto_file_manifests AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_file_manifests_bot_read ON connetto_file_manifests AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_manifests', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_manifests_bot_insert ON connetto_file_manifests AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_file_manifests', 'insert'::authz.list_verb)));

CREATE POLICY connetto_file_manifests_bot_update ON connetto_file_manifests AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_manifests', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_manifests', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_file_manifests', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_manifests', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_manifests_bot_delete ON connetto_file_manifests AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_manifests', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_manifests', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_manifests_bot_block ON connetto_file_manifests AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_file_manifests_delegated_consent ON connetto_file_manifests AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_file_manifest_chunks_platform_user_block ON connetto_file_manifest_chunks AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_file_manifest_chunks_bot_read ON connetto_file_manifest_chunks AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_manifest_chunks', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_manifest_chunks_bot_insert ON connetto_file_manifest_chunks AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_file_manifest_chunks', 'insert'::authz.list_verb)));

CREATE POLICY connetto_file_manifest_chunks_bot_update ON connetto_file_manifest_chunks AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_manifest_chunks', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_manifest_chunks', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_file_manifest_chunks', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_manifest_chunks', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_manifest_chunks_bot_delete ON connetto_file_manifest_chunks AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_manifest_chunks', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_manifest_chunks', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_manifest_chunks_bot_block ON connetto_file_manifest_chunks AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_file_manifest_chunks_delegated_consent ON connetto_file_manifest_chunks AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_file_chunks_platform_user_block ON connetto_file_chunks AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_file_chunks_bot_read ON connetto_file_chunks AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_chunks', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_chunks_bot_insert ON connetto_file_chunks AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_file_chunks', 'insert'::authz.list_verb)));

CREATE POLICY connetto_file_chunks_bot_update ON connetto_file_chunks AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_chunks', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_chunks', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_file_chunks', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_chunks', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_chunks_bot_delete ON connetto_file_chunks AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_chunks', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_chunks', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_chunks_bot_block ON connetto_file_chunks AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_file_chunks_delegated_consent ON connetto_file_chunks AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_file_traffic_days_platform_user_block ON connetto_file_traffic_days AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_file_traffic_days_bot_read ON connetto_file_traffic_days AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_traffic_days', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_traffic_days_bot_insert ON connetto_file_traffic_days AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_file_traffic_days', 'insert'::authz.list_verb)));

CREATE POLICY connetto_file_traffic_days_bot_update ON connetto_file_traffic_days AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_traffic_days', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_traffic_days', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_file_traffic_days', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_traffic_days', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_traffic_days_bot_delete ON connetto_file_traffic_days AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_traffic_days', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_traffic_days', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_traffic_days_bot_block ON connetto_file_traffic_days AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_file_traffic_days_delegated_consent ON connetto_file_traffic_days AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_file_principal_keys_platform_user_block ON connetto_file_principal_keys AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_file_principal_keys_bot_read ON connetto_file_principal_keys AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_principal_keys', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_principal_keys_bot_insert ON connetto_file_principal_keys AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_file_principal_keys', 'insert'::authz.list_verb)));

CREATE POLICY connetto_file_principal_keys_bot_update ON connetto_file_principal_keys AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_principal_keys', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_principal_keys', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_file_principal_keys', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_principal_keys', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_principal_keys_bot_delete ON connetto_file_principal_keys AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_principal_keys', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_principal_keys', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_principal_keys_bot_block ON connetto_file_principal_keys AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_file_principal_keys_delegated_consent ON connetto_file_principal_keys AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_file_attachments_platform_user_block ON connetto_file_attachments AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_file_attachments_bot_read ON connetto_file_attachments AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_attachments', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_attachments_bot_insert ON connetto_file_attachments AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_file_attachments', 'insert'::authz.list_verb)));

CREATE POLICY connetto_file_attachments_bot_update ON connetto_file_attachments AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_attachments', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_attachments', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_file_attachments', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_attachments', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_attachments_bot_delete ON connetto_file_attachments AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_attachments', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_attachments', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_attachments_bot_block ON connetto_file_attachments AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_file_attachments_delegated_consent ON connetto_file_attachments AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));
