DROP FUNCTION public.connetto_oplog_drop_major(BIGINT), public.connetto_oplog_add_major(BIGINT);
DROP TABLE connetto_durable_failures, connetto_durable_unread_changes, connetto_durable_instances, connetto_durable_receipts,
  connetto_oplog_rules, connetto_oplog_refusals, connetto_oplog_xids, connetto_oplog_commits, connetto_oplog_entries;
DROP FUNCTION public.connetto_durable_instances_stamp_retirement();
DROP TYPE connetto_retirement_cause, connetto_change_op;
