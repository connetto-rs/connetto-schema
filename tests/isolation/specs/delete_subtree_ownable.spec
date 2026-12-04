setup
{
  TRUNCATE users, organizations, audit_events, platform_audit_events CASCADE;
  INSERT INTO users (id) VALUES ('00000000-0000-0000-0000-000000000002');
  SET app.user_id = '00000000-0000-0000-0000-000000000002';
  BEGIN;
  INSERT INTO organizations (namespace_id, id, created_by_id) VALUES ((SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002');
  INSERT INTO resources (id, kind, organization_namespace_id, organization_id, namespace_id) VALUES ('00000000-0000-0000-0000-000000000001', 'organization', (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000001', (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'));
  INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES ((SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002', 'active');
  INSERT INTO resources (organization_namespace_id, organization_id, id, kind, parent_id, parent_kind, namespace_id, parent_namespace_id)
    VALUES ((SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000003', 'folder', '00000000-0000-0000-0000-000000000001', 'organization', (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'));
  INSERT INTO resources (organization_namespace_id, organization_id, id, kind, parent_id, parent_kind, namespace_id, parent_namespace_id)
    VALUES ((SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000004', 'project', '00000000-0000-0000-0000-000000000003', 'folder', (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'));
  COMMIT;
}

session remover
setup { SET statement_timeout = '20s'; SET app.user_id = '00000000-0000-0000-0000-000000000002'; SET ROLE authenticated; }
step remover_begin { BEGIN; }
step remover_delete { DELETE FROM resources WHERE namespace_id = (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002') AND id = '00000000-0000-0000-0000-000000000003'; }
step remover_finish { COMMIT; }

session writer
setup { SET statement_timeout = '20s'; SET app.user_id = '00000000-0000-0000-0000-000000000002'; SET ROLE authenticated; }
step writer_begin { BEGIN; }
step writer_insert {
  INSERT INTO resources (id, organization_namespace_id, organization_id, parent_id, created_by_id, kind, parent_kind, namespace_id, parent_namespace_id)
    VALUES ('00000000-0000-0000-0000-000000000006', (SELECT authz.caller_namespace()), '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-000000000002', 'ownable', 'project', (SELECT authz.caller_namespace()), (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'));
}
step writer_finish { COMMIT; }

session observer
step remaining {
  SELECT (SELECT count(*) FROM resources WHERE kind <> 'organization') AS resources,
    (SELECT count(*) FROM resources WHERE parent_id IS NOT NULL) AS children,
    (SELECT count(*) FROM resources WHERE kind = 'ownable') AS ownables;
}

permutation writer_begin writer_insert remover_begin remover_delete writer_finish remover_finish remaining
permutation remover_begin remover_delete writer_begin writer_insert remover_finish writer_finish remaining
