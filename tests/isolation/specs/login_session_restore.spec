setup
{
  DELETE FROM users WHERE id IN ('10000000-0000-7000-8000-000000000001','10000000-0000-7000-8000-000000000002');
  INSERT INTO users(id) VALUES ('10000000-0000-7000-8000-000000000001'),('10000000-0000-7000-8000-000000000002');
  SELECT authz.create_login_session('30000000-0000-7000-8000-000000000001','10000000-0000-7000-8000-000000000001',sha256('refresh'::bytea),now()+interval '1 hour',now()+interval '1 day','oidc','https://issuer.example',NULL);
  SELECT authz.create_login_session('30000000-0000-7000-8000-000000000002','10000000-0000-7000-8000-000000000001',sha256('other'::bytea),now()+interval '1 hour',now()+interval '1 day','oidc','https://issuer.example',NULL);
  SELECT authz.create_login_session('30000000-0000-7000-8000-000000000003','10000000-0000-7000-8000-000000000002',sha256('second user'::bytea),now()+interval '1 hour',now()+interval '1 day','oidc','https://issuer.example',NULL);
}

session "restorer"
step "restore_begin" { BEGIN; SET ROLE account_service; }
step "restore" { SELECT user_id,session_id FROM authz.revoke_every_login_session() ORDER BY session_id; }
step "restore_commit" { COMMIT; }

session "refresher"
step "refresh_begin" { BEGIN; SET ROLE account_service; }
step "refresh" { SELECT authz.refresh_login_session('30000000-0000-7000-8000-000000000001',sha256('refresh'::bytea),sha256('next'::bytea),now()+interval '2 hours'); }
step "refresh_commit" { COMMIT; }

session "revoker"
step "revoke_begin" { BEGIN; SET ROLE account_service; }
step "revoke" { SELECT authz.revoke_login_sessions('10000000-0000-7000-8000-000000000001','ended_all') ORDER BY 1; }
step "revoke_commit" { COMMIT; }

session "observer"
step "observe" { SELECT id,revoked_at IS NOT NULL AS revoked FROM login_sessions ORDER BY id; }

permutation "restore_begin" "refresh_begin" "restore" "refresh" "restore_commit" "refresh_commit" "observe"
permutation "restore_begin" "refresh_begin" "refresh" "restore" "refresh_commit" "restore_commit" "observe"
permutation "restore_begin" "revoke_begin" "revoke" "restore" "revoke_commit" "restore_commit" "observe"
