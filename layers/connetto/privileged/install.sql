-- Installs one schema major's publication and reconnect-log and waking-query partitions.
-- Run on PostgreSQL 18 as superuser in one transaction, as `psql -1 -v publication=NAME -v major=N -f install.sql`.
\set ON_ERROR_STOP 1

-- No event trigger survives the install, so only the deployment migration flips the marker.
DROP EVENT TRIGGER IF EXISTS connetto_policy_changes_trigger;
DROP FUNCTION IF EXISTS public.connetto_policy_changes_trigger();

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
ALTER TABLE public.savepoints REPLICA IDENTITY FULL;
ALTER TABLE public.proposals REPLICA IDENTITY FULL;
ALTER TABLE public.revisions REPLICA IDENTITY FULL;
ALTER TABLE public.submission_decisions REPLICA IDENTITY FULL;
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
ALTER TABLE public.claimable_tables REPLICA IDENTITY FULL;
ALTER TABLE public.edit_claims REPLICA IDENTITY FULL;
ALTER TABLE public.co_edited_columns REPLICA IDENTITY FULL;
ALTER TABLE public.field_claims REPLICA IDENTITY FULL;
ALTER TABLE public.co_edited_states REPLICA IDENTITY FULL;
ALTER TABLE public.connetto_file_principal_keys REPLICA IDENTITY FULL;
ALTER TABLE public.connetto_file_attachments REPLICA IDENTITY FULL;
CREATE PUBLICATION :"publication" FOR TABLE
  public.namespaces, public.grantees, public.users, public.platform_operators, public.organizations, public.invitations,
  public.memberships, public.teams, public.team_members, public.resources, public.savepoints, public.proposals,
  public.revisions, public.submission_decisions, public.grants, public.user_grants,
  public.share_links, public.user_blocks, public.apps, public.app_wake_endpoints, public.app_registration_codes, public.app_list_versions,
  public.app_list_entries, public.app_installations, public.installation_permissions, public.installation_blocks, public.installation_optional_tables, public.agent_consents,
  public.app_blocks, public.audit_events, public.platform_audit_events, public.platform_user_blocks, public.login_sessions, public.login_provider_tokens,
  public.device_enrolments, public.device_enrolment_scopes, public.device_certificates, public.device_certificate_numbers, public.revoked_device_certificates, public.account_events, public.claimable_tables, public.edit_claims, public.co_edited_columns, public.field_claims, public.co_edited_states,
  public.connetto_policy_changes, public.connetto_writers, public.connetto_settlements, public.connetto_sync_events,
  public.connetto_sync_event_writes, public.connetto_sync_event_downloads,
  public.connetto_file_principal_keys, public.connetto_file_attachments;
-- PostgreSQL 18 refuses to update or delete a row whose full previous image holds an unpublished generated column.
ALTER PUBLICATION :"publication" SET (publish_generated_columns = stored);
\ir add-major.sql
