-- Installs one schema major's publication and reconnect-log partitions, and the policy-change event trigger once.
-- Run as superuser in one transaction, as `psql -1 -v publication=NAME -v major=N -f install.sql`.
\set ON_ERROR_STOP 1

-- Flips the policy marker after a DDL command that can change the rules connetto follows.
CREATE OR REPLACE FUNCTION public.connetto_policy_changes_trigger() RETURNS event_trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF to_regprocedure('public.connetto_mark_policy_changes()') IS NOT NULL THEN
    PERFORM public.connetto_mark_policy_changes();
  END IF;
END
$$;
REVOKE ALL ON FUNCTION public.connetto_policy_changes_trigger() FROM PUBLIC;
DO $$
BEGIN
  IF NOT EXISTS (SELECT FROM pg_catalog.pg_event_trigger WHERE evtname = 'connetto_policy_changes_trigger') THEN
    CREATE EVENT TRIGGER connetto_policy_changes_trigger ON ddl_command_end
      WHEN TAG IN ('CREATE FUNCTION', 'ALTER FUNCTION', 'DROP FUNCTION', 'ALTER ROUTINE', 'DROP ROUTINE', 'GRANT', 'REVOKE')
      EXECUTE FUNCTION public.connetto_policy_changes_trigger();
  END IF;
END
$$;

ALTER TABLE public.namespaces REPLICA IDENTITY FULL;
ALTER TABLE public.grantees REPLICA IDENTITY FULL;
ALTER TABLE public.users REPLICA IDENTITY FULL;
ALTER TABLE public.platform_operators REPLICA IDENTITY FULL;
ALTER TABLE public.organizations REPLICA IDENTITY FULL;
ALTER TABLE public.invitations REPLICA IDENTITY FULL;
ALTER TABLE public.memberships REPLICA IDENTITY FULL;
ALTER TABLE public.teams REPLICA IDENTITY FULL;
ALTER TABLE public.team_members REPLICA IDENTITY FULL;
ALTER TABLE public.resources REPLICA IDENTITY FULL;
ALTER TABLE public.grants REPLICA IDENTITY FULL;
ALTER TABLE public.user_grants REPLICA IDENTITY FULL;
ALTER TABLE public.share_links REPLICA IDENTITY FULL;
ALTER TABLE public.user_blocks REPLICA IDENTITY FULL;
ALTER TABLE public.apps REPLICA IDENTITY FULL;
ALTER TABLE public.app_wake_endpoints REPLICA IDENTITY FULL;
ALTER TABLE public.app_registration_codes REPLICA IDENTITY FULL;
ALTER TABLE public.app_list_versions REPLICA IDENTITY FULL;
ALTER TABLE public.app_list_entries REPLICA IDENTITY FULL;
ALTER TABLE public.app_installations REPLICA IDENTITY FULL;
ALTER TABLE public.installation_permissions REPLICA IDENTITY FULL;
ALTER TABLE public.installation_blocks REPLICA IDENTITY FULL;
ALTER TABLE public.installation_optional_tables REPLICA IDENTITY FULL;
ALTER TABLE public.agent_consents REPLICA IDENTITY FULL;
ALTER TABLE public.app_blocks REPLICA IDENTITY FULL;
ALTER TABLE public.audit_events REPLICA IDENTITY FULL;
ALTER TABLE public.platform_audit_events REPLICA IDENTITY FULL;
ALTER TABLE public.platform_user_blocks REPLICA IDENTITY FULL;
ALTER TABLE public.login_sessions REPLICA IDENTITY FULL;
ALTER TABLE public.login_provider_tokens REPLICA IDENTITY FULL;
ALTER TABLE public.device_enrolments REPLICA IDENTITY FULL;
ALTER TABLE public.device_enrolment_scopes REPLICA IDENTITY FULL;
ALTER TABLE public.device_certificates REPLICA IDENTITY FULL;
ALTER TABLE public.device_certificate_numbers REPLICA IDENTITY FULL;
ALTER TABLE public.revoked_device_certificates REPLICA IDENTITY FULL;
ALTER TABLE public.account_events REPLICA IDENTITY FULL;
ALTER TABLE public.connetto_file_principal_keys REPLICA IDENTITY FULL;
ALTER TABLE public.connetto_file_attachments REPLICA IDENTITY FULL;
CREATE PUBLICATION :"publication" FOR TABLE
  public.namespaces, public.grantees, public.users, public.platform_operators, public.organizations, public.invitations,
  public.memberships, public.teams, public.team_members, public.resources, public.grants, public.user_grants,
  public.share_links, public.user_blocks, public.apps, public.app_wake_endpoints, public.app_registration_codes, public.app_list_versions,
  public.app_list_entries, public.app_installations, public.installation_permissions, public.installation_blocks, public.installation_optional_tables, public.agent_consents,
  public.app_blocks, public.audit_events, public.platform_audit_events, public.platform_user_blocks, public.login_sessions, public.login_provider_tokens,
  public.device_enrolments, public.device_enrolment_scopes, public.device_certificates, public.device_certificate_numbers, public.revoked_device_certificates, public.account_events,
  public.connetto_policy_changes, public.connetto_writers, public.connetto_settlements, public.connetto_sync_events,
  public.connetto_file_principal_keys, public.connetto_file_attachments;
SELECT public.connetto_oplog_add_major(:'major'::BIGINT);
