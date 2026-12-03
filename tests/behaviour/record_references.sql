\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
SELECT no_plan();
SELECT ok(NOT EXISTS (
  SELECT FROM pg_constraint reference
  JOIN pg_attribute attribute ON attribute.attrelid = reference.conrelid AND attribute.attnum = ANY(reference.conkey)
  WHERE reference.contype = 'f' AND reference.conrelid = records.relation::regclass AND attribute.attname = records.column_name
), format('%s.%s is a durable record without a foreign key', relation, column_name))
FROM (VALUES
  ('organizations', 'created_by_id'),
  ('invitations', 'invited_by_id'), ('invitations', 'accepted_by_id'),
  ('share_links', 'created_by_id'), ('app_registration_codes', 'created_by_id'),
  ('resources', 'created_by_id'), ('resources', 'created_by_installation_id'),
  ('memberships', 'invitation_id'),
  ('user_blocks', 'organization_id'), ('user_blocks', 'user_id'),
  ('installation_blocks', 'organization_id'), ('installation_blocks', 'installation_id'),
  ('app_blocks', 'app_id')
) AS records(relation, column_name);
SELECT * FROM finish();
ROLLBACK;
