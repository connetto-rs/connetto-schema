\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../fixture.sql
SELECT plan(4);
\set creator '10000000-0000-7000-8000-000000000001'
\set other_creator '10000000-0000-7000-8000-000000000002'
\set organization '20000000-0000-7000-8000-000000000001'
\set other_organization '20000000-0000-7000-8000-000000000002'
\set project '40000000-0000-7000-8000-000000000001'
\set other_project '40000000-0000-7000-8000-000000000002'
\set ownable '50000000-0000-7000-8000-000000000001'
\set other_ownable '50000000-0000-7000-8000-000000000002'
\set missing_ownable '50000000-0000-7000-8000-000000000009'
SELECT pg_temp.provision(:'creator', :'other_creator');
SELECT pg_temp.namespace_of(:'creator') AS namespace, pg_temp.namespace_of(:'other_creator') AS other_namespace \gset
SELECT pg_temp.act(:'creator');
SELECT pg_temp.found_organization(:'namespace', :'organization');
SELECT pg_temp.act(:'other_creator');
SELECT pg_temp.found_organization(:'other_namespace', :'other_organization');
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
VALUES
  (:'namespace', :'project', 'project', :'namespace', :'organization', :'namespace', :'organization', 'organization', NULL),
  (:'namespace', :'ownable', 'ownable', :'namespace', :'organization', :'namespace', :'project', 'project', :'creator'),
  (:'other_namespace', :'other_project', 'project', :'other_namespace', :'other_organization', :'other_namespace', :'other_organization', 'organization', NULL),
  (:'other_namespace', :'other_ownable', 'ownable', :'other_namespace', :'other_organization', :'other_namespace', :'other_project', 'project', :'other_creator');

-- An extension table whose rows name a live resource of their organization with its project.
CREATE TABLE extension_copies (
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  live_namespace_id UUID NOT NULL,
  live_id UUID NOT NULL,
  project_namespace_id UUID NOT NULL,
  project_id UUID NOT NULL,
  CONSTRAINT extension_copies_live_fkey
    FOREIGN KEY (organization_namespace_id, organization_id, live_namespace_id, live_id, project_namespace_id, project_id)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, parent_namespace_id, parent_id)
    ON UPDATE CASCADE ON DELETE CASCADE
);

SELECT lives_ok(format('INSERT INTO extension_copies VALUES (%L, %L, %L, %L, %L, %L)',
  :'namespace', :'organization', :'namespace', :'ownable', :'namespace', :'project'),
  'a row names a resource of its organization with its project');
SELECT lives_ok(format('INSERT INTO extension_copies VALUES (%L, %L, %L, %L, %L, %L)',
  :'other_namespace', :'other_organization', :'other_namespace', :'other_ownable', :'other_namespace', :'other_project'),
  'a row of the other organization names its own');
SELECT throws_ok(format('INSERT INTO extension_copies VALUES (%L, %L, %L, %L, %L, %L)',
  :'namespace', :'organization', :'other_namespace', :'other_ownable', :'other_namespace', :'other_project'),
  '23503', 'insert or update on table "extension_copies" violates foreign key constraint "extension_copies_live_fkey"',
  'a resource of another organization named with its project is refused at once');
SELECT throws_ok(format('INSERT INTO extension_copies VALUES (%L, %L, %L, %L, %L, %L)',
  :'namespace', :'organization', :'other_namespace', :'missing_ownable', :'other_namespace', :'other_project'),
  '23503', 'insert or update on table "extension_copies" violates foreign key constraint "extension_copies_live_fkey"',
  'a missing resource is refused alike');

SELECT * FROM finish();
ROLLBACK;
