setup
{
  BEGIN;
  INSERT INTO users (id, owned_namespace_id) VALUES ('00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000003');
  SET app.user_id = '00000000-0000-0000-0000-000000000002';
  INSERT INTO organizations (namespace_id, id, created_by_id) VALUES ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002');
  INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id) VALUES ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001', 'organization', '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001');
  INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002', 'active');
  INSERT INTO apps (namespace_id, id, organization_namespace_id, organization_id, name) VALUES ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001', 'allocator');
  INSERT INTO app_list_versions (app_namespace_id, app_id, organization_namespace_id, organization_id, version) VALUES ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001', 1);
  INSERT INTO app_installations (namespace_id, id, app_namespace_id, app_id, organization_namespace_id, organization_id, accepted_version) VALUES
    ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000005', '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001', 1),
    ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000006', '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001', 1);
  INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id, allowance_percent, expires_at) VALUES ('00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000006', '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001', 60, now() - interval '1 day');
  COMMIT;
}

session first
setup { SET statement_timeout = '20s'; SET app.user_id = '00000000-0000-0000-0000-000000000002'; SET ROLE authenticated; }
step first_begin { BEGIN ISOLATION LEVEL READ COMMITTED; }
step first_write { INSERT INTO agent_consents (user_id, installation_namespace_id, installation_id, organization_namespace_id, organization_id, allowance_percent, expires_at) VALUES ('00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000005', '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001', 60, NULL); SET CONSTRAINTS ALL IMMEDIATE; }
step first_finish { COMMIT; }

session second
setup { SET statement_timeout = '20s'; SET app.user_id = '00000000-0000-0000-0000-000000000002'; SET ROLE authenticated; }
step second_begin { BEGIN ISOLATION LEVEL READ COMMITTED; }
step second_write { UPDATE agent_consents SET expires_at = NULL WHERE user_id = '00000000-0000-0000-0000-000000000002' AND installation_namespace_id = '00000000-0000-0000-0000-000000000003' AND installation_id = '00000000-0000-0000-0000-000000000006'; SET CONSTRAINTS ALL IMMEDIATE; }
step second_finish { ROLLBACK; }

session observer
step invariant { SELECT sum(allowance_percent) AS reserved FROM agent_consents WHERE user_id = '00000000-0000-0000-0000-000000000002' AND (expires_at IS NULL OR expires_at > now()); }

permutation first_begin first_write second_begin second_write first_finish second_finish invariant
