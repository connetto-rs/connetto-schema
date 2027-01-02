\set ON_ERROR_STOP 1
SET ROLE connetto_layer_owner;

\set partition connetto_oplog_entries_ :major
SELECT to_regclass('public.' || :'partition') IS NOT NULL AS present \gset
\if :present
ALTER TABLE public.connetto_oplog_entries DETACH PARTITION public.:"partition";
DROP TABLE public.:"partition";
\endif

\set partition connetto_oplog_commits_ :major
SELECT to_regclass('public.' || :'partition') IS NOT NULL AS present \gset
\if :present
ALTER TABLE public.connetto_oplog_commits DETACH PARTITION public.:"partition";
DROP TABLE public.:"partition";
\endif

\set partition connetto_oplog_xids_ :major
SELECT to_regclass('public.' || :'partition') IS NOT NULL AS present \gset
\if :present
ALTER TABLE public.connetto_oplog_xids DETACH PARTITION public.:"partition";
DROP TABLE public.:"partition";
\endif

\set partition connetto_oplog_refusals_ :major
SELECT to_regclass('public.' || :'partition') IS NOT NULL AS present \gset
\if :present
ALTER TABLE public.connetto_oplog_refusals DETACH PARTITION public.:"partition";
DROP TABLE public.:"partition";
\endif

\set partition connetto_oplog_rules_ :major
SELECT to_regclass('public.' || :'partition') IS NOT NULL AS present \gset
\if :present
ALTER TABLE public.connetto_oplog_rules DETACH PARTITION public.:"partition";
DROP TABLE public.:"partition";
\endif

\set partition connetto_durable_receipts_ :major
SELECT to_regclass('public.' || :'partition') IS NOT NULL AS present \gset
\if :present
ALTER TABLE public.connetto_durable_receipts DETACH PARTITION public.:"partition";
DROP TABLE public.:"partition";
\endif

\set partition connetto_durable_retirements_ :major
SELECT to_regclass('public.' || :'partition') IS NOT NULL AS present \gset
\if :present
ALTER TABLE public.connetto_durable_retirements DETACH PARTITION public.:"partition";
DROP TABLE public.:"partition";
\endif

\set partition connetto_durable_notified_changes_ :major
SELECT to_regclass('public.' || :'partition') IS NOT NULL AS present \gset
\if :present
ALTER TABLE public.connetto_durable_notified_changes DETACH PARTITION public.:"partition";
DROP TABLE public.:"partition";
\endif

\set partition connetto_durable_unread_changes_ :major
SELECT to_regclass('public.' || :'partition') IS NOT NULL AS present \gset
\if :present
ALTER TABLE public.connetto_durable_unread_changes DETACH PARTITION public.:"partition";
DROP TABLE public.:"partition";
\endif

\set partition connetto_durable_failures_ :major
SELECT to_regclass('public.' || :'partition') IS NOT NULL AS present \gset
\if :present
ALTER TABLE public.connetto_durable_failures DETACH PARTITION public.:"partition";
DROP TABLE public.:"partition";
\endif

\set partition connetto_durable_instances_ :major
SELECT to_regclass('public.' || :'partition') IS NOT NULL AS present \gset
\if :present
ALTER TABLE public.connetto_durable_instances DETACH PARTITION public.:"partition";
DROP TABLE public.:"partition";
\endif

RESET ROLE;
