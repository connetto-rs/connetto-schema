setup
{
  BEGIN;
  INSERT INTO users (id, owned_namespace_id) VALUES ('00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000003');
  INSERT INTO users (id) VALUES ('00000000-0000-0000-0000-000000000010'), ('00000000-0000-0000-0000-000000000011'), ('00000000-0000-0000-0000-000000000012');
  SET app.user_id = '00000000-0000-0000-0000-000000000002';
  INSERT INTO organizations (namespace_id, id, created_by_id) VALUES ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002');
  INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id) VALUES ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001', 'organization', '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001');
  INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state) VALUES ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002', 'active');
  INSERT INTO invitations (namespace_id, id, organization_namespace_id, organization_id, email, expires_at, invited_by_id) VALUES ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000021', '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001', 'recipient@example.com', now() + interval '1 day', '00000000-0000-0000-0000-000000000002');
  COMMIT;
}

teardown { TRUNCATE namespaces, audit_events, platform_audit_events CASCADE; }

session first
setup { SET statement_timeout = '10s'; SET app.user_id = '00000000-0000-0000-0000-000000000010'; SET app.verified_email = 'recipient@example.com'; SET ROLE authenticated; }
step first_begin { BEGIN; }
step first_pending { SELECT count(*) AS pending FROM authz.pending_invitations() WHERE id = '00000000-0000-0000-0000-000000000021'; }
step first_accept { INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state, invitation_namespace_id, invitation_id) VALUES ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000010', 'active', '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000021'); }
step first_accept_racing { DO $$ BEGIN INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state, invitation_namespace_id, invitation_id) VALUES ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000010', 'active', '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000021'); EXCEPTION WHEN OTHERS THEN RAISE EXCEPTION 'acceptance SQLSTATE %', SQLSTATE USING ERRCODE = SQLSTATE; END $$; }
step first_commit { COMMIT; }

session second
setup { SET statement_timeout = '10s'; SET app.user_id = '00000000-0000-0000-0000-000000000011'; SET app.verified_email = 'recipient@example.com'; SET ROLE authenticated; }
step second_begin { BEGIN; }
step second_pending { SELECT count(*) AS pending FROM authz.pending_invitations() WHERE id = '00000000-0000-0000-0000-000000000021'; }
step second_accept { DO $$ BEGIN INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state, invitation_namespace_id, invitation_id) VALUES ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000011', 'active', '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000021'); EXCEPTION WHEN OTHERS THEN RAISE EXCEPTION 'acceptance SQLSTATE %', SQLSTATE USING ERRCODE = SQLSTATE; END $$; }
step second_rollback { ROLLBACK; }

session outsider
setup { SET statement_timeout = '10s'; SET app.user_id = '00000000-0000-0000-0000-000000000012'; SET app.verified_email = 'other@example.com'; SET ROLE authenticated; }
step outsider_pending { SELECT count(*) AS pending FROM authz.pending_invitations() WHERE id = '00000000-0000-0000-0000-000000000021'; }
step outsider_accept { DO $$ BEGIN INSERT INTO memberships (organization_namespace_id, organization_id, user_id, state, invitation_namespace_id, invitation_id) VALUES ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000012', 'active', '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000021'); EXCEPTION WHEN OTHERS THEN RAISE EXCEPTION 'outsider SQLSTATE %', SQLSTATE USING ERRCODE = SQLSTATE; END $$; }

session administrator
setup { SET statement_timeout = '10s'; SET app.user_id = '00000000-0000-0000-0000-000000000002'; SET ROLE authenticated; }
step admin_begin { BEGIN; }
step admin_repeatable { BEGIN ISOLATION LEVEL REPEATABLE READ; }
step admin_snapshot { SELECT count(*) FROM invitations; }
step admin_delete { DELETE FROM invitations WHERE id = '00000000-0000-0000-0000-000000000021'; }
step admin_reissue { INSERT INTO invitations (namespace_id, id, organization_namespace_id, organization_id, email, expires_at, invited_by_id) VALUES ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000021', '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001', 'recipient@example.com', now() + interval '1 day', '00000000-0000-0000-0000-000000000002'); }
step admin_commit { COMMIT; }
step admin_rollback { ROLLBACK; }

session observer
step invariant_one { SELECT count(*) AS accepted FROM memberships WHERE invitation_id = '00000000-0000-0000-0000-000000000021'; }
step invariant_zero { SELECT count(*) AS accepted FROM memberships WHERE invitation_id = '00000000-0000-0000-0000-000000000021'; }

permutation first_begin first_pending first_accept outsider_pending outsider_accept second_begin second_pending second_accept first_commit second_rollback invariant_one
permutation admin_begin admin_delete first_begin first_accept_racing admin_reissue admin_commit first_commit invariant_zero
permutation first_begin first_accept admin_begin admin_delete first_commit admin_reissue admin_rollback invariant_one
permutation admin_repeatable admin_snapshot first_begin first_accept first_commit admin_delete admin_rollback invariant_one
