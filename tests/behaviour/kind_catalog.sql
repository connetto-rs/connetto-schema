\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
SELECT no_plan();

CREATE TEMP TABLE expected_access (
  kind TEXT NOT NULL,
  relation TEXT NOT NULL,
  readable TEXT[] NOT NULL DEFAULT '{}',
  insertable TEXT[] NOT NULL DEFAULT '{}',
  updatable TEXT[] NOT NULL DEFAULT '{}',
  deletable BOOLEAN NOT NULL DEFAULT FALSE,
  PRIMARY KEY (kind, relation)
);

INSERT INTO expected_access (kind, relation, readable, insertable, updatable, deletable)
SELECT 'authenticated', relation, ARRAY['*'], insertable, updatable, deletable
FROM (VALUES
  ('namespaces', '{}'::TEXT[], '{}'::TEXT[], FALSE),
  ('grantees', '{}', '{}', FALSE),
  ('users', '{}', '{agent_share_percent}', FALSE),
  ('organizations', '{namespace_id,id,created_by_id}', '{}', TRUE),
  ('memberships', '{*}', '{state}', TRUE),
  ('invitations', '{namespace_id,id,organization_namespace_id,organization_id,email,expires_at,invited_by_id}', '{}', TRUE),
  ('teams', '{*}', '{parent_namespace_id,parent_id}', TRUE),
  ('team_members', '{*}', '{team_role}', TRUE),
  ('resources', '{namespace_id,id,kind,organization_namespace_id,organization_id,parent_namespace_id,parent_id,parent_kind,created_by_id,archived_at,writers_can_share}', '{parent_namespace_id,parent_id,archived_at,writers_can_share}', TRUE),
  ('savepoints', '{}', '{}', FALSE),
  ('proposals', '{}', '{}', FALSE),
  ('revisions', '{}', '{}', FALSE),
  ('submission_decisions', '{}', '{}', FALSE),
  ('grants', '{resource_namespace_id,resource_id,resource_kind,organization_namespace_id,organization_id,grantee_namespace_id,grantee_id,grantee_kind,role,expires_at}', '{role,expires_at}', TRUE),
  ('user_grants', '{resource_namespace_id,resource_id,resource_kind,organization_namespace_id,organization_id,user_id,role,expires_at}', '{role,expires_at}', TRUE),
  ('share_links', '{*}', '{revoked_at,expires_at}', TRUE),
  ('user_blocks', '{*}', '{expires_at}', TRUE),
  ('installation_blocks', '{*}', '{expires_at}', TRUE),
  ('apps', '{namespace_id,id,organization_namespace_id,organization_id,name,listed}', '{name,listed}', TRUE),
  ('app_wake_endpoints', '{*}', '{wake_url}', TRUE),
  ('app_installations', '{namespace_id,id,app_namespace_id,app_id,organization_namespace_id,organization_id,owned_namespace_id,accepted_version}', '{accepted_version}', TRUE),
  ('installation_permissions', '{*}', '{}', TRUE),
  ('audit_events', '{}', '{}', FALSE),
  ('platform_operators', '{}', '{}', FALSE),
  ('platform_audit_events', '{}', '{}', FALSE),
  ('app_registration_codes', '{*}', '{}', FALSE),
  ('app_list_versions', '{}', '{}', FALSE),
  ('app_list_entries', '{}', '{}', FALSE),
  ('installation_optional_tables', '{*}', '{}', TRUE),
  ('agent_consents', '{*}', '{expires_at,allowance_percent}', TRUE),
  ('app_blocks', '{*}', '{expires_at}', TRUE)
) AS expected(relation, insertable, updatable, deletable);
INSERT INTO expected_access(kind,relation,readable,insertable,updatable,deletable) VALUES
  ('authenticated','platform_user_blocks','{*}','{*}','{expires_at}',TRUE),
  ('authenticated','login_sessions','{id,user_id,idle_deadline,absolute_deadline,revoked_at,created_at,refreshed_at,provider,issuer}','{}','{}',FALSE),
  ('authenticated','login_provider_tokens','{}','{}','{}',FALSE),
  ('authenticated','device_enrolments','{id,user_id,session_id,enrolled_at,last_seen,revoked_at,public_key,attestation,unrestricted}','{}','{}',FALSE),
  ('authenticated','device_enrolment_scopes','{*}','{}','{}',FALSE),
  ('authenticated','device_certificates','{*}','{}','{}',FALSE),
  ('authenticated','device_certificate_numbers','{}','{}','{}',FALSE),
  ('authenticated','revoked_device_certificates','{}','{}','{}',FALSE),
  ('authenticated','account_events','{*}','{}','{}',FALSE),
  ('delegated','platform_user_blocks','{*}','{}','{}',FALSE),
  ('authenticated','claimable_tables','{*}','{}','{}',FALSE),
  ('authenticated','co_edited_columns','{*}','{}','{}',FALSE),
  ('bot_installation','claimable_tables','{*}','{}','{}',FALSE),
  ('bot_installation','co_edited_columns','{*}','{}','{}',FALSE),
  ('delegated','claimable_tables','{*}','{}','{}',FALSE),
  ('delegated','co_edited_columns','{*}','{}','{}',FALSE),
  ('authenticated','edit_claims','{*}','{namespace_id,id,organization_namespace_id,organization_id,resource_namespace_id,resource_id,resource_kind,user_id,installation_namespace_id,installation_id,holding,started_at,expires_at}','{expires_at}',TRUE),
  ('bot_installation','edit_claims','{*}','{namespace_id,id,organization_namespace_id,organization_id,resource_namespace_id,resource_id,resource_kind,user_id,installation_namespace_id,installation_id,holding,started_at,expires_at}','{expires_at}',TRUE),
  ('delegated','edit_claims','{*}','{namespace_id,id,organization_namespace_id,organization_id,resource_namespace_id,resource_id,resource_kind,user_id,installation_namespace_id,installation_id,holding,started_at,expires_at}','{expires_at}',TRUE),
  ('authenticated','field_claims','{*}','{namespace_id,id,organization_namespace_id,organization_id,resource_namespace_id,resource_id,resource_kind,user_id,installation_namespace_id,installation_id,table_schema,table_name,column_name,row_namespace_id,row_id,started_at,expires_at}','{expires_at}',TRUE),
  ('bot_installation','field_claims','{*}','{namespace_id,id,organization_namespace_id,organization_id,resource_namespace_id,resource_id,resource_kind,user_id,installation_namespace_id,installation_id,table_schema,table_name,column_name,row_namespace_id,row_id,started_at,expires_at}','{expires_at}',TRUE),
  ('delegated','field_claims','{*}','{namespace_id,id,organization_namespace_id,organization_id,resource_namespace_id,resource_id,resource_kind,user_id,installation_namespace_id,installation_id,table_schema,table_name,column_name,row_namespace_id,row_id,started_at,expires_at}','{expires_at}',TRUE),
  ('authenticated','co_edited_states','{*}','{resource_namespace_id,resource_id,row_namespace_id,row_id,table_schema,table_name,column_name,organization_namespace_id,organization_id,resource_kind,state,live_updated_at,updated_at}','{state,live_updated_at,updated_at}',FALSE),
  ('bot_installation','co_edited_states','{*}','{resource_namespace_id,resource_id,row_namespace_id,row_id,table_schema,table_name,column_name,organization_namespace_id,organization_id,resource_kind,state,live_updated_at,updated_at}','{state,live_updated_at,updated_at}',FALSE),
  ('delegated','co_edited_states','{*}','{resource_namespace_id,resource_id,row_namespace_id,row_id,table_schema,table_name,column_name,organization_namespace_id,organization_id,resource_kind,state,live_updated_at,updated_at}','{state,live_updated_at,updated_at}',FALSE);

INSERT INTO expected_access
SELECT kinds.kind, relation, readable,
  CASE WHEN relation IN ('organizations', 'memberships') THEN '{}'::TEXT[]
    WHEN relation = 'resources' AND kinds.kind = 'bot_installation'
      THEN array_remove(insertable, 'created_by_id') || ARRAY['created_by_installation_namespace_id', 'created_by_installation_id']
    WHEN relation = 'resources' AND kinds.kind = 'delegated'
      THEN insertable || ARRAY['created_by_installation_namespace_id', 'created_by_installation_id']
    ELSE insertable END,
  CASE WHEN relation = 'users' THEN '{}'::TEXT[] ELSE updatable END,
  deletable
FROM expected_access
CROSS JOIN unnest(ARRAY['bot_installation', 'delegated']) AS kinds(kind)
WHERE expected_access.kind = 'authenticated'
  AND relation IN ('namespaces', 'grantees', 'users', 'organizations', 'memberships', 'teams', 'team_members',
    'resources', 'savepoints', 'proposals', 'revisions', 'submission_decisions', 'grants', 'user_grants',
    'user_blocks', 'installation_blocks', 'audit_events');

INSERT INTO expected_access (kind, relation, readable)
SELECT 'anon', relation, ARRAY['*']
FROM unnest(ARRAY['grantees', 'grants', 'namespaces', 'organizations', 'resources', 'savepoints', 'proposals', 'revisions', 'submission_decisions', 'share_links', 'teams', 'apps', 'app_list_versions', 'app_list_entries', 'installation_blocks', 'installation_permissions']) AS relations(relation);

INSERT INTO expected_access (kind, relation, readable)
SELECT kind, relation, ARRAY['*']
FROM unnest(ARRAY['bot', 'bot_installation']) AS kinds(kind)
CROSS JOIN unnest(ARRAY['apps', 'app_installations', 'app_list_versions', 'app_list_entries', 'installation_optional_tables', 'app_blocks']) AS relations(relation);

INSERT INTO expected_access (kind, relation, readable)
VALUES ('bot_installation', 'installation_permissions', '{*}'),
  ('delegated', 'installation_permissions', '{*}'),
  ('delegated', 'agent_consents', '{*}'),
  ('delegated', 'app_installations', '{*}'),
  ('delegated', 'app_blocks', '{*}');
INSERT INTO expected_access (kind, relation, readable, updatable, deletable)
VALUES ('bot_installation', 'invitations', '{*}', '{}', TRUE),
  ('bot_installation', 'share_links', '{*}', '{revoked_at,expires_at}', TRUE);
-- The connetto layer, when applied, opens only file attachments, the state of attached files and each principal's own key to caller kinds.
INSERT INTO expected_access (kind, relation)
SELECT 'authenticated', relation
FROM unnest(ARRAY['connetto_epoch', 'connetto_policy_changes', 'connetto_writers', 'connetto_settlements', 'connetto_session_writers',
  'connetto_courier_notices', 'connetto_sync_events', 'connetto_sync_event_writes', 'connetto_sync_event_downloads',
  'connetto_oplog_entries', 'connetto_oplog_commits', 'connetto_oplog_xids',
  'connetto_oplog_refusals', 'connetto_oplog_rules', 'connetto_durable_receipts', 'connetto_durable_instances', 'connetto_durable_retirements',
  'connetto_durable_unread_changes', 'connetto_durable_notified_changes', 'connetto_durable_failures', 'connetto_file_manifest_chunks', 'connetto_file_chunks',
  'connetto_file_traffic_days']) AS relations(relation)
WHERE to_regclass('public.' || relation) IS NOT NULL;
INSERT INTO expected_access (kind, relation, readable, insertable, deletable)
SELECT kind, relation, readable, insertable, deletable
FROM unnest(ARRAY['anon', 'authenticated', 'bot_installation', 'delegated']) AS kinds(kind)
CROSS JOIN (VALUES
  ('connetto_file_attachments', '{*}'::TEXT[],
    '{organization_namespace_id,organization_id,resource_namespace_id,resource_id,file_id,attached_by_user_id,attached_by_key}'::TEXT[],
    TRUE),
  ('connetto_file_manifests', '{id,file_id,total_len,committed,lost,created_at}', '{}', FALSE),
  ('connetto_file_principal_keys', '{*}', '{}', FALSE)
) AS file_access(relation, readable, insertable, deletable)
WHERE to_regclass('public.' || relation) IS NOT NULL;


CREATE TEMP VIEW application_relations AS
SELECT relation.oid, relation.relname
FROM pg_class relation JOIN pg_namespace namespace ON namespace.oid = relation.relnamespace
WHERE namespace.nspname = 'public' AND relation.relkind IN ('r', 'p', 'v', 'm', 'f');

SELECT set_eq(
  'SELECT relname::TEXT FROM application_relations',
  $$SELECT relation FROM expected_access WHERE kind = 'authenticated'$$,
  'every application table and view has an explicit matrix entry');

SELECT is(has_column_privilege(kinds.kind, relation.oid, attribute.attnum, privilege),
  COALESCE('*' = ANY(allowed) OR attribute.attname = ANY(allowed), FALSE),
  format('%s %s.%s %s', kinds.kind, relation.relname, attribute.attname, privilege))
FROM application_relations relation
JOIN pg_attribute attribute ON attribute.attrelid = relation.oid AND attribute.attnum > 0 AND NOT attribute.attisdropped
CROSS JOIN unnest(ARRAY['anon', 'authenticated', 'bot_installation', 'bot', 'delegated', 'app_registrar']) AS kinds(kind)
LEFT JOIN expected_access expected ON expected.kind = kinds.kind AND expected.relation = relation.relname
CROSS JOIN LATERAL (VALUES ('SELECT', readable), ('INSERT', insertable), ('UPDATE', updatable), ('REFERENCES', '{}'::TEXT[])) AS permissions(privilege, allowed)
ORDER BY kinds.kind, relation.relname, attribute.attnum, privilege;

SELECT is(has_table_privilege(kinds.kind, relation.oid, privilege), COALESCE(allowed, FALSE),
  format('%s %s %s', kinds.kind, relation.relname, privilege))
FROM application_relations relation
CROSS JOIN unnest(ARRAY['anon', 'authenticated', 'bot_installation', 'bot', 'delegated', 'app_registrar']) AS kinds(kind)
LEFT JOIN expected_access expected ON expected.kind = kinds.kind AND expected.relation = relation.relname
CROSS JOIN LATERAL (VALUES ('SELECT', '*' = ANY(readable)), ('INSERT', '*' = ANY(insertable)),
  ('UPDATE', '*' = ANY(updatable)), ('DELETE', deletable), ('REFERENCES', FALSE), ('TRIGGER', FALSE),
  ('TRUNCATE', FALSE), ('MAINTAIN', FALSE)) AS permissions(privilege, allowed)
ORDER BY kinds.kind, relation.relname, privilege;

SELECT ok(NOT EXISTS (
  SELECT FROM pg_class catalog
  CROSS JOIN LATERAL aclexplode(catalog.relacl) permission
  WHERE catalog.oid = relation.oid AND (permission.grantee = 0 OR permission.is_grantable AND permission.grantee IN (
    SELECT oid FROM pg_roles WHERE rolname IN ('anon', 'authenticated', 'bot_installation', 'bot', 'delegated', 'app_registrar')))
), relation.relname || ' has no PUBLIC table access or caller grant options')
FROM application_relations relation;

SELECT ok(NOT EXISTS (
  SELECT FROM pg_attribute attribute CROSS JOIN LATERAL aclexplode(attribute.attacl) permission
  WHERE attribute.attrelid = relation.oid AND (permission.grantee = 0 OR permission.is_grantable AND permission.grantee IN (
    SELECT oid FROM pg_roles WHERE rolname IN ('anon', 'authenticated', 'bot_installation', 'bot', 'delegated', 'app_registrar')))
), relation.relname || ' has no PUBLIC column access or caller grant options')
FROM application_relations relation;

CREATE TEMP TABLE expected_helpers (kind TEXT, signature TEXT, PRIMARY KEY (kind, signature));
INSERT INTO expected_helpers
SELECT kind, signature
FROM unnest(ARRAY['anon', 'authenticated', 'bot_installation', 'delegated']) AS kinds(kind)
CROSS JOIN unnest(ARRAY[
  'authz.blocking_organizations()', 'authz.caller_namespace()', 'authz.capped_kinds(authz.role)',
  'authz.member_organizations()', 'authz.caller_grantees()', 'authz.granted_resources(authz.role,boolean)',
  'authz.residual_read_resources(authz.role,boolean)', 'authz.resource_organizations(authz.role)',
  'authz.organization_resources_with(authz.resource_kind,authz.role)',
  'authz.organization_kinds_with(authz.role)', 'authz.writer_sharable_resources()',
  'authz.co_member_users()', 'authz.administered_teams()', 'authz.team_admin_organizations()',
  'authz.organizations_reaching(authz.role)', 'authz.organizations_with(authz.role)', 'authz.founded_organizations()',
  'authz.user_id()', 'authz.acting_installation_id()', 'authz.acting_installation_namespace_id()', 'authz.max_tree_depth()'
]) AS helpers(signature);
INSERT INTO expected_helpers
SELECT kind, 'authz.caller_id()' FROM unnest(ARRAY['authenticated', 'bot_installation', 'delegated']) AS kinds(kind);
INSERT INTO expected_helpers
SELECT kind, 'authz.visible_installations()' FROM unnest(ARRAY['authenticated', 'bot_installation', 'delegated']) AS kinds(kind);
INSERT INTO expected_helpers
SELECT kind, signature
FROM unnest(ARRAY['authenticated', 'bot_installation', 'delegated']) AS kinds(kind)
CROSS JOIN unnest(ARRAY['authz.newest_revision_of(uuid,uuid)', 'authz.newest_revisions(uuid[],uuid[])',
  'authz.require_visible_recipients(uuid[],uuid[],uuid[])', 'authz.edit_claim_expiry()']) AS helpers(signature);
INSERT INTO expected_helpers VALUES
  ('anon', 'authz.visible_apps()'), ('authenticated', 'authz.visible_apps()'),
  ('app_registrar', 'authz.redeem_registration_code(bytea,bytea,jsonb)'),
  ('app_registrar', 'authz.publish_list_version(uuid,uuid,bigint,jsonb)'),
  ('app_registrar', 'authz.refuse_repeatable_read()');
INSERT INTO expected_helpers VALUES
  ('authenticated','authz.user_unblocked()'),('bot_installation','authz.user_unblocked()'),('delegated','authz.user_unblocked()');
INSERT INTO expected_helpers VALUES
  ('authenticated', 'authz.pending_invitations()'), ('authenticated', 'authz.invited_organizations()'), ('authenticated', 'authz.is_platform_operator()'),
  ('authenticated', 'authz.verified_email()'), ('authenticated', 'authz.link_ids()'), ('anon', 'authz.link_ids()'),
  ('authenticated', 'authz.scope_allows(text,authz.list_verb)'),
  ('bot_installation', 'authz.scope_allows(text,authz.list_verb)'), ('delegated', 'authz.scope_allows(text,authz.list_verb)'),
  ('delegated', 'authz.has_live_consent()'), ('bot', 'authz.app_unblocked()'),
  ('bot_installation', 'authz.app_unblocked()'), ('delegated', 'authz.app_unblocked()');
INSERT INTO expected_helpers
SELECT kind, signature
FROM unnest(ARRAY['anon', 'authenticated', 'bot_installation', 'bot', 'delegated']) AS kinds(kind)
CROSS JOIN unnest(ARRAY['authz.refuse_repeatable_read()', 'authz.list_allows(text,authz.list_verb)', 'authz.caller_kind()']) AS helpers(signature);
INSERT INTO expected_helpers
SELECT kind, signature
FROM unnest(ARRAY['bot', 'bot_installation', 'delegated']) AS kinds(kind)
CROSS JOIN unnest(ARRAY['authz.acting_app_namespace_id()', 'authz.acting_app_id()']) AS helpers(signature);

SELECT ok(to_regprocedure(signature) IS NOT NULL, signature || ' exists')
FROM (SELECT DISTINCT signature FROM expected_helpers) helpers ORDER BY signature;

SELECT is(has_function_privilege(kind, routine.oid, 'EXECUTE'),
  EXISTS (SELECT FROM expected_helpers expected WHERE expected.kind = kinds.kind AND to_regprocedure(signature) = routine.oid),
  format('%s executes %s', kind, routine.oid::regprocedure))
FROM pg_proc routine JOIN pg_namespace namespace ON namespace.oid = routine.pronamespace
CROSS JOIN unnest(ARRAY['anon', 'authenticated', 'bot_installation', 'bot', 'delegated', 'app_registrar']) AS kinds(kind)
WHERE namespace.nspname IN ('authz', 'authz_private', 'authz_write')
ORDER BY kind, routine.oid::regprocedure::TEXT;

SELECT is(EXISTS (
  SELECT FROM aclexplode(COALESCE(routine.proacl, acldefault('f', routine.proowner))) permission
  WHERE permission.grantee = 0 AND permission.privilege_type = 'EXECUTE'
), routine.oid = 'authz.refuse_repeatable_read()'::regprocedure,
  format('PUBLIC executes only the isolation guard, checking %s', routine.oid::regprocedure))
FROM pg_proc routine JOIN pg_namespace namespace ON namespace.oid = routine.pronamespace
WHERE namespace.nspname IN ('authz', 'authz_private', 'authz_write')
ORDER BY routine.oid::regprocedure::TEXT;

SELECT ok(NOT has_function_privilege(kind, routine.oid, 'EXECUTE WITH GRANT OPTION'),
  format('%s cannot grant execution of %s', kind, routine.oid::regprocedure))
FROM pg_proc routine JOIN pg_namespace namespace ON namespace.oid = routine.pronamespace
CROSS JOIN unnest(ARRAY['anon', 'authenticated', 'bot_installation', 'bot', 'delegated', 'app_registrar']) AS kinds(kind)
WHERE namespace.nspname IN ('authz', 'authz_private', 'authz_write')
ORDER BY kind, routine.oid::regprocedure::TEXT;

SELECT ok(NOT has_table_privilege(kind, 'namespaces', 'DELETE'),
  kind || ' cannot delete a permanent namespace')
FROM unnest(ARRAY['anon', 'authenticated', 'bot', 'bot_installation', 'delegated',
  'authz_owner', 'authz_writer', 'identity_writer', 'app_registrar']) AS kinds(kind);

SELECT * FROM finish();
ROLLBACK;
