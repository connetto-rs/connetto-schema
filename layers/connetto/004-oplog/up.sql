-- Change kinds recorded in the reconnect log.
CREATE TYPE connetto_change_op AS ENUM ('insert', 'update', 'delete', 'truncate', 'refused', 'rules');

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
  xid_horizon BIGINT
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

ALTER TABLE connetto_oplog_entries OWNER TO connetto_layer_owner;
ALTER TABLE connetto_oplog_commits OWNER TO connetto_layer_owner;
ALTER TABLE connetto_oplog_xids OWNER TO connetto_layer_owner;
ALTER TABLE connetto_oplog_refusals OWNER TO connetto_layer_owner;
ALTER TABLE connetto_oplog_rules OWNER TO connetto_layer_owner;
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

REVOKE ALL ON TABLE connetto_oplog_entries, connetto_oplog_commits, connetto_oplog_xids, connetto_oplog_refusals, connetto_oplog_rules
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
GRANT SELECT, INSERT (major, commit_lsn, xid, ordinal, table_name, op, pk, is_tombstone, event, payload), DELETE
  ON connetto_oplog_entries TO connetto_log_service;
GRANT SELECT, INSERT, UPDATE (commit_lsn, xid, end_lsn, xid_horizon) ON connetto_oplog_commits TO connetto_log_service;
GRANT SELECT, INSERT, UPDATE (commit_lsn), DELETE ON connetto_oplog_xids TO connetto_log_service;
GRANT SELECT, INSERT, DELETE ON connetto_oplog_refusals TO connetto_log_service;
GRANT SELECT, INSERT, UPDATE (fingerprint) ON connetto_oplog_rules TO connetto_log_service;
CREATE POLICY connetto_oplog_entries_log_service ON connetto_oplog_entries TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_oplog_commits_log_service ON connetto_oplog_commits TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_oplog_xids_log_service ON connetto_oplog_xids TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_oplog_refusals_log_service ON connetto_oplog_refusals TO connetto_log_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_oplog_rules_log_service ON connetto_oplog_rules TO connetto_log_service USING (true) WITH CHECK (true);

-- Creates the reconnect-log partitions of one schema major for `connetto_log_service`, doing nothing for an existing major.
CREATE FUNCTION public.connetto_oplog_add_major(target_major BIGINT) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  parent TEXT;
BEGIN
  IF target_major IS NULL OR target_major <= 0 THEN
    RAISE EXCEPTION 'schema major must be positive' USING ERRCODE = 'check_violation';
  END IF;
  FOREACH parent IN ARRAY ARRAY['connetto_oplog_entries', 'connetto_oplog_commits', 'connetto_oplog_xids', 'connetto_oplog_refusals', 'connetto_oplog_rules'] LOOP
    EXECUTE format('CREATE TABLE IF NOT EXISTS public.%I PARTITION OF public.%I FOR VALUES IN (%s)',
      parent || '_' || target_major, parent, target_major);
    EXECUTE format('REVOKE ALL ON TABLE public.%I FROM PUBLIC', parent || '_' || target_major);
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', parent || '_' || target_major);
    EXECUTE format('ALTER TABLE public.%I FORCE ROW LEVEL SECURITY', parent || '_' || target_major);
  END LOOP;
END
$$;
ALTER FUNCTION public.connetto_oplog_add_major(BIGINT) OWNER TO connetto_layer_owner;

-- Drops the reconnect-log partitions of one schema major for `connetto_log_service`, leaving every other major untouched.
CREATE FUNCTION public.connetto_oplog_drop_major(target_major BIGINT) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  parent TEXT;
BEGIN
  IF target_major IS NULL OR target_major <= 0 THEN
    RAISE EXCEPTION 'schema major must be positive' USING ERRCODE = 'check_violation';
  END IF;
  FOREACH parent IN ARRAY ARRAY['connetto_oplog_entries', 'connetto_oplog_commits', 'connetto_oplog_xids', 'connetto_oplog_refusals', 'connetto_oplog_rules'] LOOP
    EXECUTE format('DROP TABLE IF EXISTS public.%I', parent || '_' || target_major);
  END LOOP;
END
$$;
ALTER FUNCTION public.connetto_oplog_drop_major(BIGINT) OWNER TO connetto_layer_owner;
REVOKE ALL ON FUNCTION public.connetto_oplog_add_major(BIGINT), public.connetto_oplog_drop_major(BIGINT)
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
GRANT EXECUTE ON FUNCTION public.connetto_oplog_add_major(BIGINT), public.connetto_oplog_drop_major(BIGINT) TO connetto_log_service;
