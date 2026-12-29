setup
{
  DELETE FROM users WHERE id='10000000-0000-7000-8000-000000000001';
  INSERT INTO users(id) VALUES ('10000000-0000-7000-8000-000000000001');
  SELECT authz.create_login_session('30000000-0000-7000-8000-000000000001','10000000-0000-7000-8000-000000000001',sha256('refresh'::bytea),now()+interval '1 hour',now()+interval '1 day','oidc','https://issuer.example',NULL);
  SELECT authz.enrol_device('10000000-0000-7000-8000-000000000001','30000000-0000-7000-8000-000000000001','public key'::bytea,'unproven','');
}

session "binder"
step "bind_begin" { BEGIN; SET ROLE account_service; }
step "lock" { SELECT authz.lock_login_session('30000000-0000-7000-8000-000000000001'); }
step "bind_commit" { COMMIT; }

session "revoker"
step "revoke_begin" { BEGIN; SET ROLE account_service; }
step "revoke" { SELECT authz.revoke_login_session('30000000-0000-7000-8000-000000000001','logged_out'); }
step "revoke_commit" { COMMIT; }

session "restorer"
step "restore_begin" { BEGIN; SET ROLE account_service; }
step "restore" { SELECT session_id FROM authz.revoke_every_login_session(); }
step "restore_commit" { COMMIT; }

session "replayer"
step "replay_begin" { BEGIN; SET ROLE account_service; }
step "replay" { SELECT authz.refresh_login_session('30000000-0000-7000-8000-000000000001',sha256('stolen'::bytea),sha256('next'::bytea),now()+interval '2 hours'); }
step "replay_commit" { COMMIT; }

session "device_revoker"
step "device_begin" { BEGIN; SET ROLE enrolment_service; }
step "device" { SELECT device_revoked FROM authz.revoke_device(sha256('public key'::bytea)); }
step "device_commit" { COMMIT; }

session "blocker"
step "block_begin" { BEGIN; SET ROLE abuse_service; }
step "block" { SELECT authz.impose_platform_user_block('10000000-0000-7000-8000-000000000001',NULL,'refused_grant 3 per 60s',NULL); }
step "block_commit" { COMMIT; }

session "observer"
step "observe" { SELECT revoked_at IS NOT NULL AS revoked FROM login_sessions; }

permutation "bind_begin" "revoke_begin" "lock" "revoke" "bind_commit" "revoke_commit" "observe"
permutation "bind_begin" "revoke_begin" "revoke" "lock" "revoke_commit" "bind_commit" "observe"
permutation "bind_begin" "restore_begin" "lock" "restore" "bind_commit" "restore_commit" "observe"
permutation "bind_begin" "replay_begin" "lock" "replay" "bind_commit" "replay_commit" "observe"
permutation "bind_begin" "device_begin" "lock" "device" "bind_commit" "device_commit" "observe"
permutation "bind_begin" "block_begin" "lock" "block" "bind_commit" "block_commit" "observe"
