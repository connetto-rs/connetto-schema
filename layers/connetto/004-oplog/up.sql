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
  -- Retirement time, stamped by the database, or `NULL` while the query is live.
  retired_at TIMESTAMPTZ,
  -- Retirement cause, or `NULL` while the query is live.
  retired_cause connetto_retirement_cause,
  CHECK ((retired_at IS NULL) = (retired_cause IS NULL)),
  PRIMARY KEY (major, instance)
) PARTITION BY LIST (major);
-- Supports finding a session's declared query by name and binds.
CREATE INDEX ON connetto_durable_instances(major, owner, name, binds);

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
ALTER TABLE connetto_durable_unread_changes ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_durable_unread_changes FORCE ROW LEVEL SECURITY;
ALTER TABLE connetto_durable_failures ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_durable_failures FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE connetto_oplog_entries, connetto_oplog_commits, connetto_oplog_xids, connetto_oplog_refusals, connetto_oplog_rules,
  connetto_durable_receipts, connetto_durable_instances, connetto_durable_unread_changes, connetto_durable_failures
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
GRANT SELECT, INSERT (major, instance, owner, name, query, binds, alert, tables), UPDATE (retired_cause, tables)
  ON connetto_durable_instances TO connetto_log_service;
GRANT SELECT, INSERT, UPDATE (commit_lsn, xid), DELETE ON connetto_durable_unread_changes TO connetto_log_service;
GRANT SELECT, INSERT, DELETE ON connetto_durable_failures TO connetto_log_service;
CREATE POLICY connetto_oplog_entries_log_service ON connetto_oplog_entries TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_oplog_commits_log_service ON connetto_oplog_commits TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_oplog_xids_log_service ON connetto_oplog_xids TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_oplog_refusals_log_service ON connetto_oplog_refusals TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_oplog_rules_log_service ON connetto_oplog_rules TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_durable_receipts_log_service ON connetto_durable_receipts TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_durable_instances_log_service ON connetto_durable_instances TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_durable_unread_changes_log_service ON connetto_durable_unread_changes TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_durable_failures_log_service ON connetto_durable_failures TO connetto_log_service USING (true) WITH CHECK (true);

-- Stamps a waking query's retirement time from its cause with the database clock.
CREATE FUNCTION public.connetto_durable_instances_stamp_retirement() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF NEW.retired_cause IS NULL THEN
    NEW.retired_at := NULL;
  ELSE
    NEW.retired_at := now();
  END IF;
  RETURN NEW;
END
$$;
ALTER FUNCTION public.connetto_durable_instances_stamp_retirement() OWNER TO connetto_layer_owner;
REVOKE ALL ON FUNCTION public.connetto_durable_instances_stamp_retirement() FROM PUBLIC;
-- Setting a query's retirement cause stores the database's time beside it.
CREATE TRIGGER connetto_durable_instances_stamp_retirement BEFORE INSERT OR UPDATE OF retired_cause ON connetto_durable_instances
  FOR EACH ROW EXECUTE FUNCTION public.connetto_durable_instances_stamp_retirement();

-- Creates the reconnect-log and waking-query partitions of one schema major for `connetto_log_service`, doing nothing for an existing major.
CREATE FUNCTION public.connetto_oplog_add_major(target_major BIGINT) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  parent TEXT;
BEGIN
  IF target_major IS NULL OR target_major <= 0 THEN
    RAISE EXCEPTION 'schema major must be positive' USING ERRCODE = 'check_violation';
  END IF;
  FOREACH parent IN ARRAY ARRAY['connetto_oplog_entries', 'connetto_oplog_commits', 'connetto_oplog_xids', 'connetto_oplog_refusals', 'connetto_oplog_rules',
    'connetto_durable_receipts', 'connetto_durable_instances', 'connetto_durable_unread_changes', 'connetto_durable_failures'] LOOP
    EXECUTE format('CREATE TABLE IF NOT EXISTS public.%I PARTITION OF public.%I FOR VALUES IN (%s)',
      parent || '_' || target_major, parent, target_major);
    EXECUTE format('REVOKE ALL ON TABLE public.%I FROM PUBLIC', parent || '_' || target_major);
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', parent || '_' || target_major);
    EXECUTE format('ALTER TABLE public.%I FORCE ROW LEVEL SECURITY', parent || '_' || target_major);
  END LOOP;
END
$$;
ALTER FUNCTION public.connetto_oplog_add_major(BIGINT) OWNER TO connetto_layer_owner;

-- Drops the reconnect-log and waking-query partitions of one schema major for `connetto_log_service`, leaving every other major untouched.
CREATE FUNCTION public.connetto_oplog_drop_major(target_major BIGINT) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  parent TEXT;
BEGIN
  IF target_major IS NULL OR target_major <= 0 THEN
    RAISE EXCEPTION 'schema major must be positive' USING ERRCODE = 'check_violation';
  END IF;
  -- A referenced partition goes after the partitions referencing it, detached first, since the referencing parent's foreign key depends on it.
  FOREACH parent IN ARRAY ARRAY['connetto_oplog_entries', 'connetto_oplog_commits', 'connetto_oplog_xids', 'connetto_oplog_refusals', 'connetto_oplog_rules',
    'connetto_durable_receipts', 'connetto_durable_unread_changes', 'connetto_durable_failures', 'connetto_durable_instances'] LOOP
    IF to_regclass(format('public.%I', parent || '_' || target_major)) IS NOT NULL THEN
      EXECUTE format('ALTER TABLE public.%I DETACH PARTITION public.%I', parent, parent || '_' || target_major);
      EXECUTE format('DROP TABLE public.%I', parent || '_' || target_major);
    END IF;
  END LOOP;
END
$$;
ALTER FUNCTION public.connetto_oplog_drop_major(BIGINT) OWNER TO connetto_layer_owner;
REVOKE ALL ON FUNCTION public.connetto_oplog_add_major(BIGINT), public.connetto_oplog_drop_major(BIGINT)
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
GRANT EXECUTE ON FUNCTION public.connetto_oplog_add_major(BIGINT), public.connetto_oplog_drop_major(BIGINT) TO connetto_log_service;
