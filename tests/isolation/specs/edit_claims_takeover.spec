# Editors who claim an ownable whose claim expired, at once, against its refresh or against a purge. Every step runs as the superuser, so
# the keys and the triggers alone decide.
setup
{
  INSERT INTO users (id) VALUES ('00000000-0000-0000-0000-000000000002'), ('00000000-0000-0000-0000-000000000006'), ('00000000-0000-0000-0000-000000000007');
  SET app.user_id = '00000000-0000-0000-0000-000000000002';
  BEGIN;
  INSERT INTO organizations (namespace_id, id, created_by_id) VALUES ((SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002');
  INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id) VALUES ((SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000001', 'organization', (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000001');
  INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES ((SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002', 'active');
  COMMIT;
  INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind)
  VALUES ((SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000004', 'project', (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000001', (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000001', 'organization');
  INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
  VALUES ((SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000005', 'ownable', (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000001', (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000004', 'project', '00000000-0000-0000-0000-000000000002');
  SET session_replication_role = replica;
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, holding, started_at, expires_at)
  VALUES ((SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000008', (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000001', (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000005', 'ownable', '00000000-0000-0000-0000-000000000002', TRUE, now() - interval '2 minutes', now() - interval '1 minute');
  SET session_replication_role = origin;
}

teardown
{
  DELETE FROM organizations;
  DELETE FROM users;
}

session holder
step holder_begin { BEGIN; }
step holder_refresh { UPDATE edit_claims SET expires_at = now() WHERE id = '00000000-0000-0000-0000-000000000008'; }
step holder_commit { COMMIT; }

session first
setup { SET statement_timeout = '20s'; }
step first_begin { BEGIN; }
step first_claim {
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, holding)
  VALUES ((SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000006'), '00000000-0000-0000-0000-000000000009', (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000001', (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000005', 'ownable', '00000000-0000-0000-0000-000000000006', TRUE);
}
step first_commit { COMMIT; }
step first_rollback { ROLLBACK; }

session second
setup { SET statement_timeout = '20s'; }
step second_begin { BEGIN; }
step second_claim {
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, holding)
  VALUES ((SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000007'), '00000000-0000-0000-0000-00000000000a', (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000001', (SELECT owned_namespace_id FROM users WHERE id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000005', 'ownable', '00000000-0000-0000-0000-000000000007', TRUE);
}
step second_commit { COMMIT; }

session purger
step purger_begin { BEGIN; }
step purge { SELECT authz.purge_expired_claims(); }
step purger_commit { COMMIT; }

session observer
step claims { SELECT id, user_id, expires_at > now() AS live FROM edit_claims; }

permutation first_begin second_begin first_claim second_claim first_commit second_commit claims
permutation first_begin second_begin first_claim second_claim first_rollback second_commit claims
permutation holder_begin second_begin holder_refresh second_claim holder_commit second_commit claims
permutation holder_begin holder_refresh purge holder_commit claims
permutation first_begin first_claim purge first_commit claims
permutation purger_begin purge first_claim purger_commit claims
