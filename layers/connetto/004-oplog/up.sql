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
