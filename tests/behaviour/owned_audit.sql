\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(6);
\set creator '10000000-0000-7000-8000-000000000001'
\set organization '20000000-0000-7000-8000-000000000001'
\set project '40000000-0000-7000-8000-000000000001'
\set root '50000000-0000-7000-8000-000000000001'
SELECT pg_temp.provision(:'creator');
SELECT pg_temp.namespace_of(:'creator') AS namespace \gset
SELECT pg_temp.act(:'creator');
SELECT pg_temp.found_organization(:'namespace', :'organization');
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
VALUES (:'namespace', :'project', 'project', :'namespace', :'organization', :'namespace', :'organization', 'organization', NULL),
  (:'namespace', :'root', 'ownable', :'namespace', :'organization', :'namespace', :'project', 'project', :'creator');

-- An extension table whose rows belong to a root.
CREATE TABLE extension_steps (
  root_namespace_id UUID NOT NULL,
  root_id UUID NOT NULL,
  root_kind authz.resource_kind NOT NULL,
  organization_namespace_id UUID,
  organization_id UUID,
  instruction TEXT NOT NULL
);
CREATE TRIGGER extension_steps_audit AFTER INSERT OR UPDATE OR DELETE ON extension_steps
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_owned_audit_event('root_namespace_id', 'root_id', 'root_kind');
-- The events of the extension table, each on the root and organization its row names.
CREATE VIEW extension_events AS
SELECT operation::TEXT, actor_id, organization_id, resource_id, resource_kind::TEXT,
  old_row ->> 'instruction' AS old_instruction, new_row ->> 'instruction' AS new_instruction
FROM audit_events WHERE table_name = 'extension_steps';

INSERT INTO extension_steps VALUES (:'namespace', :'root', 'ownable', :'namespace', :'organization', 'boil');
SELECT results_eq('SELECT * FROM extension_events',
  format('VALUES (%L, %L::UUID, %L::UUID, %L::UUID, %L, NULL, %L)', 'INSERT', :'creator', :'organization', :'root', 'ownable', 'boil'),
  'an insertion is recorded on the root its row names');
UPDATE extension_steps SET instruction = 'simmer';
SELECT results_eq($$SELECT * FROM extension_events WHERE operation = 'UPDATE'$$,
  format('VALUES (%L, %L::UUID, %L::UUID, %L::UUID, %L, %L, %L)', 'UPDATE', :'creator', :'organization', :'root', 'ownable', 'boil', 'simmer'),
  'an update is recorded with both row images');
DELETE FROM extension_steps;
SELECT results_eq($$SELECT * FROM extension_events WHERE operation = 'DELETE'$$,
  format('VALUES (%L, %L::UUID, %L::UUID, %L::UUID, %L, %L, NULL)', 'DELETE', :'creator', :'organization', :'root', 'ownable', 'simmer'),
  'a deletion is recorded with the row it removed');

INSERT INTO extension_steps VALUES (:'namespace', :'root', 'ownable', NULL, NULL, 'serve');
SELECT is((SELECT count(*) FROM extension_events), 3::BIGINT, 'a row of no organization leaves no event');

CREATE TABLE extension_notes (LIKE extension_steps);
CREATE TRIGGER extension_notes_audit AFTER INSERT ON extension_notes
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_owned_audit_event('root_namespace_id', 'root_id', 'kind');
SELECT throws_ok(format('INSERT INTO extension_notes VALUES (%L, %L, %L, %L, %L, %L)',
  :'namespace', :'root', 'ownable', :'namespace', :'organization', 'boil'), '23514', NULL,
  'a trigger naming a missing kind column records nothing');
SELECT ok(NOT has_function_privilege('authenticated', 'authz_write.record_owned_audit_event()', 'EXECUTE'),
  'clients never call the audit function');

SELECT * FROM finish();
ROLLBACK;
