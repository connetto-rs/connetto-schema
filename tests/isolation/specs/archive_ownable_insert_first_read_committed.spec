setup
{
  INSERT INTO users (id) VALUES ('00000000-0000-0000-0000-000000000002');
  SET app.user_id = '00000000-0000-0000-0000-000000000002';
  BEGIN;
  INSERT INTO organizations (namespace_id, id, created_by_id) VALUES ((SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002');
  INSERT INTO resources (id, kind, organization_namespace_id, organization_id, namespace_id) VALUES ('00000000-0000-0000-0000-000000000001', 'organization', (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000001', (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'));
  INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES ((SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002', 'active');
  COMMIT;
  BEGIN;
  INSERT INTO resources (organization_namespace_id, organization_id, id, kind, parent_id, parent_kind, namespace_id, parent_namespace_id)
  VALUES ((SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000003', 'folder', '00000000-0000-0000-0000-000000000001', 'organization', (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'));
  INSERT INTO resources (organization_namespace_id, organization_id, id, kind, parent_id, parent_kind, namespace_id, parent_namespace_id)
  VALUES ((SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000004', 'project', '00000000-0000-0000-0000-000000000003', 'folder', (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'));
  COMMIT;
}

session archiver
setup { SET statement_timeout = '20s'; SET app.user_id = '00000000-0000-0000-0000-000000000002'; SET ROLE authenticated; }
step archiver_begin { BEGIN ISOLATION LEVEL READ COMMITTED; }
step archiver_archive { UPDATE resources SET archived_at = now() WHERE namespace_id = (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002') AND id = '00000000-0000-0000-0000-000000000003'; }
step archiver_finish { COMMIT; }

session writer
setup { SET statement_timeout = '20s'; SET app.user_id = '00000000-0000-0000-0000-000000000002'; SET ROLE authenticated; }
step writer_begin { BEGIN ISOLATION LEVEL READ COMMITTED; }
step writer_ownable {
  INSERT INTO resources (id, organization_namespace_id, organization_id, parent_id, created_by_id, kind, parent_kind, namespace_id, parent_namespace_id) VALUES ('00000000-0000-0000-0000-000000000005', (SELECT authz.caller_namespace()), '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-000000000002', 'ownable', 'project', (SELECT authz.caller_namespace()), (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'));
}
step writer_finish { COMMIT; }

session observer
step stale_copies {
  SELECT
    (SELECT count(*) FROM resources child JOIN resources parent ON parent.namespace_id = child.parent_namespace_id AND parent.id = child.parent_id
      WHERE child.kind IN ('folder', 'project') AND (child.parent_archived IS DISTINCT FROM parent.archived
        OR child.inherits_archive IS DISTINCT FROM child.parent_archived)) AS stale_edges,
    (SELECT count(*) FROM resources ownable JOIN resources project ON project.namespace_id = ownable.parent_namespace_id AND project.id = ownable.parent_id
      WHERE ownable.kind = 'ownable' AND (ownable.parent_archived IS DISTINCT FROM project.archived
        OR ownable.inherits_archive IS DISTINCT FROM ownable.parent_archived)) AS stale_ownables,
    (SELECT count(*) FROM resources WHERE archived) AS archived_resources;
}

permutation writer_begin writer_ownable archiver_begin archiver_archive writer_finish archiver_finish stale_copies
