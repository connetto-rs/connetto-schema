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

-- The PostgreSQL cluster a connetto server last confirmed after the restore actions it requires.
CREATE TABLE connetto_epoch (
  -- Constant `true` holding the table to one row.
  singleton BOOLEAN PRIMARY KEY DEFAULT true CHECK (singleton),
  -- Decimal `system_identifier` of the confirmed cluster.
  system_identifier TEXT NOT NULL CHECK (system_identifier ~ '^[0-9]{1,20}$')
);
ALTER TABLE connetto_epoch OWNER TO connetto_layer_owner;
ALTER TABLE connetto_epoch ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_epoch FORCE ROW LEVEL SECURITY;

-- The marker a migration flips after changing policies, which every major's publication carries to its server.
CREATE TABLE connetto_policy_changes (
  -- Constant `true` holding the table to one row.
  singleton BOOLEAN PRIMARY KEY DEFAULT true CHECK (singleton),
  -- Flipped by every policy change, so each one publishes an update.
  changed BOOLEAN NOT NULL DEFAULT false
);
INSERT INTO connetto_policy_changes (singleton) VALUES (true);
ALTER TABLE connetto_policy_changes REPLICA IDENTITY FULL;
ALTER TABLE connetto_policy_changes OWNER TO connetto_layer_owner;
ALTER TABLE connetto_policy_changes ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_policy_changes FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE connetto_epoch, connetto_policy_changes
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, authz_mover, identity_writer, app_registrar,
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
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;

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

-- Change kinds recorded in the reconnect log.
CREATE TYPE connetto_change_op AS ENUM ('insert', 'update', 'delete', 'truncate', 'refused', 'rules');

-- Causes that retire a waking query.
CREATE TYPE connetto_retirement_cause AS ENUM (
  'context', 'feed_gap', 'denied', 'operator', 'engine', 'table_refused', 'policies_changed', 'released', 'replaced', 'kept'
);

-- Reconnect log of each schema major, partitioned by major.
CREATE TABLE connetto_oplog_entries (
  -- Schema major whose server appended the entry.
  major BIGINT NOT NULL CHECK (major > 0),
  -- Commit position of the entry's transaction.
  commit_lsn BIGINT NOT NULL,
  -- Transaction identifier of the entry.
  xid BIGINT NOT NULL,
  -- Position of the entry within its transaction.
  ordinal BIGINT NOT NULL,
  -- Table the entry changed.
  table_name TEXT NOT NULL CHECK (table_name <> '' AND length(table_name) <= 127),
  -- Change kind of the entry.
  op connetto_change_op NOT NULL,
  -- Encoded primary key of the changed row.
  pk BYTEA NOT NULL,
  -- Whether the entry deletes its row.
  is_tombstone BOOLEAN NOT NULL,
  -- Encoded change event.
  event BYTEA NOT NULL,
  -- Encoded row payload.
  payload BYTEA NOT NULL,
  -- Append time, defaulting to the current transaction time.
  appended_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (major, commit_lsn, xid, ordinal)
) PARTITION BY LIST (major);
-- Supports reading a major's entries by transaction.
CREATE INDEX ON connetto_oplog_entries(major, xid);

-- Last commit each major's server recorded, one row per major.
CREATE TABLE connetto_oplog_commits (
  -- Schema major whose commit is recorded.
  major BIGINT PRIMARY KEY CHECK (major > 0),
  -- Commit position of the last recorded transaction.
  commit_lsn BIGINT NOT NULL,
  -- Transaction identifier of the last recorded transaction.
  xid BIGINT NOT NULL,
  -- End position of the last recorded transaction.
  end_lsn BIGINT NOT NULL,
  -- Transaction identifier below which the transaction index is truncated.
  xid_horizon BIGINT,
  -- Whether the waking-query engine has stored its first receipt for the major.
  first_receipt BOOLEAN NOT NULL DEFAULT FALSE
) PARTITION BY LIST (major);

-- Commit positions of recorded transactions, by major.
CREATE TABLE connetto_oplog_xids (
  -- Schema major whose transaction is indexed.
  major BIGINT NOT NULL CHECK (major > 0),
  -- Transaction identifier.
  xid BIGINT NOT NULL,
  -- Commit position of the transaction.
  commit_lsn BIGINT NOT NULL,
  PRIMARY KEY (major, xid)
) PARTITION BY LIST (major);
-- Supports truncating a major's transaction index by commit position.
CREATE INDEX ON connetto_oplog_xids(major, commit_lsn);

-- Tables each major's server refused to follow.
CREATE TABLE connetto_oplog_refusals (
  -- Schema major whose server refused the table.
  major BIGINT NOT NULL CHECK (major > 0),
  -- Refused table.
  table_name TEXT NOT NULL CHECK (table_name <> '' AND length(table_name) <= 127),
  PRIMARY KEY (major, table_name)
) PARTITION BY LIST (major);

-- Rule fingerprints each major's server followed, by table.
CREATE TABLE connetto_oplog_rules (
  -- Schema major whose server followed the rules.
  major BIGINT NOT NULL CHECK (major > 0),
  -- Table the rules govern.
  table_name TEXT NOT NULL CHECK (table_name <> '' AND length(table_name) <= 127),
  -- Fingerprint of the followed rules.
  fingerprint TEXT NOT NULL CHECK (fingerprint <> '' AND length(fingerprint) <= 256),
  PRIMARY KEY (major, table_name)
) PARTITION BY LIST (major);

-- Current receipt of each major's waking-query engine, one row per major.
CREATE TABLE connetto_durable_receipts (
  -- Schema major whose engine stored the receipt.
  major BIGINT PRIMARY KEY CHECK (major > 0),
  -- Revision the next receipt replaces.
  revision BIGINT NOT NULL CHECK (revision >= 0),
  -- Commit position of the receipt's boundary.
  commit_lsn BIGINT NOT NULL,
  -- Transaction identifier of the receipt's boundary, zero before a commit.
  xid BIGINT NOT NULL,
  -- Encoded engine state.
  checkpoint BYTEA NOT NULL,
  -- Operation the receipt stored, or `NULL` for an installed engine.
  operation JSONB,
  -- Source generation the engine follows.
  source BYTEA NOT NULL,
  -- Authority revision the engine judges by.
  authority BYTEA NOT NULL
) PARTITION BY LIST (major);

-- Waking queries each major's engine admitted, live or retired.
CREATE TABLE connetto_durable_instances (
  -- Schema major whose engine admitted the query.
  major BIGINT NOT NULL CHECK (major > 0),
  -- Engine instance identifier.
  instance BIGINT NOT NULL,
  -- Session that registered the query.
  owner UUID NOT NULL,
  -- Declared name of the query.
  name TEXT NOT NULL CHECK (name <> '' AND length(name) <= 256),
  -- Declared SQL of the query.
  query TEXT NOT NULL CHECK (query <> '' AND length(query) <= 65536),
  -- Declared bind values of the query.
  binds JSONB NOT NULL,
  -- Declared alert of the query.
  alert JSONB NOT NULL,
  -- Tables the query reads under its owner's policies.
  tables TEXT[] NOT NULL,
  -- Admission time, defaulting to the current transaction time.
  registered_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (major, instance)
) PARTITION BY LIST (major);
-- Supports finding a session's declared query by name and binds.
CREATE INDEX ON connetto_durable_instances(major, owner, name, binds);

-- Retirement of an admitted waking query.
CREATE TABLE connetto_durable_retirements (
  -- Schema major whose engine retired the query.
  major BIGINT NOT NULL CHECK (major > 0),
  -- Engine instance identifier.
  instance BIGINT NOT NULL,
  -- Retirement time stamped by the database.
  retired_at TIMESTAMPTZ NOT NULL,
  -- Cause that retired the query.
  cause connetto_retirement_cause NOT NULL,
  PRIMARY KEY (major, instance),
  FOREIGN KEY (major, instance) REFERENCES connetto_durable_instances (major, instance) ON DELETE CASCADE
) PARTITION BY LIST (major);

-- Newest unacknowledged answer change of each live waking query.
CREATE TABLE connetto_durable_unread_changes (
  -- Schema major whose engine recorded the change.
  major BIGINT NOT NULL CHECK (major > 0),
  -- Engine instance identifier.
  instance BIGINT NOT NULL,
  -- Commit position of the change.
  commit_lsn BIGINT NOT NULL,
  -- Transaction identifier of the change.
  xid BIGINT NOT NULL,
  PRIMARY KEY (major, instance),
  FOREIGN KEY (major, instance) REFERENCES connetto_durable_instances (major, instance) ON DELETE CASCADE
) PARTITION BY LIST (major);

-- Failure that ended a waking query's wake guarantee.
CREATE TABLE connetto_durable_failures (
  -- Schema major whose engine recorded the failure.
  major BIGINT NOT NULL CHECK (major > 0),
  -- Engine instance identifier.
  instance BIGINT NOT NULL,
  -- Commit position of the failing transaction.
  at_lsn BIGINT NOT NULL,
  -- Transaction identifier of the failing transaction.
  at_xid BIGINT NOT NULL,
  -- Commit position of the last boundary the query answered exactly.
  last_valid_lsn BIGINT NOT NULL,
  -- Transaction identifier of the last boundary the query answered exactly.
  last_valid_xid BIGINT NOT NULL,
  -- Encoded failure cause.
  cause JSONB NOT NULL,
  PRIMARY KEY (major, instance),
  FOREIGN KEY (major, instance) REFERENCES connetto_durable_instances (major, instance) ON DELETE CASCADE
) PARTITION BY LIST (major);

ALTER TABLE connetto_oplog_entries OWNER TO connetto_layer_owner;
ALTER TABLE connetto_oplog_commits OWNER TO connetto_layer_owner;
ALTER TABLE connetto_oplog_xids OWNER TO connetto_layer_owner;
ALTER TABLE connetto_oplog_refusals OWNER TO connetto_layer_owner;
ALTER TABLE connetto_oplog_rules OWNER TO connetto_layer_owner;
ALTER TABLE connetto_durable_receipts OWNER TO connetto_layer_owner;
ALTER TABLE connetto_durable_instances OWNER TO connetto_layer_owner;
ALTER TABLE connetto_durable_retirements OWNER TO connetto_layer_owner;
ALTER TABLE connetto_durable_unread_changes OWNER TO connetto_layer_owner;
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
ALTER TABLE connetto_durable_failures ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_durable_failures FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE connetto_oplog_entries, connetto_oplog_commits, connetto_oplog_xids, connetto_oplog_refusals, connetto_oplog_rules,
  connetto_durable_receipts, connetto_durable_instances, connetto_durable_retirements, connetto_durable_unread_changes, connetto_durable_failures
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, authz_mover, identity_writer, app_registrar,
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
  WITH CHECK ((SELECT authz.list_allows('connetto_epoch', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_epoch', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_policy_changes', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_policy_changes', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_writers', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_writers', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_settlements', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_settlements', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_session_writers', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_session_writers', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_courier_notices', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_courier_notices', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_sync_events', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_events', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_sync_event_writes', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_event_writes', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_sync_event_downloads', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_sync_event_downloads', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_retirements', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_retirements', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_entries', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_entries', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_commits', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_commits', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_xids', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_xids', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_refusals', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_refusals', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_oplog_rules', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_oplog_rules', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_receipts', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_receipts', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_instances', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_instances', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_unread_changes', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_unread_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_unread_changes_bot_update ON connetto_durable_unread_changes AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_unread_changes', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_unread_changes', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_unread_changes', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_unread_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_unread_changes_bot_delete ON connetto_durable_unread_changes AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_unread_changes', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_unread_changes', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_unread_changes_bot_block ON connetto_durable_unread_changes AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_durable_unread_changes_delegated_consent ON connetto_durable_unread_changes AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY connetto_durable_failures_platform_user_block ON connetto_durable_failures AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_durable_failures_bot_read ON connetto_durable_failures AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_durable_failures', 'read'::authz.list_verb)));

CREATE POLICY connetto_durable_failures_bot_insert ON connetto_durable_failures AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_durable_failures', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_durable_failures', 'read'::authz.list_verb)));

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

-- One upload of a file by one uploader, a user, a share link or an installation.
CREATE TABLE connetto_file_manifests (
  -- Database-generated manifest number.
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  -- 32-byte content identity of the file.
  file_id BYTEA NOT NULL CHECK (octet_length(file_id) = 32),
  -- Declared size of the file in bytes.
  total_len BIGINT NOT NULL,
  -- Bytes the server accepted for this upload so far.
  accepted_len BIGINT NOT NULL DEFAULT 0 CHECK (accepted_len >= 0),
  -- Whether the upload completed and its file is servable.
  committed BOOLEAN NOT NULL DEFAULT false,
  -- Whether the store lost chunks this upload names, until a new upload restores them.
  lost BOOLEAN NOT NULL DEFAULT false,
  -- Declaration time, stamped by the database.
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- User who uploaded the file, exclusive with the share link and the installation.
  uploader_user_id UUID,
  -- Namespace of the share link the file was uploaded under.
  uploader_share_link_namespace_id UUID,
  -- Share link the file was uploaded under, within its namespace.
  uploader_share_link_id UUID,
  -- Namespace of the installation that uploaded the file.
  uploader_installation_namespace_id UUID,
  -- Installation that uploaded the file, within its namespace.
  uploader_installation_id UUID,
  -- Key of the share link or installation that uploaded the file, matching the key of its attachments.
  uploader_key UUID,
  -- Another account whose device carried the upload for the uploader, `NULL` for the uploader's own upload.
  carried_by_user_id UUID,
  CHECK ((uploader_share_link_namespace_id IS NULL) = (uploader_share_link_id IS NULL)),
  CHECK ((uploader_installation_namespace_id IS NULL) = (uploader_installation_id IS NULL)),
  CHECK ((uploader_user_id IS NOT NULL AND uploader_share_link_id IS NULL AND uploader_installation_id IS NULL)
    OR (uploader_user_id IS NULL AND uploader_share_link_id IS NOT NULL AND uploader_installation_id IS NULL)
    OR (uploader_user_id IS NULL AND uploader_share_link_id IS NULL AND uploader_installation_id IS NOT NULL)),
  CHECK (accepted_len <= total_len)
);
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

-- The ordered chunks of one upload.
CREATE TABLE connetto_file_manifest_chunks (
  -- Upload the chunk belongs to.
  manifest_id BIGINT NOT NULL REFERENCES connetto_file_manifests(id) ON DELETE CASCADE,
  -- Zero-based position of the chunk in the file.
  position BIGINT NOT NULL CHECK (position >= 0),
  -- 32-byte content hash of the chunk.
  chunk_hash BYTEA NOT NULL CHECK (octet_length(chunk_hash) = 32),
  -- Size of the chunk in bytes.
  chunk_len BIGINT NOT NULL CHECK (chunk_len > 0),
  -- Whether this upload's copy of the chunk reached the store.
  stored BOOLEAN NOT NULL DEFAULT false,
  PRIMARY KEY (manifest_id, position)
);
-- Supports the sweep's search for chunks no upload names.
CREATE INDEX connetto_file_manifest_chunks_chunk_hash ON connetto_file_manifest_chunks (chunk_hash);

-- Every chunk the store holds or is about to hold or reclaim, keyed by its content hash.
CREATE TABLE connetto_file_chunks (
  -- 32-byte content hash of the chunk.
  id BYTEA PRIMARY KEY CHECK (octet_length(id) = 32),
  -- Lifecycle of the chunk in the store.
  state connetto_chunk_state NOT NULL
);
-- Supports resuming reclamations at startup.
CREATE INDEX connetto_file_chunks_deleting ON connetto_file_chunks (id) WHERE state = 'deleting'::connetto_chunk_state;

-- Bytes the deployment served and accepted on each UTC day.
CREATE TABLE connetto_file_traffic_days (
  -- UTC day the totals cover.
  id DATE PRIMARY KEY,
  -- Bytes served that day.
  served_len BIGINT NOT NULL DEFAULT 0 CHECK (served_len >= 0),
  -- Bytes accepted that day.
  accepted_len BIGINT NOT NULL DEFAULT 0 CHECK (accepted_len >= 0)
);

-- An opaque key standing for one share link or one installation in the attachments it makes, readable by its principal and the file service.
CREATE TABLE connetto_file_principal_keys (
  -- Database-generated key.
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  -- Namespace of the share link the key stands for.
  share_link_namespace_id UUID,
  -- Share link the key stands for, within its namespace.
  share_link_id UUID,
  -- Namespace of the installation the key stands for.
  installation_namespace_id UUID,
  -- Installation the key stands for, within its namespace.
  installation_id UUID,
  CHECK ((share_link_namespace_id IS NULL) = (share_link_id IS NULL)),
  CHECK ((installation_namespace_id IS NULL) = (installation_id IS NULL)),
  CHECK ((share_link_id IS NULL) <> (installation_id IS NULL)),
  UNIQUE NULLS NOT DISTINCT (share_link_namespace_id, share_link_id, installation_namespace_id, installation_id)
);

-- A file attached to an ownable resource, readable by whoever reads the resource.
CREATE TABLE connetto_file_attachments (
  -- Namespace of the organization owning the resource.
  organization_namespace_id UUID NOT NULL,
  -- Organization owning the resource, within its namespace.
  organization_id UUID NOT NULL,
  -- Namespace of the resource the file is attached to.
  resource_namespace_id UUID NOT NULL,
  -- Resource the file is attached to, within its namespace.
  resource_id UUID NOT NULL,
  -- Constant `ownable`, holding attachments to ownable resources.
  resource_kind authz.resource_kind NOT NULL GENERATED ALWAYS AS ('ownable'::authz.resource_kind) STORED,
  -- 32-byte content identity of the attached file.
  file_id BYTEA NOT NULL CHECK (octet_length(file_id) = 32),
  -- User who attached the file, `NULL` when a share link or an installation attached it.
  attached_by_user_id UUID,
  -- Key of the share link or installation that attached the file.
  attached_by_key UUID,
  PRIMARY KEY (resource_namespace_id, resource_id, file_id),
  FOREIGN KEY (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE
);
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
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
REVOKE ALL ON SEQUENCE connetto_file_manifests_id_seq
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, authz_mover, identity_writer, app_registrar,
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

-- A share link or an installation takes and reads its own key, and the file service resolves every key.
-- An installation reaches its key only when its app list allows reading and inserting this table.
GRANT SELECT ON connetto_file_principal_keys TO anon, authenticated, bot_installation, delegated, connetto_file_service;
GRANT INSERT (share_link_namespace_id, share_link_id) ON connetto_file_principal_keys TO anon, authenticated;
GRANT INSERT (installation_namespace_id, installation_id) ON connetto_file_principal_keys TO bot_installation, delegated;
CREATE POLICY connetto_file_principal_keys_select ON connetto_file_principal_keys FOR SELECT TO anon, authenticated
  USING ((share_link_namespace_id, share_link_id) IN (SELECT * FROM authz.link_ids()));
CREATE POLICY connetto_file_principal_keys_insert ON connetto_file_principal_keys FOR INSERT TO anon, authenticated
  WITH CHECK ((share_link_namespace_id, share_link_id) IN (SELECT * FROM authz.link_ids()));
CREATE POLICY connetto_file_principal_keys_select_acting ON connetto_file_principal_keys FOR SELECT TO bot_installation, delegated
  USING ((installation_namespace_id, installation_id) IN (SELECT authz.acting_installation_namespace_id(), authz.acting_installation_id()));
CREATE POLICY connetto_file_principal_keys_insert_acting ON connetto_file_principal_keys FOR INSERT TO bot_installation, delegated
  WITH CHECK ((installation_namespace_id, installation_id)
    IN (SELECT authz.acting_installation_namespace_id(), authz.acting_installation_id()));
CREATE POLICY connetto_file_principal_keys_file_service ON connetto_file_principal_keys FOR SELECT TO connetto_file_service USING (true);

-- Callers attach files under their own identity or key to ownable resources they write and read the attachments of resources they read.
GRANT SELECT, INSERT (organization_namespace_id, organization_id, resource_namespace_id, resource_id, file_id, attached_by_user_id,
    attached_by_key), DELETE
  ON connetto_file_attachments TO anon, authenticated, bot_installation, delegated;
CREATE POLICY connetto_file_attachments_select ON connetto_file_attachments FOR SELECT TO anon, authenticated, bot_installation, delegated
  USING ((resource_namespace_id, resource_id) IN (SELECT resource.namespace_id, resource.id FROM resources resource));
CREATE POLICY connetto_file_attachments_insert ON connetto_file_attachments FOR INSERT TO anon, authenticated, bot_installation, delegated
  WITH CHECK (((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR (resource_namespace_id, resource_id) IN (SELECT * FROM authz.residual_read_resources('writer', true)))
    AND attached_by_user_id IS NOT DISTINCT FROM (SELECT authz.user_id())
    AND (attached_by_key IS NULL OR attached_by_key IN (SELECT principal_key.id FROM connetto_file_principal_keys principal_key)));
CREATE POLICY connetto_file_attachments_delete ON connetto_file_attachments FOR DELETE TO anon, authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
    OR (resource_namespace_id, resource_id) IN (SELECT * FROM authz.residual_read_resources('writer', true)));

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
  FROM PUBLIC, bot, authz_owner, authz_writer, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
GRANT EXECUTE ON FUNCTION public.connetto_file_owner(BYTEA) TO authenticated, delegated;

CREATE POLICY connetto_file_manifests_platform_user_block ON connetto_file_manifests AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked())) WITH CHECK ((SELECT authz.user_unblocked()));

CREATE POLICY connetto_file_manifests_bot_read ON connetto_file_manifests AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_manifests', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_manifests_bot_insert ON connetto_file_manifests AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('connetto_file_manifests', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_manifests', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_file_manifest_chunks', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_manifest_chunks', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_file_chunks', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_chunks', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_file_traffic_days', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_traffic_days', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_file_principal_keys', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_principal_keys', 'read'::authz.list_verb)));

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
  WITH CHECK ((SELECT authz.list_allows('connetto_file_attachments', 'insert'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_attachments', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_attachments_bot_update ON connetto_file_attachments AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_attachments', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_attachments', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('connetto_file_attachments', 'update'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_attachments', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_attachments_bot_delete ON connetto_file_attachments AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('connetto_file_attachments', 'delete'::authz.list_verb)) AND (SELECT authz.list_allows('connetto_file_attachments', 'read'::authz.list_verb)));

CREATE POLICY connetto_file_attachments_bot_block ON connetto_file_attachments AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked())) WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY connetto_file_attachments_delegated_consent ON connetto_file_attachments AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent())) WITH CHECK ((SELECT authz.has_live_consent()));
