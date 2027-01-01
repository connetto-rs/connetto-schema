-- Removes one schema major's publication and reconnect-log and waking-query partitions, and, once no major remains, the full replica
-- identity of the core tables and the file attachments.
-- Run as superuser in one transaction, as `psql -1 -v publication=NAME -v major=N -f uninstall.sql`.
\set ON_ERROR_STOP 1

DROP PUBLICATION :"publication";
\ir drop-major.sql
DO $$
BEGIN
  IF NOT EXISTS (SELECT FROM pg_catalog.pg_inherits WHERE inhparent = 'public.connetto_oplog_entries'::regclass) THEN
    ALTER TABLE public.namespaces REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.grantees REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.users REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.platform_operators REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.organizations REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.invitations REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.memberships REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.teams REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.team_members REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.resources REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.savepoints REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.proposals REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.revisions REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.submission_decisions REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.grants REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.user_grants REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.share_links REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.user_blocks REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.apps REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.app_wake_endpoints REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.app_registration_codes REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.app_list_versions REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.app_list_entries REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.app_installations REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.installation_permissions REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.installation_blocks REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.installation_optional_tables REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.agent_consents REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.app_blocks REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.audit_events REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.platform_audit_events REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.platform_user_blocks REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.login_sessions REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.login_provider_tokens REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.device_enrolments REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.device_enrolment_scopes REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.device_certificates REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.device_certificate_numbers REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.revoked_device_certificates REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.account_events REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.claimable_tables REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.edit_claims REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.co_edited_columns REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.field_claims REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.co_edited_states REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.connetto_file_principal_keys REPLICA IDENTITY DEFAULT;
    ALTER TABLE public.connetto_file_attachments REPLICA IDENTITY DEFAULT;
  END IF;
END
$$;
