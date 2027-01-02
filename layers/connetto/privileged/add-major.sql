\set ON_ERROR_STOP 1
SET ROLE connetto_layer_owner;

\set partition connetto_oplog_entries_ :major
CREATE TABLE IF NOT EXISTS public.:"partition" PARTITION OF public.connetto_oplog_entries FOR VALUES IN (:major);
REVOKE ALL ON TABLE public.:"partition" FROM PUBLIC;
ALTER TABLE public.:"partition" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.:"partition" FORCE ROW LEVEL SECURITY;

\set partition connetto_oplog_commits_ :major
CREATE TABLE IF NOT EXISTS public.:"partition" PARTITION OF public.connetto_oplog_commits FOR VALUES IN (:major);
REVOKE ALL ON TABLE public.:"partition" FROM PUBLIC;
ALTER TABLE public.:"partition" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.:"partition" FORCE ROW LEVEL SECURITY;

\set partition connetto_oplog_xids_ :major
CREATE TABLE IF NOT EXISTS public.:"partition" PARTITION OF public.connetto_oplog_xids FOR VALUES IN (:major);
REVOKE ALL ON TABLE public.:"partition" FROM PUBLIC;
ALTER TABLE public.:"partition" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.:"partition" FORCE ROW LEVEL SECURITY;

\set partition connetto_oplog_refusals_ :major
CREATE TABLE IF NOT EXISTS public.:"partition" PARTITION OF public.connetto_oplog_refusals FOR VALUES IN (:major);
REVOKE ALL ON TABLE public.:"partition" FROM PUBLIC;
ALTER TABLE public.:"partition" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.:"partition" FORCE ROW LEVEL SECURITY;

\set partition connetto_oplog_rules_ :major
CREATE TABLE IF NOT EXISTS public.:"partition" PARTITION OF public.connetto_oplog_rules FOR VALUES IN (:major);
REVOKE ALL ON TABLE public.:"partition" FROM PUBLIC;
ALTER TABLE public.:"partition" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.:"partition" FORCE ROW LEVEL SECURITY;

\set partition connetto_durable_receipts_ :major
CREATE TABLE IF NOT EXISTS public.:"partition" PARTITION OF public.connetto_durable_receipts FOR VALUES IN (:major);
REVOKE ALL ON TABLE public.:"partition" FROM PUBLIC;
ALTER TABLE public.:"partition" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.:"partition" FORCE ROW LEVEL SECURITY;

\set partition connetto_durable_instances_ :major
CREATE TABLE IF NOT EXISTS public.:"partition" PARTITION OF public.connetto_durable_instances FOR VALUES IN (:major);
REVOKE ALL ON TABLE public.:"partition" FROM PUBLIC;
ALTER TABLE public.:"partition" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.:"partition" FORCE ROW LEVEL SECURITY;

\set partition connetto_durable_retirements_ :major
CREATE TABLE IF NOT EXISTS public.:"partition" PARTITION OF public.connetto_durable_retirements FOR VALUES IN (:major);
REVOKE ALL ON TABLE public.:"partition" FROM PUBLIC;
ALTER TABLE public.:"partition" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.:"partition" FORCE ROW LEVEL SECURITY;

\set partition connetto_durable_unread_changes_ :major
CREATE TABLE IF NOT EXISTS public.:"partition" PARTITION OF public.connetto_durable_unread_changes FOR VALUES IN (:major);
REVOKE ALL ON TABLE public.:"partition" FROM PUBLIC;
ALTER TABLE public.:"partition" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.:"partition" FORCE ROW LEVEL SECURITY;

\set partition connetto_durable_notified_changes_ :major
CREATE TABLE IF NOT EXISTS public.:"partition" PARTITION OF public.connetto_durable_notified_changes FOR VALUES IN (:major);
REVOKE ALL ON TABLE public.:"partition" FROM PUBLIC;
ALTER TABLE public.:"partition" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.:"partition" FORCE ROW LEVEL SECURITY;

\set partition connetto_durable_failures_ :major
CREATE TABLE IF NOT EXISTS public.:"partition" PARTITION OF public.connetto_durable_failures FOR VALUES IN (:major);
REVOKE ALL ON TABLE public.:"partition" FROM PUBLIC;
ALTER TABLE public.:"partition" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.:"partition" FORCE ROW LEVEL SECURITY;

RESET ROLE;
