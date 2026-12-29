setup
{
  DELETE FROM users WHERE id='10000000-0000-7000-8000-000000000001';
  INSERT INTO users(id) VALUES ('10000000-0000-7000-8000-000000000001');
  SELECT authz.create_login_session('30000000-0000-7000-8000-000000000001','10000000-0000-7000-8000-000000000001',sha256('refresh'::bytea),now()+interval '1 hour',now()+interval '1 day','oidc','https://issuer.example',NULL);
}

session "revoker"
step "revoke_begin" { BEGIN; SET ROLE account_service; }
step "revoke" { SELECT authz.revoke_login_session('30000000-0000-7000-8000-000000000001','logged_out'); }
step "revoke_commit" { COMMIT; }

session "refresher"
step "refresh_begin" { BEGIN; SET ROLE account_service; }
step "refresh" { SELECT authz.refresh_login_session('30000000-0000-7000-8000-000000000001',sha256('refresh'::bytea),sha256('next'::bytea),now()+interval '2 hours'); }
step "refresh_commit" { COMMIT; }

session "observer"
step "observe" { SELECT revoked_at IS NOT NULL AS revoked FROM login_sessions; SELECT count(*) AS tokens FROM login_provider_tokens; }

permutation "revoke_begin" "refresh_begin" "revoke" "refresh" "revoke_commit" "refresh_commit" "observe"
permutation "revoke_begin" "refresh_begin" "refresh" "revoke" "refresh_commit" "revoke_commit" "observe"
